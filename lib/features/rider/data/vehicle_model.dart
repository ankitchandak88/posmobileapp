import '../../../core/utils/parse_helpers.dart';

class VehicleModel {
  const VehicleModel({
    required this.id,
    required this.registrationNumber,
    this.make,
    this.model,
    this.type,
    this.typeLabel,
    this.status,
    this.branchId,
    this.branchTitle,
  });

  final int id;
  final String registrationNumber;
  final String? make;
  final String? model;
  final String? type;
  final String? typeLabel;
  final String? status;
  final int? branchId;
  final String? branchTitle;

  String get displayName {
    final details =
        [make, model].where((s) => s != null && s.trim().isNotEmpty).join(' ');
    if (details.isNotEmpty) {
      return '$registrationNumber ($details)';
    }
    return registrationNumber;
  }

  /// True when this vehicle matches the given [targetBranchId] or
  /// [targetBranchTitle] (case-insensitive fallback when id is absent).
  bool matchesBranch({int? targetBranchId, String? targetBranchTitle}) {
    if (targetBranchId != null && branchId != null) {
      return branchId == targetBranchId;
    }
    final normalizedTarget = targetBranchTitle?.trim().toLowerCase();
    final normalizedOwn = branchTitle?.trim().toLowerCase();
    if (normalizedTarget != null &&
        normalizedTarget.isNotEmpty &&
        normalizedOwn != null &&
        normalizedOwn.isNotEmpty) {
      return normalizedOwn == normalizedTarget;
    }
    return false;
  }

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    final rawBranch = json['branch'];
    final branchMap = rawBranch is Map<String, dynamic> ? rawBranch : null;
    final parsedBranchTitle = branchMap?['title'] as String? ??
        (rawBranch is String ? rawBranch : null) ??
        json['branch_title'] as String?;

    return VehicleModel(
      id: parseInt(json['id']) ?? 0,
      registrationNumber: json['registration_number'] as String? ?? '—',
      make: json['make'] as String?,
      model: json['model'] as String?,
      type: json['type'] as String?,
      typeLabel: json['type_label'] as String?,
      status: json['status'] as String?,
      branchId: parseInt(branchMap?['id']) ?? parseInt(json['branch_id']),
      branchTitle: parsedBranchTitle,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'registration_number': registrationNumber,
        'make': make,
        'model': model,
        'type': type,
        'type_label': typeLabel,
        'status': status,
        'branch_id': branchId,
        'branch': (branchId != null || branchTitle != null)
            ? {'id': branchId, 'title': branchTitle}
            : null,
      };
}

