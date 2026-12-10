import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Mengelola preferensi tema (Terang, Gelap, Ikuti Sistem) dengan persistensi lokal.
class ThemeViewModel extends ChangeNotifier {
  static const String _fileName = 'ziesocial_theme_mode.txt';

  ThemeMode _themeMode = ThemeMode.system;
  bool _hasLoaded = false;

  ThemeMode get themeMode => _themeMode;
  bool get hasLoaded => _hasLoaded;

  // Mengembalikan label teks bahasa Indonesia untuk mode tema aktif.
  String get modeLabel {
    switch (_themeMode) {
      case ThemeMode.light:
        return 'Terang';
      case ThemeMode.dark:
        return 'Gelap';
      case ThemeMode.system:
        return 'Ikuti Sistem';
    }
  }

  // Mengembalikan ikon yang merepresentasikan mode tema aktif.
  IconData get modeIcon {
    switch (_themeMode) {
      case ThemeMode.light:
        return Icons.light_mode_outlined;
      case ThemeMode.dark:
        return Icons.dark_mode_outlined;
      case ThemeMode.system:
        return Icons.brightness_auto_outlined;
    }
  }

  // Membaca preferensi mode tema yang tersimpan di file dokumen lokal.
  Future<void> loadTheme() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      if (await file.exists()) {
        final raw = (await file.readAsString()).trim().toLowerCase();
        _themeMode = _parseMode(raw);
      }
    } catch (e) {
      debugPrint('ThemeViewModel loadTheme error: $e');
    } finally {
      _hasLoaded = true;
      notifyListeners();
    }
  }

  // Mengubah mode tema aktif dan menyimpannya ke penyimpanan lokal.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();

    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      await file.writeAsString(_serializeMode(mode), flush: true);
    } catch (e) {
      debugPrint('ThemeViewModel saveTheme error: $e');
    }
  }

  // Mengonversi string tersimpan menjadi enum ThemeMode.
  ThemeMode _parseMode(String raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  // Mengonversi enum ThemeMode menjadi string untuk disimpan di file.
  String _serializeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
