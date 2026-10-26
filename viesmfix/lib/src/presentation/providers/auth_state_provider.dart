import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/entities/user_entity.dart';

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
      state = state.copyWith(isLoading: false, error: 'Failed to sign in: $e');
      rethrow;
    }
  }

  /// Sign up with email and password
  Future<void> signUpWithEmail({
    required String email,
    required String password,
    required String username,
    File? avatarFile,
    Uint8List? avatarBytes,
  }) async {
    try {
      state = state.copyWith(isLoading: true, error: null);
      final response = await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {'username': username},
      );

      if (response.user != null) {
        // Upload avatar if provided
        if (avatarFile != null || avatarBytes != null) {
          final fileExt = avatarFile != null ? avatarFile.path.split('.').last : 'jpg';
          final fileName = '${response.user!.id}.$fileExt';
          
          if (kIsWeb || avatarBytes != null) {
            final uploadData = avatarBytes ?? (avatarFile != null ? await avatarFile.readAsBytes() : Uint8List(0));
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

          // UPDATE user profile (do not insert, trigger already created it)
          await _supabase.from('profiles').update({
            'avatar_url': avatarUrl,
          }).eq('id', response.user!.id);
        }
      }
      // Auth state change listener will update state
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to sign up: $e');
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
