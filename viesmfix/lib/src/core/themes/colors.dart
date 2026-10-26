import 'package:flutter/material.dart';

// ── Admin CMS & Unified Platform Color System ─────────────────────────────
// Unified with myadmin_cms/tailwind.config.js and Admin CMS Dashboard theme

// 1. Primary Brand (Royal Purple)
const Color primaryPurple = Color(0xFF6C3BFF); // brand.500 (Primary accent)
const Color primaryPurpleLight = Color(0xFF8B5CFF); // brand.400 (Gradient end)
const Color primaryPurpleDark = Color(0xFF4C2A99); // brand.700
const Color primaryPurpleDeep = Color(0xFF9333EA); // purple.600 (Gradient stop)

// 2. AI & Business Insights Signature (from Admin CMS Reports / Dashboard)
const Color adminRose = Color(0xFFF43F5E); // rose.500
const Color adminRoseLight = Color(0xFFFB7185); // rose.400 (AI Sparkles & Titles)
const Color adminRoseMuted = Color(0xFFFFE4E6); // rose.100 (Insight Text)
const Color adminRoseBorder = Color(0x4DF43F5E); // rose.500 with 30% alpha
const Color adminRoseGlow = Color(0x33F43F5E); // rose.500 with 20% alpha

// 3. Obsidian Surface Hierarchy
const Color darkBackground = Color(0xFF0B0B0F); // surface.900 (Deep obsidian/charcoal)
const Color darkSurface = Color(0xFF121212); // surface.800 (Near-black card surface)
const Color darkSurfaceVariant = Color(0xFF1A1A24); // surface.700 (Elevated cards)
const Color darkSurfaceBorder = Color(0xFF4A4A60); // surface.600 (Card outline)
const Color darkSurfaceHighest = Color(0xFF27272A); // zinc.800

// 4. Semantic Accents (Unified with Admin)
const Color accentEmerald = Color(0xFF34D399); // emerald.400 (Positive metrics & growth)
const Color successGreen = Color(0xFF10B981); // emerald.500 (Active subscriptions, success)
const Color accentGold = Color(0xFFF5C242); // VIP, Achievements, Ratings
const Color errorRed = Color(0xFFFF3B30); // Live sports, errors, recording
const Color accentBlue = Color(0xFF4DA3FF); // Informational indicators
const Color warningOrange = Color(0xFFFF9800);

// Backward compatibility alias
const Color coolBlue = accentBlue;

// 5. Typography Hierarchy
const Color darkTextPrimary = Color(0xFFFFFFFF);
const Color darkTextSecondary = Color(0xFFB3B3B3);
const Color darkTextTertiary = Color(0xFF808080);

// Light Theme Colors (kept for compatibility)
const Color lightBackground = Color(0xFFFAFAFA);
const Color lightSurface = Color(0xFFFFFFFF);
const Color lightSurfaceVariant = Color(0xFFF5F5F5);
const Color lightTextPrimary = Color(0xFF000000);
const Color lightTextSecondary = Color(0xFF666666);
const Color lightTextTertiary = Color(0xFF999999);

// ── Reusable Component Styles ──────────────────────────────────────────────

/// Signature Admin CMS AI Card Decoration
BoxDecoration get adminAiCardDecoration => BoxDecoration(
  gradient: LinearGradient(
    colors: [
      adminRose.withValues(alpha: 0.2),
      primaryPurpleDeep.withValues(alpha: 0.2),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  ),
  border: Border.all(color: adminRose.withValues(alpha: 0.3)),
  borderRadius: BorderRadius.circular(16),
);

// ── Color Schemes ──────────────────────────────────────────────────────────

const ColorScheme darkColorScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: primaryPurple,
  onPrimary: Colors.white,
  secondary: adminRoseLight,
  onSecondary: Colors.white,
  tertiary: accentEmerald,
  onTertiary: Colors.black,
  error: errorRed,
  onError: Colors.white,
  surface: darkSurface,
  onSurface: darkTextPrimary,
  surfaceContainerHighest: darkSurfaceVariant,
  onSurfaceVariant: darkTextSecondary,
  outline: darkSurfaceBorder,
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
