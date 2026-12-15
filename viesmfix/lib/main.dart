import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'src/core/constants/environment.dart';
import 'src/presentation/providers/common_providers.dart';
import 'src/services/notification/push_notification_service.dart';
import 'src/services/supabase_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Match system bars cleanly to the dark cinematic #08080F theme.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF08080F),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Run SharedPreferences load and Supabase initialization in parallel with a
  // bounded timeout so offline/slow networks never freeze cold app startup.
  Future<void> initSupabaseSafe() async {
    if (Environment.supabaseUrl.isEmpty || Environment.supabaseAnonKey.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          'ℹ️ Supabase not configured. Authentication and social features will be unavailable.',
        );
      }
      return;
    }
    try {
      await SupabaseService.initialize().timeout(const Duration(seconds: 4));
      if (kDebugMode) {
        debugPrint('✅ Supabase initialized successfully');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ Supabase initialization deferred/offline: $e');
      }
    }
  }

  final prefsFuture = SharedPreferences.getInstance();
  await Future.wait([prefsFuture, initSupabaseSafe()]);
  final prefs = await prefsFuture;

  // Error handling
  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const ViesMFixApp(),
    ),
  );

  // Initialize local notifications & request Android 13+ permission AFTER the
  // first frame renders so permission prompts never block app startup.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(PushNotificationService().initialize());
  });
}
