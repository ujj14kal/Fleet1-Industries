import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/primary_button.dart';

/// Shows the FLEET1 price. Nothing is booked until the user confirms here.
/// Pops with the new shipment.
class MBookingReviewScreen extends StatefulWidget {
  final Map<String, dynamic> booking;
  final BookingQuote quote;
  const MBookingReviewScreen({
    super.key,
    required this.booking,
    required this.quote,
  });
  @override
  State<MBookingReviewScreen> createState() => _MBookingReviewScreenState();
}

class _MBookingReviewScreenState extends State<MBookingReviewScreen> {
  /// Kept for every retry, so this booking can only be made once.
  String _key = newRequestKey();
  late BookingQuote _quote = widget.quote;
  bool _saving = false;
  String? _error;

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String message;
    try {
      final shipment = await industryRepository.createBooking(_quote.id, _key);
      if (mounted) Navigator.pop(context, shipment);
      return;
    } on RepositoryException catch (e) {
      message = e.code == RepositoryException.quoteExpired
          ? await _newPrice()
          : e.message;
    } catch (_) {
      message =
          'We could not confirm your booking. Please try again: it will not '
          'be booked twice.';
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _error = message;
      });
    }
  }

  Future<String> _newPrice() async {
    try {
      _quote = await industryRepository.quoteBooking(widget.booking);
      _key = newRequestKey();
      return 'The price had expired. Check the new price and confirm again.';
    } catch (e) {
      return errorMessage(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking, q = _quote.price;
    final full = b['load_type_required'] == 'full_load';
    final truck = kTruckCatalogue
        .where((t) => t['id'] == b['truck_type_required'])
        .firstOrNull;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: Fleet1AppBar(
          title: 'Review & Price',
          onBack: _saving ? null : () => Navigator.pop(context),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SectionLabel('FLEET1 price'),
            AppCard(
              child: Column(
                children: [
                  InfoRow('Estimated distance', '${q.distanceKm} km'),
                  InfoRow(
                    full ? 'Full truck freight' : 'Part load freight',
                    formatRupees(q.freight),
                  ),
                  if (q.handling > 0)
                    InfoRow('Package handling', formatRupees(q.handling)),
                  InfoRow(q.gstLabel, formatRupees(q.gst)),
                  const Divider(height: 20, color: AppColors.border),
                  InfoRow('Total', formatRupees(q.total), strong: true),
                ],
              ),
            ),
            if (AppConfig.useSampleData) ...[
              const SizedBox(height: 10),
              const Notice(
                'Sample rates, not the final FLEET1 price list.',
                kind: NoticeKind.warning,
              ),
            ],
            const SizedBox(height: 24),
            const SectionLabel('Pickup'),
            AppCard(
              child: Column(
                children: [
                  InfoRow(
                    'Address',
                    '${b['pickup_address']}, ${b['pickup_city']} ${b['pickup_pincode']}',
                  ),
                  InfoRow(
                    'Contact',
                    '${b['pickup_contact_name']} · ${b['pickup_contact_phone']}',
                  ),
                  InfoRow(
                    'Date',
                    formatDate(DateTime.parse(b['pickup_date'] as String)),
                  ),
                  if (b['pickup_instructions'] != null)
                    InfoRow('Instructions', '${b['pickup_instructions']}'),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const SectionLabel('Delivery'),
            AppCard(
              child: Column(
                children: [
                  InfoRow(
                    'Address',
                    '${b['receiver_address']}, ${b['receiver_city']} ${b['receiver_pincode']}',
                  ),
                  InfoRow(
                    'Receiver',
                    '${b['receiver_name']} · ${b['receiver_phone']}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const SectionLabel('Goods'),
            AppCard(
              child: Column(
                children: [
                  InfoRow('Description', '${b['goods_description']}'),
                  InfoRow(
                    'Packages',
                    '${b['quantity']} × ${b['packaging_type']}',
                  ),
                  InfoRow('Total weight', formatKg(b['weight'] as num?)),
                  InfoRow(
                    'Booking type',
                    full ? 'FTL · Full truck' : 'PTL · Part load',
                  ),
                  if (truck != null) InfoRow('Vehicle', '${truck['name']}'),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Notice(_error!, kind: NoticeKind.error),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Confirm Booking · ${formatRupees(q.total)}',
              onTap: _confirm,
              loading: _saving,
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Edit Details',
              outline: true,
              onTap: _saving ? null : () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
