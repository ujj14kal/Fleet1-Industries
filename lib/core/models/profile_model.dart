import '../../features/terms/terms_page.dart' show Terms;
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

  /// Its owner has looked at these details once, before the first booking.
  /// Always true with an older server, which does not ask.
  final bool reviewed;

  /// The address in the company's quotation, while it has none of its own.
  /// Offered to the owner, never saved by itself.
  final QuotedAddress? suggested;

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
    this.reviewed = true,
    this.suggested,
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
    reviewed: json['reviewed'] as bool? ?? true,
    suggested: switch (json['suggested']) {
      final Map<dynamic, dynamic> s => QuotedAddress(
        address: s['address'] as String,
        city: s['city'] as String?,
        state: s['state'] as String?,
        pincode: s['pincode'] as String?,
        quotation: s['quotation'] as String,
      ),
      _ => null,
    },
  );

  CompanyProfile get asReviewed => CompanyProfile(
    name: name,
    address: address,
    city: city,
    state: state,
    pincode: pincode,
    gstin: gstin,
    gstRegistered: gstRegistered,
    missing: missing,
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

/// The address of the company as its quotation has it.
class QuotedAddress {
  final String address, quotation;
  final String? city, state, pincode;
  const QuotedAddress({
    required this.address,
    required this.quotation,
    this.city,
    this.state,
    this.pincode,
  });
}

class ProfileModel {
  final String id;
  final String? fullName;
  final String? companyName;
  final String? phone;

  /// Null for somebody who signs in with a number only.
  final String? email;
  final String
  role; // 'manufacturer' | 'transporter' | 'ops' | 'admin' | 'driver'
  final CompanyProfile company;
  final bool isActive;
  final DateTime? createdAt;

  /// What this person may do in their company.
  final TeamRole teamRole;

  /// Until they agreed, only the page with the terms opens.
  final Terms terms;

  ProfileModel({
    required this.id,
    this.fullName,
    this.companyName,
    this.phone,
    this.email,
    required this.role,
    this.company = const CompanyProfile(),
    this.isActive = true,
    this.createdAt,
    this.teamRole = TeamRole.owner,
    this.terms = const Terms(),
  });

  factory ProfileModel.fromJson(
    Map<String, dynamic> json, {
    TeamRole teamRole = TeamRole.owner,
    CompanyProfile company = const CompanyProfile(),
    Terms terms = const Terms(),
  }) => ProfileModel(
    terms: terms,
    teamRole: teamRole,
    company: company,
    id: json['id'] as String,
    fullName: json['full_name'] as String?,
    companyName: json['company_name'] as String?,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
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
    Terms? terms,
  }) => ProfileModel(
    terms: terms ?? this.terms,
    id: id,
    role: role,
    isActive: isActive,
    createdAt: createdAt,
    teamRole: teamRole,
    fullName: fullName ?? this.fullName,
    companyName: companyName ?? this.companyName,
    phone: phone ?? this.phone,
    email: email,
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
