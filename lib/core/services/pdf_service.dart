import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../shared/widgets/industry_widgets.dart';
import '../config/app_config.dart';
import '../models/industry_models.dart';
import '../models/payment_models.dart';
import '../models/profile_model.dart';
import '../models/quotation_models.dart';
import '../models/shipment_model.dart';

/// Creates the PDFs a company can print, save or share.
class PdfService {
  PdfService._();

  static Future<void> share(String name, Uint8List bytes) =>
      Printing.sharePdf(bytes: bytes, filename: '$name.pdf');

  static Future<(ByteData, ByteData)> _fonts() async => (
    await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
    await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
  );

  static pw.ThemeData _theme((ByteData, ByteData) fonts) =>
      pw.ThemeData.withFont(
        base: pw.Font.ttf(fonts.$1),
        bold: pw.Font.ttf(fonts.$2),
      );

  /// One A6 label per page. Made in the background, because a booking with
  /// hundreds of packages would otherwise freeze the screen.
  static Future<Uint8List> tags(ShipmentModel s, List<PackageTag> tags) async =>
      compute(_buildTags, (await _fonts(), s, tags));

  static Future<Uint8List> _buildTags(
    ((ByteData, ByteData), ShipmentModel, List<PackageTag>) input,
  ) async {
    final (fonts, s, tags) = input;
    final doc = pw.Document(theme: _theme(fonts));
    for (final tag in tags) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a6,
          margin: const pw.EdgeInsets.all(18),
          build: (_) => pw.Column(
            children: [
              _bold('FLEET1', 18),
              pw.SizedBox(height: 10),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: tag.qrData,
                width: 170,
                height: 170,
              ),
              pw.SizedBox(height: 10),
              _bold(tag.packageId, 16),
              _bold(tag.printedCode, 13),
              pw.Text('Package ${tag.number} of ${tag.total}'),
              pw.Divider(),
              _bold('${s.pickupCity} to ${s.receiverCity}', 13),
              pw.SizedBox(height: 4),
              pw.Text(
                '${s.receiverName}\n${s.receiverAddress ?? ''}, '
                '${s.receiverCity} ${s.receiverPincode ?? ''}',
                textAlign: pw.TextAlign.center,
                maxLines: 4,
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.Spacer(),
              if (AppConfig.useSampleData) _sample(),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  static Future<Uint8List> bookingReceipt(
    ShipmentModel s,
    ProfileModel? p,
  ) => _document('Booking Receipt', s.displayCode, p, {
    'Booking ID': s.displayCode,
    'Booked on': formatDateTime(s.createdAt),
    if (s.pickupDate != null) 'Pickup date': formatDate(s.pickupDate!),
    'Pickup':
        '${s.pickupAddress ?? ''}, ${s.pickupCity} ${s.pickupPincode ?? ''}',
    'Delivery':
        '${s.receiverName}, ${s.receiverAddress ?? ''}, '
        '${s.receiverCity} ${s.receiverPincode ?? ''}',
    'Goods': s.goodsDescription,
    'Packages': '${s.quantity ?? '-'} × ${s.packagingType ?? 'package'}',
    'Weight': s.weight == null ? '-' : formatKg(s.weight),
    'Booking type': s.loadTypeFullLabel,
  }, _prices(s));

  static Future<Uint8List> deliveryProof(
    ShipmentModel s,
    DeliveryProof proof,
    ProfileModel? p,
  ) => _document('Delivery Proof', s.displayCode, p, {
    'Booking ID': s.displayCode,
    'Route': s.route.replaceAll('→', 'to'),
    'Delivered on': formatDateTime(proof.deliveredAt),
    'Received by': proof.receivedBy,
    'Packages delivered': '${proof.packagesDelivered} of ${s.quantity ?? '-'}',
    'Receiver OTP': proof.otpVerified ? 'Verified' : 'Not verified',
    if (proof.remarks != null) 'Remarks': proof.remarks!,
  }, const {});

  static Future<Uint8List> invoice(
    Invoice i,
    ShipmentModel s,
    ProfileModel? p, {
    PaymentDetails? pay,
  }) => _document(
    'Invoice',
    i.number,
    p,
    {
      'Booking ID': s.displayCode,
      'Route': s.route.replaceAll('→', 'to'),
      'Goods': s.goodsDescription,
      'Packages': '${s.quantity ?? '-'} × ${s.packagingType ?? 'package'}',
      'Weight': s.weight == null ? '-' : formatKg(s.weight),
      if (s.truckNumber != null) 'Truck': s.truckNumber!,
      if (s.ewayBill != null) 'E-way bill': s.ewayBill!,
      'Issued on': formatDate(i.issuedAt),
      'Due on': formatDate(i.dueAt),
      if (i.quotation case final q?) q.what: q.numberText,
      'Status': i.isPaid ? 'Paid on ${formatDate(i.paidAt!)}' : i.statusLabel,
    },
    {
      ..._prices(s),
      if (!i.isPaid && i.paidAmount > 0) ...{
        'Paid so far': formatRupees(i.paidAmount),
        'Left to pay': formatRupees(i.left),
      },
    },
    payBy: i.isPaid ? null : pay,
    parties: [
      if (i.from != null) ('From', i.from!),
      if (i.to != null) ('Bill to', i.to!),
    ],
  );

  /// Stands for the uploaded PDF in the sample version.
  static Future<Uint8List> sampleQuotation(CompanyQuotation q) =>
      _document('Quotation', q.number ?? '', null, const {}, {
        for (final r in q.routes)
          '${r.from} to ${r.to}, ${r.truck}': formatRupees(r.price),
      });

  static Map<String, String> _prices(ShipmentModel s) {
    final q = s.quote;
    if (q == null) return const {};
    return {
      'Freight': formatRupees(q.freight),
      if (q.handling > 0) 'Package handling': formatRupees(q.handling),
      if (q.hasGst) q.gstLabel: formatRupees(q.gst),
      'Total': formatRupees(q.total),
    };
  }

  static Future<Uint8List> _document(
    String title,
    String number,
    ProfileModel? company,
    Map<String, String> details,
    Map<String, String> prices, {
    PaymentDetails? payBy,
    List<(String, BillParty)> parties = const [],
  }) async {
    pw.Widget row(MapEntry<String, String> e) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(width: 140, child: pw.Text(e.key)),
          pw.Expanded(child: _bold(e.value, 12)),
        ],
      ),
    );
    final doc = pw.Document(theme: _theme(await _fonts()))
      ..addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          build: (_) => [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [_bold('FLEET1', 24), _bold(title, 18)],
            ),
            pw.Text(number),
            if (AppConfig.useSampleData) _sample(),
            pw.Divider(height: 28),
            if (parties.isNotEmpty) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final (title, who) in parties)
                    pw.Expanded(
                      child: pw.Padding(
                        padding: const pw.EdgeInsets.only(right: 16),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(title),
                            _bold(who.name, 13),
                            for (final line in who.lines)
                              pw.Text(
                                line,
                                style: const pw.TextStyle(fontSize: 10),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              pw.SizedBox(height: 14),
            ] else if (company != null) ...[
              pw.Text('Customer'),
              _bold(company.companyName ?? company.displayName, 14),
              pw.SizedBox(height: 14),
            ],
            ...details.entries.map(row),
            if (prices.isNotEmpty) pw.Divider(height: 28),
            ...prices.entries.map(row),
            if (payBy?.bank case final bank?) ...[
              pw.Divider(height: 28),
              _bold('Pay by NEFT, RTGS or IMPS', 13),
              pw.SizedBox(height: 4),
              ...{
                'Account name': bank.accountName,
                'Account number': bank.accountNumber,
                'IFSC': bank.ifsc,
                'Bank': bank.bankName,
                'Amount': formatRupees(payBy!.amount),
                'Payment reference': payBy.reference,
              }.entries.map(row),
              pw.Text(
                'Put the payment reference in the remarks of the transfer.',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ],
        ),
      );
    return doc.save();
  }

  static pw.Widget _bold(String text, double size) => pw.Text(
    text,
    style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
  );

  static pw.Widget _sample() => pw.Text(
    'SAMPLE - NOT A VALID DOCUMENT',
    style: const pw.TextStyle(fontSize: 9, color: PdfColors.red800),
  );
}
