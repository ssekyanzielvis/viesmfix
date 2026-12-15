import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/entities/user_entity.dart';
import '../../services/api/backend_api_service.dart';

/// Authentication state
class AuthState {
  final User? user;
  final UserEntity? userProfile;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.user,
    this.userProfile,
    this.isLoading = false,
    this.error,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    User? user,
    UserEntity? userProfile,
    bool? isLoading,
    String? error,
  }) {
    return AuthState(
      user: user ?? this.user,
      userProfile: userProfile ?? this.userProfile,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthState &&
          runtimeType == other.runtimeType &&
          user?.id == other.user?.id &&
          userProfile?.id == other.userProfile?.id &&
          isLoading == other.isLoading &&
          error == other.error;

  @override
  int get hashCode =>
      user.hashCode ^
      userProfile.hashCode ^
      isLoading.hashCode ^
      error.hashCode;
}

/// Auth state provider that watches Supabase auth state changes
class AuthStateNotifier extends StateNotifier<AuthState> {
  AuthStateNotifier() : super(const AuthState()) {
    _initialize();
  }

  final _supabase = Supabase.instance.client;

  void _initialize() {
    // Set initial state
    final currentUser = _supabase.auth.currentUser;
    if (currentUser != null) {
      state = AuthState(user: currentUser);
      _loadUserProfile(currentUser.id);
    }

    // Listen to auth state changes
    _supabase.auth.onAuthStateChange.listen((data) {
      final AuthChangeEvent event = data.event;
      final Session? session = data.session;

      switch (event) {
        case AuthChangeEvent.signedIn:
          if (session?.user != null) {
            state = AuthState(user: session!.user);
            _loadUserProfile(session.user.id);
          }
          break;
        case AuthChangeEvent.signedOut:
          state = const AuthState();
          break;
        case AuthChangeEvent.userUpdated:
          if (session?.user != null) {
            state = state.copyWith(user: session!.user);
            _loadUserProfile(session.user.id);
          }
          break;
        case AuthChangeEvent.tokenRefreshed:
          if (session?.user != null) {
            state = state.copyWith(user: session!.user);
          }
          break;
        default:
          break;
      }
    });
  }

  Future<void> _loadUserProfile(String userId) async {
    try {
      var response = await _supabase
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
          
      if (response == null) {
        // Profile doesn't exist, create it (fallback if trigger failed)
        final user = state.user;
        if (user != null) {
          final username = user.userMetadata?['username'] ?? user.email?.split('@').first ?? 'User';
          await _supabase.from('profiles').upsert({
            'id': userId,
            'email': user.email,
            'username': username,
          });
          response = await _supabase
              .from('profiles')
              .select()
              .eq('id', userId)
              .maybeSingle();
        }
      }

      if (response != null) {
        final userProfile = UserEntity(
          id: response['id'] as String,
          email: response['email'] as String,
          username: response['username'] as String?,
          fullName: response['full_name'] as String?,
          phoneNumber: response['phone_number'] as String?,
          country: response['country'] as String?,
          avatarUrl: response['avatar_url'] as String?,
          bio: response['bio'] as String?,
          createdAt: response['created_at'] != null ? DateTime.parse(response['created_at'] as String) : DateTime.now(),
        );

        state = state.copyWith(userProfile: userProfile);
      }
    } catch (e) {
      state = state.copyWith(error: 'Failed to load user profile: $e');
    }
  }

  /// Convert Supabase/auth exceptions into clear, user-friendly messages.
  static String formatAuthError(Object error) {
    if (error is AuthException) {
      final msg = error.message;
      final lower = msg.toLowerCase();
      final code = (error.code ?? '').toLowerCase();
      final status = (error.statusCode ?? '').toLowerCase();
      if (code == 'over_email_send_rate_limit' ||
          status == '429' ||
          lower.contains('rate limit') ||
          lower.contains('only request this after')) {
        return 'Too many verification requests right now. Please wait a minute or try signing in directly.';
      }
      if (code == 'invalid_credentials' ||
          lower.contains('invalid login credentials')) {
        return 'Incorrect email or password.';
      }
      if (code == 'email_not_confirmed' ||
          lower.contains('email not confirmed')) {
        return 'Your account is still awaiting confirmation. Please try again in a moment.';
      }
      if (code == 'user_already_exists' ||
          lower.contains('already registered') ||
          lower.contains('already exists')) {
        return 'An account with this email already exists. Please sign in instead.';
      }
      if (msg.isNotEmpty) return msg;
    }
    return error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
  }

  /// Sign in with email and password
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      state = state.copyWith(isLoading: true, error: null);
      await _supabase.auth.signInWithPassword(email: email, password: password);
      // Auth state change listener will update state
    } catch (e) {
      final friendly = formatAuthError(e);
      state = state.copyWith(isLoading: false, error: friendly);
      rethrow;
    }
  }

  /// Sign up with email and password (auto-confirmed via FastAPI when reachable,
  /// with safe fallback to direct Supabase signUp + auto sign-in).
  Future<void> signUpWithEmail({
    required String email,
    required String password,
    required String username,
    File? avatarFile,
    Uint8List? avatarBytes,
  }) async {
    final cleanEmail = email.trim();
    final cleanUsername = username.trim();
    try {
      state = state.copyWith(isLoading: true, error: null);

      User? activeUser;

      // 1. Prefer backend registration endpoint so no confirmation email rate limit triggers.
      final registeredViaBackend = await BackendApiService.instance
          .registerMobileAccount(
            email: cleanEmail,
            password: password,
            username: cleanUsername,
          );

      if (registeredViaBackend) {
        final loginRes = await _supabase.auth.signInWithPassword(
          email: cleanEmail,
          password: password,
        );
        activeUser = loginRes.user ?? _supabase.auth.currentUser;
      } else {
        // 2. Fallback to direct Supabase signUp (supported by DB auto-confirm trigger)
        try {
          final response = await _supabase.auth.signUp(
            email: cleanEmail,
            password: password,
            data: {'username': cleanUsername},
          );
          activeUser = response.user;
          if (response.session == null && activeUser != null) {
            try {
              final loginRes = await _supabase.auth.signInWithPassword(
                email: cleanEmail,
                password: password,
              );
              activeUser = loginRes.user ?? activeUser;
            } catch (_) {}
          }
        } on AuthException catch (e) {
          final code = (e.code ?? '').toLowerCase();
          final lower = e.message.toLowerCase();
          if (code == 'over_email_send_rate_limit' ||
              e.statusCode == '429' ||
              code == 'user_already_exists' ||
              lower.contains('already registered') ||
              lower.contains('only request this after')) {
            // If an earlier attempt already registered the user, sign right in.
            try {
              final loginRes = await _supabase.auth.signInWithPassword(
                email: cleanEmail,
                password: password,
              );
              activeUser = loginRes.user ?? _supabase.auth.currentUser;
            } catch (_) {
              rethrow;
            }
          } else {
            rethrow;
          }
        }
      }

      // 3. Upload optional avatar non-fatally so storage/RLS issues never block signup.
      if (activeUser != null && (avatarFile != null || avatarBytes != null)) {
        try {
          final fileExt =
              avatarFile != null ? avatarFile.path.split('.').last : 'jpg';
          final fileName = '${activeUser.id}.$fileExt';

          if (kIsWeb || avatarBytes != null) {
            final uploadData = avatarBytes ??
                (avatarFile != null ? await avatarFile.readAsBytes() : Uint8List(0));
            await _supabase.storage.from('avatars').uploadBinary(
              fileName,
              uploadData,
              fileOptions: const FileOptions(upsert: true),
            );
          } else if (avatarFile != null) {
            await _supabase.storage.from('avatars').upload(
              fileName,
              avatarFile,
              fileOptions: const FileOptions(upsert: true),
            );
          }

          final avatarUrl =
              _supabase.storage.from('avatars').getPublicUrl(fileName);

          await _supabase.from('profiles').update({
            'avatar_url': avatarUrl,
          }).eq('id', activeUser.id);
        } catch (avatarErr) {
          debugPrint('Optional avatar upload skipped: $avatarErr');
        }
      }

      state = state.copyWith(
        user: _supabase.auth.currentUser ?? activeUser,
        isLoading: false,
      );
    } catch (e) {
      final friendly = formatAuthError(e);
      state = state.copyWith(isLoading: false, error: friendly);
      rethrow;
    }
  }

  /// Upload a new avatar and update profile
  Future<void> updateAvatar(File? avatarFile, {Uint8List? bytes, String? fileExtension}) async {
    final user = state.user;
    if (user == null) throw Exception('Must be logged in to update avatar');

    try {
      state = state.copyWith(isLoading: true, error: null);
      
      final ext = fileExtension ?? (avatarFile != null ? avatarFile.path.split('.').last : 'jpg');
      final fileName = '${user.id}.${ext.replaceAll('.', '')}';
      
      if (kIsWeb || bytes != null) {
        final uploadData = bytes ?? (avatarFile != null ? await avatarFile.readAsBytes() : Uint8List(0));
        await _supabase.storage.from('avatars').uploadBinary(
          fileName,
          uploadData,
          fileOptions: const FileOptions(upsert: true),
        );
      } else if (avatarFile != null) {
        await _supabase.storage.from('avatars').upload(
          fileName,
          avatarFile,
          fileOptions: const FileOptions(upsert: true),
        );
      }
      
      final avatarUrl = _supabase.storage.from('avatars').getPublicUrl(fileName);
      
      await _supabase.from('profiles').update({
        'avatar_url': avatarUrl,
      }).eq('id', user.id);
      
      await refreshProfile();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to update avatar: $e');
      rethrow;
    }
  }

  /// Update user profile details (full name, username, phone, country, bio)
  Future<void> updateProfile({
    String? fullName,
    String? username,
    String? phoneNumber,
    String? country,
    String? bio,
  }) async {
    final user = state.user;
    if (user == null) throw Exception('Must be logged in to update profile');

    try {
      state = state.copyWith(isLoading: true, error: null);
      final updateData = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (fullName != null) updateData['full_name'] = fullName;
      if (username != null) updateData['username'] = username;
      if (phoneNumber != null) updateData['phone_number'] = phoneNumber;
      if (country != null) updateData['country'] = country;
      if (bio != null) updateData['bio'] = bio;

      await _supabase.from('profiles').update(updateData).eq('id', user.id);
      await refreshProfile();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to update profile: $e');
      rethrow;
    }
  }

  /// Sign in with Google
  Future<void> signInWithGoogle() async {
    try {
      state = state.copyWith(isLoading: true, error: null);
      await _supabase.auth.signInWithOAuth(OAuthProvider.google);
      // Auth state change listener will update state
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to sign in with Google: $e',
      );
      rethrow;
    }
  }

  /// Sign out the current user
  Future<void> signOut() async {
    try {
      state = state.copyWith(isLoading: true);
      await _supabase.auth.signOut();
      state = const AuthState();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to sign out: $e');
    }
  }

  /// Refresh the current user's profile
  Future<void> refreshProfile() async {
    final userId = state.user?.id;
    if (userId != null) {
      await _loadUserProfile(userId);
    }
  }

  /// Clear any error messages
  void clearError() {
    state = state.copyWith(error: null);
  }
}

/// Global auth state provider
final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((
  ref,
) {
  return AuthStateNotifier();
});

/// Provider for checking if user is authenticated
final isAuthenticatedProvider = Provider<bool>((ref) {
  return ref.watch(authStateProvider).isAuthenticated;
});

/// Provider for the current user
final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(authStateProvider).user;
});

/// Provider for the current user profile
final currentUserProfileProvider = Provider<UserEntity?>((ref) {
  return ref.watch(authStateProvider).userProfile;
});

/// Provider for auth loading state
final authLoadingProvider = Provider<bool>((ref) {
  return ref.watch(authStateProvider).isLoading;
});

/// Provider for auth error
final authErrorProvider = Provider<String?>((ref) {
  return ref.watch(authStateProvider).error;
});
