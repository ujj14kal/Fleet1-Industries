import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_report.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/address_entry.dart';
import 'm_booking_review_screen.dart';
import 'm_check_company_screen.dart';
import 'm_create_shipment_screen.dart';

DateTime tomorrow() =>
    DateUtils.dateOnly(DateTime.now().add(const Duration(days: 1)));

/// Books a finished trip again: this button, a look at the details, and Confirm.
class RebookButton extends StatefulWidget {
  const RebookButton(this.shipment, {super.key, this.small = false});
  final ShipmentModel shipment;

  /// Only a finished trip, and only for people who may book.
  static bool fits(ShipmentModel s) =>
      !s.isActive && (AuthService.profile.value?.canBook ?? true);

  /// Under a row of a list.
  final bool small;

  @override
  State<RebookButton> createState() => _RebookButtonState();
}

class _RebookButtonState extends State<RebookButton> {
  bool _busy = false;

  Future<void> _rebook() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _run();
    } catch (e, s) {
      noteError(e, stack: s, what: 'rebook');
      if (mounted) showF1Toast(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run() async {
    // A list may be old, and the company may have changed the booking since.
    final twins = _openTwin(widget.shipment);
    final s = await industryRepository.getShipment(widget.shipment.id);
    if (!mounted) return;
    if (s == null) return showF1Toast(context, 'This booking was not found.');
    if (s.isActive) {
      return showF1Toast(
        context,
        'This trip is not finished yet. You can book it again after it is delivered.',
      );
    }
    final twin = await twins;
    if (!mounted) return;
    if (!await companyChecked(context) || !mounted) return;
    final root = Navigator.of(context, rootNavigator: true);
    final router = GoRouter.of(context);
    Object? result = BookingReviewResult.edit;
    if (_complete(s)) {
      result = await root.push<Object>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => MBookingReviewScreen(
            booking: _booking(s),
            quote: null,
            again: s,
            twin: twin,
          ),
        ),
      );
    } else {
      // An older booking can miss something that is needed today.
      showF1Toast(context, 'Something is missing. Check every step.');
    }
    if (result == BookingReviewResult.edit) {
      result = await root.push<Object>(
        MaterialPageRoute(builder: (_) => MCreateTab(again: s)),
      );
    }
    if (result is ShipmentModel) router.go('/m/confirm', extra: result);
  }

  @override
  Widget build(BuildContext context) {
    if (!RebookButton.fits(widget.shipment)) {
      return const SizedBox.shrink();
    }
    return Semantics(
      label: widget.small ? widget.shipment.displayCode : null,
      child: F1Button(
        'Rebook',
        kind: widget.small ? F1ButtonKind.soft : F1ButtonKind.ghost,
        small: widget.small,
        expand: !widget.small,
        loading: _busy,
        onPressed: _rebook,
      ),
    );
  }
}

/// The same goods on the same road, booked already and not delivered yet. Only
/// for a warning: two trucks can be meant. Without an answer there is none.
Future<ShipmentModel?> _openTwin(ShipmentModel s) async {
  final goods = s.goodsDescription.trim();
  final search = goods.length < 3 ? s.receiverCity : goods;
  try {
    final page = await industryRepository.listShipments(
      group: ShipmentGroup.active,
      search: search.length > 100 ? search.substring(0, 100) : search,
      limit: 100,
    );
    for (final x in page.items) {
      if (x.goodsDescription.toLowerCase() ==
              s.goodsDescription.toLowerCase() &&
          x.weight == s.weight &&
          x.quantity == s.quantity &&
          x.pickupCity == s.pickupCity &&
          x.receiverCity == s.receiverCity &&
          x.receiverPhone == s.receiverPhone) {
        return x;
      }
    }
  } catch (_) {}
  return null;
}

/// The form would take it as it is. The server has the last word.
bool _complete(ShipmentModel s) {
  String? wrong(
    String who,
    String? name,
    String? phone,
    String? place,
    String city,
    String? pincode,
  ) => addressProblem(
    who: who,
    name: name ?? '',
    phone: phone ?? '',
    placeId: place,
    city: city == '—' ? null : city,
    pincode: pincode ?? '',
  );
  return wrong(
            'pickup',
            s.pickupContactName,
            s.pickupContactPhone,
            s.pickupPlaceId,
            s.pickupCity,
            s.pickupPincode,
          ) ==
          null &&
      wrong(
            'delivery',
            s.receiverName,
            s.receiverPhone,
            s.receiverPlaceId,
            s.receiverCity,
            s.receiverPincode,
          ) ==
          null &&
      (s.quantity ?? 0) > 0 &&
      (s.weight ?? 0) > 0 &&
      (s.goodsValue ?? 0) > 0 &&
      (s.loadTypeRequired != 'full_load' || s.truckTypeRequired != null);
}

/// The same in everything, except what belongs to one trip: its day and its
/// e-way bill.
Map<String, dynamic> _booking(ShipmentModel s) => {
  'goods_description': s.goodsDescription,
  'quantity': s.quantity,
  'packaging_type': s.packagingType ?? 'Box',
  'weight': s.weight,
  'goods_value': s.goodsValue,
  'eway_bill': null,
  'pickup_contact_name': s.pickupContactName,
  'pickup_contact_phone': s.pickupContactPhone,
  'pickup_address': s.pickupAddress ?? '',
  'pickup_place_id': s.pickupPlaceId,
  'pickup_city': s.pickupCity,
  'pickup_state': s.pickupState,
  'pickup_pincode': s.pickupPincode,
  'pickup_date': tomorrow().toIso8601String(),
  'pickup_instructions': s.pickupInstructions,
  'receiver_name': s.receiverName,
  'receiver_phone': s.receiverPhone,
  'receiver_address': s.receiverAddress ?? '',
  'receiver_place_id': s.receiverPlaceId,
  'receiver_instructions': s.receiverInstructions,
  'receiver_city': s.receiverCity,
  'receiver_state': s.receiverState,
  'receiver_pincode': s.receiverPincode,
  'load_type_required': s.loadTypeRequired ?? 'part_load',
  'truck_type_required': s.truckTypeRequired,
};
