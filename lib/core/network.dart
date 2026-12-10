import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

// Wrapper MultipartRequest untuk melacak progres unggahan berkas ke server.
class _ProgressMultipartRequest extends http.MultipartRequest {
  final void Function(double progress)? onSendProgress;

  _ProgressMultipartRequest(super.method, super.url, {this.onSendProgress});

  // Membungkus byte stream agar callback progres unggah terpanggil secara berkala.
  @override
  http.ByteStream finalize() {
    final byteStream = super.finalize();
    if (onSendProgress == null) return byteStream;

    final total = contentLength;
    int bytesSent = 0;
    double lastReported = -1.0;

    final trackedStream = byteStream.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (data, sink) {
          bytesSent += data.length;
          if (total > 0) {
            final progress = (bytesSent / total).clamp(0.0, 1.0);
            if (progress - lastReported >= 0.02 || progress >= 1.0) {
              lastReported = progress;
              onSendProgress!(progress);
            }
          }
          sink.add(data);
        },
      ),
    );

    return http.ByteStream(trackedStream);
  }
}

// Klien HTTP terpusat untuk request GET, POST, dan upload multipart berautentikasi.
class ApiClient {
  String? _authToken;

  String? get authToken => _authToken;

  // Menyimpan atau menghapus token autentikasi Bearer untuk request berikutnya.
  void setAuthToken(String? token) {
    final trimmed = token?.trim();
    _authToken = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
  }

  // Membentuk header Authorization Bearer jika token tersedia.
  Map<String, String> _authHeaders() {
    if (_authToken == null || _authToken!.isEmpty) {
      return const {};
    }
    return {'Authorization': 'Bearer $_authToken'};
  }

  // Mem-parsing respons JSON dan melempar Exception jika status HTTP gagal.
  Map<String, dynamic> _handleResponse(http.Response response) {
    final data = jsonDecode(response.body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data);
    }

    final errorObj = data is Map ? data['error'] : null;
    final errorMsg =
        (data is Map ? data['message'] : null) ??
        (errorObj is Map ? errorObj['message'] : null) ??
        'Terjadi kesalahan pada server.';
    throw Exception(errorMsg);
  }

  // Mengirim request HTTP POST dengan body JSON dan header autentikasi.
  Future<Map<String, dynamic>> post(
    String url, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) async {
    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Content-Type': 'application/json',
        'ngrok-skip-browser-warning': 'true',
        ..._authHeaders(),
        ...?headers,
      },
      body: jsonEncode(body),
    );

    return _handleResponse(response);
  }

  // Mengunggah satu atau lebih berkas via multipart POST dengan pelacakan progres.
  Future<Map<String, dynamic>> upload(
    String url, {
    required String filePath,
    required String fieldName,
    Map<String, String>? extraFiles,
    Map<String, String>? fields,
    Map<String, String>? headers,
    void Function(double progress)? onSendProgress,
    bool includeAuthHeader = true,
    bool includeNgrokHeader = true,
  }) async {
    final request = _ProgressMultipartRequest(
      'POST',
      Uri.parse(url),
      onSendProgress: onSendProgress,
    );
    if (includeNgrokHeader) {
      request.headers['ngrok-skip-browser-warning'] = 'true';
    }
    if (includeAuthHeader) {
      request.headers.addAll(_authHeaders());
    }
    if (headers != null) {
      request.headers.addAll(headers);
    }

    request.files.add(await http.MultipartFile.fromPath(fieldName, filePath));

    if (extraFiles != null) {
      for (final entry in extraFiles.entries) {
        final extraPath = entry.value.trim();
        if (extraPath.isNotEmpty) {
          request.files.add(
            await http.MultipartFile.fromPath(entry.key, extraPath),
          );
        }
      }
    }

    if (fields != null) {
      request.fields.addAll(fields);
    }

    final streamedResponse = await request.send();

    final response = await http.Response.fromStream(streamedResponse);

    return _handleResponse(response);
  }

  // Mengirim request HTTP GET dengan header JSON dan autentikasi.
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Accept': 'application/json',
        'ngrok-skip-browser-warning': 'true',
        ..._authHeaders(),
        ...?headers,
      },
    );

    return _handleResponse(response);
  }
}
