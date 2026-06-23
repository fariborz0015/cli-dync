import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/sync_engine.dart';
import 'ui/home_page.dart';
import 'ui/mobile/home_mobile.dart';

class ClipSyncApp extends StatelessWidget {
  final Color accentColor;

  const ClipSyncApp({super.key, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    // Rebuild when the persisted theme mode changes.
    final engine = context.watch<SyncEngine>();
    return MaterialApp(
      title: 'ClipSync',
      debugShowCheckedModeBanner: false,
      theme: _buildLight(),
      darkTheme: _buildDark(),
      themeMode: _themeMode(engine.settings.themeMode),
      home: (Platform.isAndroid || Platform.isIOS)
          ? const HomeMobile()
          : const HomePage(),
    );
  }

  ThemeMode _themeMode(String mode) {
    switch (mode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  ThemeData _buildDark() {
    final base = ColorScheme.fromSeed(
      seedColor: accentColor,
      brightness: Brightness.dark,
    );
    // Deep-navy surfaces matching the reference design, accent from Windows.
    final scheme = base.copyWith(
      surface: const Color(0xFF0E1320),
      onSurface: const Color(0xFFE6EAF2),
      surfaceContainerLowest: const Color(0xFF0A0E18),
      surfaceContainerLow: const Color(0xFF141A28),
      surfaceContainer: const Color(0xFF161D2C),
      surfaceContainerHigh: const Color(0xFF1C2434),
      surfaceContainerHighest: const Color(0xFF222C3D),
      primary: accentColor,
      onPrimary: Colors.white,
      outline: const Color(0xFF8A93A6),
      outlineVariant: const Color(0xFF2A3142),
    );
    return _commonTheme(scheme);
  }

  ThemeData _buildLight() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentColor,
      brightness: Brightness.light,
    );
    return _commonTheme(scheme);
  }

  ThemeData _commonTheme(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      fontFamily: 'Segoe UI',
      cardTheme: CardThemeData(
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surfaceContainerHighest,
        contentTextStyle: TextStyle(color: scheme.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
