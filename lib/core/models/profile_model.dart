import 'industry_models.dart' show TeamRole;

/// What bills say about the company. Its owner fills it in once.
class CompanyProfile {
  /// As it is now, whoever changed it: this company or FLEET1.
  final String? name;
  final String? address, city, state, pincode, gstin;

  /// Null until the owner has answered. True needs a [gstin].
  final bool? gstRegistered;

  /// What the server still needs before the company can book.
  final List<String> missing;

  /// How many things the server asks for: phone, address, city, state, PIN
  /// code and GST.
  static const steps = 6;

  const CompanyProfile({
    this.name,
    this.address,
    this.city,
    this.state,
    this.pincode,
    this.gstin,
    this.gstRegistered,
    this.missing = const [],
  });

  factory CompanyProfile.fromJson(Map<String, dynamic> json) => CompanyProfile(
    name: json['name'] as String?,
    address: json['address'] as String?,
    city: json['city'] as String?,
    state: json['state'] as String?,
    pincode: json['pincode'] as String?,
    gstin: json['gstin'] as String?,
    gstRegistered: json['gst_registered'] as bool?,
    missing: List<String>.from(json['missing'] as List? ?? const []),
  );

  Map<String, dynamic> toJson() => {
    'address': address,
    'city': city,
    'state': state,
    'pincode': pincode,
    'gst_registered': gstRegistered,
    'gstin': gstin,
  };

  bool get isComplete => missing.isEmpty;
  int get done => steps - missing.length;
}

class ProfileModel {
  final String id;
  final String? fullName;
  final String? companyName;
  final String? phone;
  final String
  role; // 'manufacturer' | 'transporter' | 'ops' | 'admin' | 'driver'
  final CompanyProfile company;
  final bool isActive;
  final DateTime? createdAt;

  /// What this person may do in their company.
  final TeamRole teamRole;

  ProfileModel({
    required this.id,
    this.fullName,
    this.companyName,
    this.phone,
    required this.role,
    this.company = const CompanyProfile(),
    this.isActive = true,
    this.createdAt,
    this.teamRole = TeamRole.owner,
  });

  factory ProfileModel.fromJson(
    Map<String, dynamic> json, {
    TeamRole teamRole = TeamRole.owner,
    CompanyProfile company = const CompanyProfile(),
  }) => ProfileModel(
    teamRole: teamRole,
    company: company,
    id: json['id'] as String,
    fullName: json['full_name'] as String?,
    companyName: json['company_name'] as String?,
    phone: json['phone'] as String?,
    role: json['role'] as String? ?? 'manufacturer',
    isActive: json['is_active'] as bool? ?? true,
    createdAt: json['created_at'] != null
        ? DateTime.tryParse(json['created_at'])
        : null,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'company_name': companyName,
    'phone': phone,
    'role': role,
    'is_active': isActive,
  };

  ProfileModel change({
    String? fullName,
    String? companyName,
    String? phone,
    CompanyProfile? company,
  }) => ProfileModel(
    id: id,
    role: role,
    isActive: isActive,
    createdAt: createdAt,
    teamRole: teamRole,
    fullName: fullName ?? this.fullName,
    companyName: companyName ?? this.companyName,
    phone: phone ?? this.phone,
    company: company ?? this.company,
  );

  bool get canBook => teamRole != TeamRole.viewer;
  bool get isOwner => teamRole == TeamRole.owner;

  String get initials {
    if (fullName == null || fullName!.isEmpty) return '--';
    final parts = fullName!.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return fullName![0].toUpperCase();
  }

  String get displayName => fullName ?? companyName ?? 'User';
}
