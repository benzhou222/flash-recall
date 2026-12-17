import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'notes_provider.dart'; // for storageServiceProvider

/// Available accent colors for the app
const List<Color> accentColors = [
  Color(0xFF6C63FF), // Purple (default)
  Color(0xFF2196F3), // Blue
  Color(0xFF009688), // Teal
  Color(0xFF4CAF50), // Green
  Color(0xFFFF9800), // Orange
  Color(0xFFE91E63), // Pink
  Color(0xFF9C27B0), // Deep Purple
  Color(0xFF3F51B5), // Indigo
];

/// Accent color index provider - tracks which accent color is selected.
final accentColorProvider =
    StateNotifierProvider<AccentColorNotifier, int>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return AccentColorNotifier(ref, storage.getAccentColorIndex());
});

class AccentColorNotifier extends StateNotifier<int> {
  final Ref ref;

  AccentColorNotifier(this.ref, int initialIndex) : super(initialIndex);

  /// Get the current accent color.
  Color get currentColor => accentColors[state % accentColors.length];

  /// Set accent color by index.
  Future<void> setColorIndex(int index) async {
    final storage = ref.read(storageServiceProvider);
    state = index;
    await storage.setAccentColorIndex(index);
  }

  /// Re-read the accent index from storage (e.g. after a data import changes
  /// it), so the UI reflects the stored value without an app restart.
  Future<void> reload() async {
    final storage = ref.read(storageServiceProvider);
    state = storage.getAccentColorIndex();
  }
}

/// Theme mode provider - tracks whether dark mode is enabled.
final themeModeProvider = StateNotifierProvider<ThemeNotifier, bool>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return ThemeNotifier(ref, storage.isDarkMode());
});

class ThemeNotifier extends StateNotifier<bool> {
  final Ref ref;

  ThemeNotifier(this.ref, bool initialDarkMode) : super(initialDarkMode);

  /// Toggle between light and dark mode.
  Future<void> toggleTheme() async {
    final storage = ref.read(storageServiceProvider);
    state = !state;
    await storage.setDarkMode(state);
  }

  /// Set theme explicitly.
  Future<void> setDark(bool isDark) async {
    final storage = ref.read(storageServiceProvider);
    state = isDark;
    await storage.setDarkMode(state);
  }
}
