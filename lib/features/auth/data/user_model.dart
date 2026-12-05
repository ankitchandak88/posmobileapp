/// Authenticated user returned by POST /v1/auth/login and GET /v1/me.
class UserModel {
  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.branchId,
    this.branchTitle,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String? branchId;
  final String? branchTitle;

  bool get isManagerOrOwner => role == 'Manager' || role == 'Owner';
  bool get isStaff => role == 'Staff';
  bool get isRider => role.toLowerCase() == 'rider';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawBranch = json['branch'];
    final parsedBranchTitle = rawBranch is Map<String, dynamic>
        ? rawBranch['title'] as String?
        : (rawBranch is String ? rawBranch : null);

    return UserModel(
      id: json['id'].toString(),
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: json['role'] as String? ?? 'Staff',
      branchId: json['branch_id']?.toString(),
      branchTitle: parsedBranchTitle,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role,
    'branch_id': branchId,
    if (branchTitle != null) 'branch': branchTitle,
  };
}
