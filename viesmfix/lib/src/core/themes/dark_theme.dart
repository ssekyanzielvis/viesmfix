import 'package:flutter/material.dart';

/// Dark theme color scheme for the app (Premium Dark Theme)
const ColorScheme darkColorScheme = ColorScheme(
  brightness: Brightness.dark,

  // Primary colors (Royal Purple)
  primary: Color(0xFF6C3BFF), // Vibrant royal purple
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFF4C2A99), // Darker purple
  onPrimaryContainer: Color(0xFFE8DEFF), // Light purple text

  // Secondary colors (Gold for premium/vip)
  secondary: Color(0xFFF5C242),
  onSecondary: Color(0xFF000000),
  secondaryContainer: Color(0xFFB38914),
  onSecondaryContainer: Color(0xFFFFF4D1),

  // Tertiary colors (Cool Blue)
  tertiary: Color(0xFF4DA3FF),
  onTertiary: Color(0xFF000000),
  tertiaryContainer: Color(0xFF1E5B99),
  onTertiaryContainer: Color(0xFFD9EBFF),

  // Error colors (Vibrant Red for live/errors)
  error: Color(0xFFFF3B30),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFF991912),
  onErrorContainer: Color(0xFFFFDAD6),

  // Background colors (Deep charcoal / near-black)
  surface: Color(0xFF0B0B0F), 
  onSurface: Color(0xFFE6E1E5),

  // Surface variants (for cards, elevated sections)
  surfaceContainerHighest: Color(0xFF2A2A3A),
  surfaceContainerHigh: Color(0xFF232330),
  surfaceContainer: Color(0xFF1A1A24),
  surfaceContainerLow: Color(0xFF121212),
  surfaceContainerLowest: Color(0xFF0B0B0F),
  onSurfaceVariant: Color(0xFFD8D8E0),

  // Outline colors
  outline: Color(0xFF4A4A60),
  outlineVariant: Color(0xFF2E2E40),

  // Inverse colors
  inverseSurface: Color(0xFFEBE0DD),
  onInverseSurface: Color(0xFF362F2E),
  inversePrimary: Color(0xFF6C3BFF),

  // Shadow and scrim
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);
