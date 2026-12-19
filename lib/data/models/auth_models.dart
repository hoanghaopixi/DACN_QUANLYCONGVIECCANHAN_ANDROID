class AuthResponse {
  final String? token;
  final String? email;
  final String? fullName;
  final String? role;
  final List<String> roles;
  final bool isAdmin;
  final bool hasRoleInfo;
  final String? avatarUrl;
  final String? phone;
  final String? authProvider;
  final bool? hasPassword;
  final bool? emailVerified;

  AuthResponse({
    this.token,
    this.email,
    this.fullName,
    this.role,
    this.roles = const [],
    this.isAdmin = false,
    this.hasRoleInfo = true,
    this.avatarUrl,
    this.phone,
    this.authProvider,
    this.hasPassword,
    this.emailVerified,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final roleStr = json['role']?.toString();
    final rawRoles = json['roles'];
    final parsedRoles = <String>[
      if (rawRoles is List)
        ...rawRoles
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty),
    ];
    if (rawRoles == null && roleStr != null && roleStr.trim().isNotEmpty) {
      parsedRoles.add(roleStr.trim());
    }
    final resolvedIsAdmin = json['isAdmin'] is bool
        ? json['isAdmin'] as bool
        : parsedRoles.any((r) => r.toUpperCase() == 'ROLE_ADMIN' || r.toUpperCase() == 'ADMIN');
    return AuthResponse(
      token: json['token']?.toString(),
      email: json['email']?.toString(),
      fullName: json['fullName']?.toString(),
      role: roleStr,
      roles: parsedRoles,
      isAdmin: resolvedIsAdmin,
      hasRoleInfo: json['isAdmin'] is bool || rawRoles is List || roleStr != null,
      avatarUrl: json['avatarUrl']?.toString(),
      phone: json['phone']?.toString(),
      authProvider: json['authProvider']?.toString(),
      hasPassword: json['hasPassword'] as bool?,
      emailVerified: json['emailVerified'] as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'email': email,
        'fullName': fullName,
        'role': role,
        'roles': roles,
        'isAdmin': isAdmin,
        'avatarUrl': avatarUrl,
        'phone': phone,
        'authProvider': authProvider,
        'hasPassword': hasPassword,
        'emailVerified': emailVerified,
      };
}

class LoginHistoryAccount {
  final String email;
  final String fullName;
  final String? avatarUrl;
  final String? authProvider;
  final String lastLoginAt;
  final bool remembered;
  final String? savedToken;

  LoginHistoryAccount({
    required this.email,
    required this.fullName,
    this.avatarUrl,
    this.authProvider,
    required this.lastLoginAt,
    this.remembered = true,
    this.savedToken,
  });

  factory LoginHistoryAccount.fromJson(Map<String, dynamic> json) {
    return LoginHistoryAccount(
      email: json['email']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString(),
      authProvider: json['authProvider']?.toString(),
      lastLoginAt: json['lastLoginAt']?.toString() ?? '',
      remembered: json['remembered'] as bool? ?? false,
      savedToken: json['savedToken']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'email': email,
        'fullName': fullName,
        'avatarUrl': avatarUrl,
        'authProvider': authProvider,
        'lastLoginAt': lastLoginAt,
        'remembered': remembered,
        'savedToken': savedToken,
      };
}

class UserSessionItem {
  final int id;
  final String deviceName;
  final String deviceType;
  final String browser;
  final String operatingSystem;
  final String ipAddress;
  final String location;
  final String? createdAt;
  final String? lastActiveAt;
  final bool current;

  UserSessionItem({
    required this.id,
    required this.deviceName,
    required this.deviceType,
    required this.browser,
    required this.operatingSystem,
    required this.ipAddress,
    required this.location,
    this.createdAt,
    this.lastActiveAt,
    required this.current,
  });

  factory UserSessionItem.fromJson(Map<String, dynamic> json) {
    return UserSessionItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      deviceName: json['deviceName']?.toString() ?? 'Thiết bị',
      deviceType: json['deviceType']?.toString() ?? 'MOBILE',
      browser: json['browser']?.toString() ?? '',
      operatingSystem: json['operatingSystem']?.toString() ?? '',
      ipAddress: json['ipAddress']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      createdAt: json['createdAt']?.toString(),
      lastActiveAt: json['lastActiveAt']?.toString(),
      current: json['current'] as bool? ?? false,
    );
  }
}
