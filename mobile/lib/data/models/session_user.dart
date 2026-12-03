/// User of /auth/login and /auth/me. Every account logs in with its WhatsApp number.
class SessionUser {
  const SessionUser({
    required this.id,
    required this.phone,
    required this.role,
    required this.isAdmin,
    required this.mustChangePassword,
    required this.displayName,
  });

  final int id;

  /// "+57XXXXXXXXXX"
  final String? phone;
  final String role;
  final bool isAdmin;

  /// True after the club sent a temporary password: the app asks for a new one first.
  final bool mustChangePassword;
  final String displayName;

  bool get isParent => role == 'parent';

  /// Panel of the role: parents, coaches and admins (a coach with admin permissions).
  String get homePath => isParent ? '/hijos' : (isAdmin ? '/admin' : '/profesor');

  /// Route prefixes this user may open.
  List<String> get areas => isParent
      ? const ['/hijos', '/avisos', '/cuenta']
      : (isAdmin ? const ['/admin'] : const ['/profesor']);

  String get firstName => displayName.split(' ').first;

  SessionUser copyWith({bool? mustChangePassword}) => SessionUser(
        id: id,
        phone: phone,
        role: role,
        isAdmin: isAdmin,
        mustChangePassword: mustChangePassword ?? this.mustChangePassword,
        displayName: displayName,
      );

  factory SessionUser.fromJson(Map<String, dynamic> json) => SessionUser(
        id: json['id'] as int,
        phone: json['phone'] as String?,
        role: json['role'] as String,
        isAdmin: json['is_admin'] as bool? ?? false,
        mustChangePassword: json['must_change_password'] as bool? ?? false,
        displayName: json['display_name'] as String? ?? '',
      );
}
