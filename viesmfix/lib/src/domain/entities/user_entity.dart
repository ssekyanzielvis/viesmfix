import 'package:equatable/equatable.dart';

class UserEntity extends Equatable {
  final String id;
  final String email;
  final String? username;
  final String? fullName;
  final String? phoneNumber;
  final String? country;
  final String? avatarUrl;
  final String? bio;
  final DateTime? createdAt;
  final Map<String, dynamic>? preferences;

  const UserEntity({
    required this.id,
    required this.email,
    this.username,
    this.fullName,
    this.phoneNumber,
    this.country,
    this.avatarUrl,
    this.bio,
    this.createdAt,
    this.preferences,
  });

  UserEntity copyWith({
    String? id,
    String? email,
    String? username,
    String? fullName,
    String? phoneNumber,
    String? country,
    String? avatarUrl,
    String? bio,
    DateTime? createdAt,
    Map<String, dynamic>? preferences,
  }) {
    return UserEntity(
      id: id ?? this.id,
      email: email ?? this.email,
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      country: country ?? this.country,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      createdAt: createdAt ?? this.createdAt,
      preferences: preferences ?? this.preferences,
    );
  }

  @override
  List<Object?> get props => [
    id,
    email,
    username,
    fullName,
    phoneNumber,
    country,
    avatarUrl,
    bio,
    createdAt,
    preferences,
  ];
}

