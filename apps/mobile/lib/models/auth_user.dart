import 'dart:convert';

class AuthUser {
  final String id;
  final String email;
  final String displayName;
  final String role;
  final String mailboxId;
  final String token;
  final String? avatarPath;

  const AuthUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
    required this.mailboxId,
    required this.token,
    this.avatarPath,
  });

  bool get isDemoUser =>
      id == 'usr-demo' ||
      token.startsWith('jwt-mobile-demo') ||
      token == 'dev-token-personal';

  AuthUser copyWith({
    String? id,
    String? email,
    String? displayName,
    String? role,
    String? mailboxId,
    String? token,
    String? avatarPath,
    bool clearAvatar = false,
  }) {
    return AuthUser(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      mailboxId: mailboxId ?? this.mailboxId,
      token: token ?? this.token,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'email': email,
      'displayName': displayName,
      'role': role,
      'mailboxId': mailboxId,
      'token': token,
      'avatarPath': avatarPath,
    };
  }

  factory AuthUser.fromMap(Map<String, dynamic> map) {
    return AuthUser(
      id: map['id'] ?? '',
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? '',
      role: map['role'] ?? 'User',
      mailboxId: map['mailboxId'] ?? '',
      token: map['token'] ?? '',
      avatarPath: map['avatarPath'] as String?,
    );
  }

  String toJson() => json.encode(toMap());

  factory AuthUser.fromJson(String source) => AuthUser.fromMap(json.decode(source));
}
