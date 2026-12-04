/// Signed-in user details returned by the auth API.
class UserDetailsResponse {
  const UserDetailsResponse({
    this.id,
    this.email,
    this.role,
    this.isActive,
    this.createdAt,
    this.lastLoginAt,
  });

  factory UserDetailsResponse.fromJson(Map<String, dynamic> json) {
    return UserDetailsResponse(
      id: json['id'] as String?,
      email: json['email'] as String?,
      role: json['role'] as String?,
      isActive: json['is_active'] as bool?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      lastLoginAt: DateTime.tryParse(json['last_login_at'] as String? ?? ''),
    );
  }

  final String? id;
  final String? email;
  final String? role;
  final bool? isActive;
  final DateTime? createdAt;
  final DateTime? lastLoginAt;

  /// Readable name derived from the email local part.
  String get displayName {
    final address = email?.trim() ?? '';
    if (address.isEmpty) return 'Your Wallhue account';

    final words = address
        .split('@')
        .first
        .split(RegExp(r'[._\-+]+'))
        .where((word) => word.isNotEmpty && !RegExp(r'^\d+$').hasMatch(word))
        .take(2)
        .map(_capitalize)
        .toList(growable: false);
    return words.isEmpty ? address : words.join(' ');
  }

  String _capitalize(String word) => word.length == 1
      ? word.toUpperCase()
      : '${word[0].toUpperCase()}${word.substring(1)}';

  @override
  bool operator ==(Object other) {
    return other is UserDetailsResponse &&
        other.id == id &&
        other.email == email &&
        other.role == role &&
        other.isActive == isActive &&
        other.createdAt == createdAt &&
        other.lastLoginAt == lastLoginAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, email, role, isActive, createdAt, lastLoginAt);

  @override
  String toString() =>
      'UserDetailsResponse(id: $id, email: $email, role: $role)';
}

/// Top-level auth response; [toString] omits tokens.
class AuthResponse {
  const AuthResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresIn,
    required this.refreshExpiresIn,
    required this.user,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      tokenType: json['token_type'] as String? ?? 'bearer',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
      refreshExpiresIn: (json['refresh_expires_in'] as num?)?.toInt() ?? 0,
      user: UserDetailsResponse.fromJson(
        Map<String, dynamic>.from(json['user'] as Map),
      ),
    );
  }

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresIn;
  final int refreshExpiresIn;
  final UserDetailsResponse user;

  @override
  String toString() => 'AuthResponse(token_type: $tokenType, user: $user)';
}
