import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

const Color _primaryColor = Color(0xFF4F46E5);
const Color _pageColor = Color(0xFFF8F9FC);

class CreateReelView extends StatefulWidget {
  const CreateReelView({super.key});

  @override
  State<CreateReelView> createState() => _CreateReelViewState();
}

class _CreateReelViewState extends State<CreateReelView> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();

  VideoPlayerController? _previewController;
  String? _videoPath;
  int _videoBytes = 0;
  int _durationSec = 0;
  String? _localError;

  @override
  void dispose() {
    _previewController?.dispose();
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: 60),
      );
      if (picked == null) return;

      final file = File(picked.path);
      final size = await file.length();
      if (size > ReelViewModel.maxVideoBytes) {
        if (!mounted) return;
        setState(() {
          _localError =
              'Ukuran video melebihi 30 MB (${(size / (1024 * 1024)).toStringAsFixed(1)} MB). Pilih video yang lebih ringkas.';
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_localError!)));
        return;
      }

      final previous = _previewController;
      _previewController = null;
      await previous?.dispose();

      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _videoPath = picked.path;
        _videoBytes = size;
        _durationSec = controller.value.duration.inSeconds.clamp(0, 120);
        _previewController = controller;
        _localError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localError = 'Gagal memuat video: $e';
      });
    }
  }

  void _togglePreviewPlayPause() {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized) return;
    setState(() {
      if (controller.value.isPlaying) {
        controller.pause();
      } else {
        controller.play();
      }
    });
  }

  Future<void> _handleUpload() async {
    final path = _videoPath;
    if (path == null || path.isEmpty) {
      setState(() {
        _localError = 'Pilih atau rekam video terlebih dahulu.';
      });
      return;
    }

    final vm = context.read<ReelViewModel>();
    if (vm.isUploading) return;

    await _previewController?.pause();

    final success = await vm.createReel(
      videoPath: path,
      caption: _captionController.text.trim(),
      durationSec: _durationSec,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Reel berhasil diunggah.')));
      Navigator.pop(context, true);
    } else {
      setState(() {
        _localError = vm.errorMessage ?? 'Gagal mengunggah reel.';
      });
    }
  }

  String _formatDuration(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ReelViewModel>(
      builder: (context, vm, _) {
        final isUploading = vm.isUploading;

        return PopScope(
          canPop: !isUploading,
          child: Scaffold(
            backgroundColor: _pageColor,
            appBar: AppBar(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              elevation: 0.5,
              leading: IconButton(
                onPressed: isUploading ? null : () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Color(0xFF1F2937),
                  size: 20,
                ),
              ),
              title: const Text(
                'Buat Reel',
                style: TextStyle(
                  color: Color(0xFF111827),
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Area pilih / preview video 9:16
                      Container(
                        height: 340,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child:
                            _previewController != null &&
                                _previewController!.value.isInitialized
                            ? GestureDetector(
                                onTap: _togglePreviewPlayPause,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Center(
                                      child: AspectRatio(
                                        aspectRatio:
                                            _previewController!
                                                    .value
                                                    .aspectRatio >
                                                0
                                            ? _previewController!
                                                  .value
                                                  .aspectRatio
                                            : 9 / 16,
                                        child: VideoPlayer(_previewController!),
                                      ),
                                    ),
                                    Positioned(
                                      left: 12,
                                      bottom: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.6,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          '${(_videoBytes / (1024 * 1024)).toStringAsFixed(1)} MB · ${_formatDuration(_durationSec)}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!_previewController!.value.isPlaying)
                                      Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.55,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 36,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.video_library_outlined,
                                    color: Colors.white70,
                                    size: 48,
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Pilih video pendek (maks. 60 dtk, 30 MB)',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 12),

                      // Tombol Galeri & Rekam Kamera
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isUploading
                                  ? null
                                  : () => _pickVideo(ImageSource.gallery),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _primaryColor,
                                side: const BorderSide(
                                  color: Color(0xFFC7D2FE),
                                ),
                                minimumSize: const Size.fromHeight(44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text('Galeri'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isUploading
                                  ? null
                                  : () => _pickVideo(ImageSource.camera),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _primaryColor,
                                side: const BorderSide(
                                  color: Color(0xFFC7D2FE),
                                ),
                                minimumSize: const Size.fromHeight(44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.videocam_outlined),
                              label: const Text('Kamera'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Caption opsional
                      TextField(
                        controller: _captionController,
                        enabled: !isUploading,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: ReelViewModel.maxCaptionLength,
                        decoration: InputDecoration(
                          labelText: 'Caption (opsional)',
                          hintText: 'Ceritakan video Anda...',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Color(0xFFE5E7EB),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Color(0xFFE5E7EB),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: _primaryColor,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),

                      if (_localError != null) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Text(
                            _localError!,
                            style: const TextStyle(
                              color: Color(0xFFB91C1C),
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],

                      if (isUploading) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value:
                                vm.uploadProgress > 0 && vm.uploadProgress < 1.0
                                ? vm.uploadProgress
                                : null,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFE2E8F0),
                            color: _primaryColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          vm.uploadProgress >= 0.99
                              ? 'Memproses video di server...'
                              : 'Mengunggah... ${(vm.uploadProgress * 100).round()}%',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: (isUploading || _videoPath == null)
                            ? null
                            : _handleUpload,
                        child: isUploading
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    vm.uploadProgress >= 0.99
                                        ? 'Menyimpan Reel...'
                                        : 'Mengunggah... ${(vm.uploadProgress * 100).round()}%',
                                  ),
                                ],
                              )
                            : const Text(
                                'Unggah Reel',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
