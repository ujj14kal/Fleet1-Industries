/// FLEET1 price for one booking, in whole rupees.
class PriceQuote {
  final int distanceKm;
  final int freight;
  final int handling;
  final int gstPercent;
  final int gst;

  /// The customer pays GST straight to the government, so it is shown but
  /// not added to the total.
  final bool reverseCharge;

  const PriceQuote({
    required this.distanceKm,
    required this.freight,
    required this.handling,
    required this.gstPercent,
    required this.gst,
    this.reverseCharge = false,
  });

  int get subtotal => freight + handling;
  int get total => subtotal + (reverseCharge ? 0 : gst);

  /// FLEET1 charges no GST now. The server decides, and old bookings keep theirs.
  bool get hasGst => gst > 0 || gstPercent > 0;

  String get gstLabel =>
      'GST ($gstPercent%)${reverseCharge ? ', paid by you directly' : ''}';

  factory PriceQuote.fromJson(Map<String, dynamic> j) => PriceQuote(
    distanceKm: (j['distance_km'] as num).toInt(),
    freight: (j['freight'] as num).toInt(),
    handling: (j['handling'] as num).toInt(),
    gstPercent: (j['gst_percent'] as num).toInt(),
    gst: (j['gst'] as num).toInt(),
    reverseCharge: j['gst_treatment'] == 'reverse',
  );

  Map<String, dynamic> toJson() => {
    'distance_km': distanceKm,
    'freight': freight,
    'handling': handling,
    'gst_percent': gstPercent,
    'gst': gst,
    'gst_treatment': reverseCharge ? 'reverse' : 'forward',
    'total': total,
  };
}
