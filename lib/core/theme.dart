// Colores y tema visual del panel (los mismos de la app Keki Keki).

import 'package:flutter/material.dart';

/// Paleta de Keki Keki.
class KekiColors {
  static const blue = Color(0xFF92C7E1);
  static const blueDeep = Color(0xFF5FA3C6);
  static const pink = Color(0xFFFFC8E6);
  static const pinkDeep = Color(0xFFF7A9D2);
  static const bg = Color(0xFFF7F9FB);
  static const blueTint = Color(0xFFEEF8FC);
  static const pinkTint = Color(0xFFFFF3F8);
  static const text = Color(0xFF252525);
  static const text2 = Color(0xFF6B6B6B);
  static const border = Color(0xFFE6EBEF);
  static const green = Color(0xFF3E9E6E);
  static const amber = Color(0xFFE0A020);
  static const red = Color(0xFFC94B4B);
}

/// Tema Material 3 del panel.
ThemeData buildKekiTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: KekiColors.blue).copyWith(
    primary: KekiColors.blueDeep,
    secondary: KekiColors.pinkDeep,
    surface: Colors.white,
  );
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: KekiColors.bg,
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: KekiColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      border: border(KekiColors.border),
      enabledBorder: border(KekiColors.border),
      focusedBorder: border(KekiColors.blueDeep),
      labelStyle: const TextStyle(fontSize: 13, color: KekiColors.text2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: 420,
      backgroundColor: KekiColors.text,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}
