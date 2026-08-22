import 'package:flutter/material.dart';

// Premium Dark Theme Colors
const Color primaryPurple = Color(0xFF6C3BFF); // Vibrant royal purple
const Color primaryPurpleLight = Color(0xFF8B5CFF); // Gradient end

// Backgrounds
const Color darkBackground = Color(0xFF0B0B0F); // Deep charcoal
const Color darkSurface = Color(0xFF121212); // Near-black surface
const Color darkSurfaceVariant = Color(0xFF1A1A24); // Elevated cards

// Light Theme Colors (kept for compatibility)
const Color lightBackground = Color(0xFFFAFAFA);
const Color lightSurface = Color(0xFFFFFFFF);
const Color lightSurfaceVariant = Color(0xFFF5F5F5);

// Semantic Colors
const Color accentGold = Color(0xFFF5C242); // VIP, Achievements
const Color successGreen = Color(0xFF34C759); // Success, Active subs
const Color errorRed = Color(0xFFFF3B30); // Live sports, errors, recording
const Color coolBlue = Color(0xFF4DA3FF); // Analytics, AI insights
const Color warningOrange = Color(0xFFFF9800);

// Text Colors - Dark Theme
const Color darkTextPrimary = Color(0xFFFFFFFF);
const Color darkTextSecondary = Color(0xFFB3B3B3);
const Color darkTextTertiary = Color(0xFF808080);

// Text Colors - Light Theme
const Color lightTextPrimary = Color(0xFF000000);
const Color lightTextSecondary = Color(0xFF666666);
const Color lightTextTertiary = Color(0xFF999999);

// Color Schemes
const ColorScheme darkColorScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: primaryPurple,
  onPrimary: Colors.white,
  secondary: accentGold,
  onSecondary: Colors.black,
  error: errorRed,
  onError: Colors.white,
  surface: darkSurface,
  onSurface: darkTextPrimary,
  surfaceContainerHighest: darkSurfaceVariant,
  onSurfaceVariant: darkTextSecondary,
  outline: Color(0xFF4A4A60),
  inverseSurface: Colors.white,
  onInverseSurface: Colors.black,
);

const ColorScheme lightColorScheme = ColorScheme(
  brightness: Brightness.light,
  primary: primaryPurple,
  onPrimary: Colors.white,
  secondary: accentGold,
  onSecondary: Colors.black,
  error: errorRed,
  onError: Colors.white,
  surface: lightSurface,
  onSurface: lightTextPrimary,
  surfaceContainerHighest: lightSurfaceVariant,
  onSurfaceVariant: lightTextSecondary,
  outline: Color(0xFFE0E0E0),
  inverseSurface: Colors.black,
  onInverseSurface: Colors.white,
);
