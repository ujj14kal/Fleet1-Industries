import '../../shared/constants/truck_catalogue.dart';

/// What a bill, or the account as it is now, takes from a quotation.
class FromQuotation {
  final String? number;
  final bool prices, details;
  const FromQuotation._(this.number, this.prices, this.details);

  /// Null when nothing is from the quotation, so that no screen can say it is.
  static FromQuotation? of({
    required String? number,
    required bool prices,
    required bool details,
  }) => prices || details ? FromQuotation._(number, prices, details) : null;

  /// Goes before "your quotation" or the quotation number.
  String get what => prices && details
      ? 'Price and billing details taken from'
      : prices
      ? 'Price taken from'
      : 'Billing details taken from';
  String get numberText =>
      number == null ? 'Your quotation' : 'Quotation $number';
}

/// The price of one whole trip, in one direction.
class QuotedRoute {
  final String from, to;

  /// Null for a part load.
  final String? truckType;
  final num price;
  const QuotedRoute(this.from, this.to, this.truckType, this.price);

  String get truck => truckType == null
      ? 'Part load'
      : kTruckCatalogue
                .where((t) => t['id'] == truckType)
                .map((t) => t['name'] as String)
                .firstOrNull ??
            truckType!;
}

/// The newest quotation FLEET1 gave the company.
class CompanyQuotation {
  final String? number, contactName;
  final DateTime quotedOn;
  final DateTime? validUntil;
  final String filePath;
  final List<QuotedRoute> routes;

  /// Whether bookings and bills still use what the quotation says. FLEET1 or
  /// the company may have changed them since.
  final bool givesPrices, givesDetails;

  /// Only the PDF: nothing in the app is priced by it.
  final bool documentOnly;

  const CompanyQuotation({
    required this.number,
    required this.quotedOn,
    required this.filePath,
    required this.routes,
    required this.givesPrices,
    required this.givesDetails,
    this.validUntil,
    this.contactName,
    this.documentOnly = false,
  });

  factory CompanyQuotation.fromJson(Map<String, dynamic> j) => CompanyQuotation(
    number: j['number'] as String?,
    contactName: j['contact_name'] as String?,
    quotedOn: DateTime.parse(j['quote_date'] as String),
    validUntil: j['valid_until'] == null
        ? null
        : DateTime.parse(j['valid_until'] as String),
    filePath: j['file_path'] as String,
    givesPrices: j['gives_prices'] == true,
    givesDetails: j['gives_details'] == true,
    documentOnly: j['document_only'] == true,
    routes: [
      for (final r in j['routes'] as List? ?? const [])
        QuotedRoute(
          r['from'] as String,
          r['to'] as String,
          r['truck_type'] as String?,
          r['price'] as num,
        ),
    ],
  );

  FromQuotation? get source => FromQuotation.of(
    number: number,
    prices: givesPrices,
    details: givesDetails,
  );

  /// Valid until the end of its last day.
  bool get isExpired =>
      validUntil != null &&
      !DateTime.now().isBefore(
        DateTime(validUntil!.year, validUntil!.month, validUntil!.day + 1),
      );
}
