import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../support/support_screens.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatKg, formatRupees, goBack;
import 'm_create_shipment_screen.dart';
import 'm_damage_card.dart';
import 'm_rebook.dart';
import 'm_shipment_cancel.dart';
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

class MShipmentDetailScreen extends StatefulWidget {
  final String shipmentId;
  const MShipmentDetailScreen({super.key, required this.shipmentId});
  @override
  State<MShipmentDetailScreen> createState() => _MShipmentDetailScreenState();
}

class _MShipmentDetailScreenState extends State<MShipmentDetailScreen>
    with AsyncLoad<MShipmentDetailScreen>, FreshWhenSeen {
  @override
  void refresh() => load();

  ShipmentModel? _shipment;
  List<StatusUpdate> _updates = [];
  DeliveryProof? _proof;
  List<DamageReport> _damage = [];
  DeliveryCode? _code;
  Invoice? _invoice;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    _changes = industryRepository
        .shipmentChanges(widget.shipmentId)
        .listen(
          (_) => industryDataChanged.value++,
          onError: (Object e) => noteError(e, what: 'live_updates'),
        );
    load();
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  @override
  Future<VoidCallback> fetch() async {
    final id = widget.shipmentId;
    final ((shipment, updates), (proof, damage)) = await together(
      together(
        industryRepository.getShipment(id),
        industryRepository.getStatusUpdates(id),
      ),
      together(
        industryRepository.getProof(id),
        industryRepository.getDamageReports(id),
      ),
    );
    // The server makes the invoice at delivery, so do not ask earlier.
    final invoice = shipment?.status == 'delivered'
        ? await industryRepository.getInvoiceForShipment(id)
        : null;
    final code =
        shipment?.status == 'in_transit_to_receiver' &&
            (AuthService.profile.value?.canBook ?? true)
        ? await _deliveryCode(id)
        : null;
    return () {
      _code = code;
      _shipment = shipment;
      _updates = updates;
      _proof = proof;
      _damage = damage;
      _invoice = invoice;
    };
  }

  /// The rest of the page is still good without it.
  Future<DeliveryCode?> _deliveryCode(String id) async {
    try {
      return await industryRepository.getDeliveryCode(id);
    } catch (e, s) {
      noteError(e, stack: s, what: 'get_delivery_code');
      return null;
    }
  }

  /// Why a change was not saved.
  RepositoryException? _refused;

  Future<void> _change(ShipmentModel s) async {
    setState(() => _refused = null);
    final result = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<Object>(MaterialPageRoute(builder: (_) => MCreateTab(editing: s)));
    if (!mounted || result == null) return;
    if (result is RepositoryException) {
      setState(() => _refused = result);
      return unawaited(load());
    }
    showF1Toast(
      context,
      'Booking changed. If you printed its QR tags, print them again.',
    );
  }

  Future<void> _receipt(ShipmentModel s) async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        'Booking-${s.displayCode}',
        await PdfService.bookingReceipt(s, profile),
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'booking_pdf');
      if (mounted) showF1Toast(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _shipment;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: 'Shipment details',
            onBack: () => goBack(context, '/m/shipments'),
          ),
          Expanded(
            child: loading
                ? const _Skeleton()
                : error != null
                ? ShipmentLoadFailed(error: error!, onRetry: load)
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(F1Space.gutter),
                    child: s == null
                        ? F1Empty(
                            icon: F1Icons.shipments,
                            title: 'Shipment not found',
                            body: 'It may belong to another company',
                            action: 'See all shipments',
                            onAction: () => context.go('/m/shipments'),
                          )
                        : _body(s),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _body(ShipmentModel s) {
    final status = F1Status.of(s.status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: F1Space.s12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: 12,
              children: [
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      shipmentPlace(s),
                      style: F1Text.heading.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                F1AtMost(share: .4, child: F1Badge(status)),
              ],
            ),
            if (_news(s, status) case final news?)
              Text(news, style: F1Text.sub),
          ],
        ),
        if (_refused case final refused?)
          F1Notice(
            title: 'Your changes were not saved',
            body: refused.message,
            kind: F1NoticeKind.warn,
          ),
        // Only while it can still be put right.
        if (_proof case final proof?
            when DateTime.now().difference(proof.deliveredAt).inDays < 3)
          const F1Notice(
            title: 'Is anything damaged or missing?',
            body:
                'Report it at once with photos, and tell your insurer. The '
                'transporter is responsible for goods damaged during the trip, '
                'not FLEET1.',
          ),
        if (s.isAskedToCancel) ShipmentCancelling(shipment: s),
        if (_code case final code?)
          _CodeCard(key: ValueKey(code.code), shipment: s, code: code),
        if (s.truckNumber != null)
          _DriverCard(shipment: s)
        else if (status.stage == 0)
          const _WaitingCard(),
        if (_damage.isNotEmpty) DamageCard(reports: _damage, total: s.quantity),
        if (s.canEdit)
          F1Button(
            'Change booking',
            kind: F1ButtonKind.ghost,
            onPressed: () => _change(s),
          ),
        if (s.isTrackable)
          F1Button.go(
            'Track truck',
            onPressed: () => context.go('/m/tracking?id=${s.id}'),
          ),
        RebookButton(s),
        F1Button(
          'Report an issue',
          kind: F1ButtonKind.ghost,
          onPressed: () => reportShipmentIssue(
            context,
            '/m',
            id: s.id,
            code: s.displayCode,
            status: s.status,
          ),
        ),
        ReportedIssues(
          desk: industryRepository.support,
          home: '/m',
          fresh: industryDataChanged,
          shipmentId: s.id,
        ),
        F1Panel(
          padding: EdgeInsets.zero,
          zones: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Flexible(child: Text(s.displayCode, style: F1Text.name)),
                  Flexible(
                    child: Text(
                      'Booked ${_dayAndTime(s.createdAt)}',
                      textAlign: TextAlign.end,
                      style: F1Text.sub,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: _Path(from: s.pickupCity, to: s.receiverCity),
            ),
            F1Specs([
              ('Goods', s.goodsDescription),
              ('Units', '${s.quantity ?? '—'}'),
              ('Weight', formatKg(s.weight)),
              if (s.goodsValue case final v?) ('Goods value', formatRupees(v)),
              if (s.ewayBill case final e?) ('E-way bill', e),
            ]),
          ],
        ),
        F1Panel(
          zones: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Receiver in ${s.receiverCity}', style: F1Text.sub),
                      Text(s.receiverName, style: F1Text.name),
                    ],
                  ),
                ),
                if (canCall(s.receiverPhone))
                  _CallButton(name: s.receiverName, phone: s.receiverPhone),
              ],
            ),
          ],
        ),
        F1Panel(
          zones: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 12,
              children: [
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text('Track history', style: F1Text.heading),
                  ),
                ),
                if (_updates.isNotEmpty)
                  Flexible(
                    child: Text(
                      _updates.length == 1
                          ? '1 update'
                          : '${_updates.length} updates',
                      textAlign: TextAlign.end,
                      style: F1Text.sub,
                    ),
                  ),
              ],
            ),
            if (_updates.isEmpty)
              Text('No updates yet', style: F1Text.sub)
            else
              F1Timeline(shipmentEvents(s, _updates)),
          ],
        ),
        _section('Tags and documents', [
          F1Row(
            title: 'Package QR tags',
            sub: '${s.quantity ?? 1} to print and attach',
            onTap: () => context.push('/m/shipment/${s.id}/tags'),
          ),
          F1Row(title: 'Booking receipt', sub: 'PDF', onTap: () => _receipt(s)),
          F1Row(
            title: 'Delivery proof',
            sub: _proof == null
                ? 'Available after delivery'
                : 'Received by ${_proof!.receivedBy}',
            onTap: _proof == null
                ? null
                : () => context.push('/m/shipment/${s.id}/proof'),
          ),
          F1Row(
            title: 'Invoice',
            sub: _invoice == null
                ? s.isDelivered
                      ? 'FLEET1 is preparing your bill'
                      : 'Comes after delivery'
                : '${_invoice!.number} · ${_invoice!.statusLabel}',
            onTap: _invoice == null
                ? null
                : () => context.push('/m/invoice/${_invoice!.id}'),
          ),
        ]),
        _section('Pickup and delivery', [
          if (joinFilled([s.pickupAddress, s.pickupCity, s.pickupPincode])
              case final pickup?)
            F1Fact('Pickup', pickup),
          if (joinFilled([s.pickupContactName, s.pickupContactPhone])
              case final contact?)
            F1Fact('Pickup contact', contact),
          if (s.pickupDate != null)
            F1Fact('Pickup date', formatDate(s.pickupDate!)),
          if (joinFilled([s.pickupInstructions]) case final note?)
            F1Fact('Pickup details', note),
          if (joinFilled([s.receiverAddress, s.receiverCity, s.receiverPincode])
              case final delivery?)
            F1Fact('Delivery', delivery),
          if (joinFilled([s.receiverInstructions]) case final note?)
            F1Fact('Delivery details', note),
          F1Fact('Receiver phone', s.receiverPhone),
        ]),
        _section('Load and truck', [
          F1Fact(
            'Packages',
            '${s.quantity ?? '—'} × ${s.packagingType ?? 'package'}',
          ),
          if (s.loadTypeRequired != null) F1Fact('Load', s.loadTypeFullLabel),
          if (s.truckTypeRequired != null)
            F1Fact('Truck type', s.truckTypeLabel),
          F1Fact('Truck number', s.truckNumber ?? 'Not assigned yet'),
          if (s.driverName != null) F1Fact('Driver', s.driverName!),
          if (s.driverPhone != null) F1Fact('Driver phone', s.driverPhone!),
        ]),
        if (!s.isAskedToCancel) ShipmentCancelling(shipment: s),
      ],
    );
  }

  Widget _section(String title, List<Widget> zones) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: F1Space.s8),
      F1ListHead(title),
      F1Panel(padding: EdgeInsets.zero, zones: zones),
    ],
  );

  /// The newest thing known, under the heading.
  String? _news(ShipmentModel s, F1Status status) {
    if (status.stage == 0) {
      return s.pickupDate == null
          ? null
          : 'Pickup planned for ${shipmentDay(s.pickupDate!)}';
    }
    final at = _proof?.deliveredAt ?? _updates.lastOrNull?.createdAt;
    if (at == null) return null;
    return status == F1Status.delivered
        ? 'Delivered on ${_dayAndTime(at)}'
        : 'Updated ${_dayAndTime(at)}';
  }

  static String _dayAndTime(DateTime at) =>
      '${shipmentDay(at)}, ${shipmentTime(at)}';
}

/// From and to, joined by a line that grows with the text.
class _Path extends StatelessWidget {
  const _Path({required this.from, required this.to});
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final city = F1Text.title.copyWith(height: 26 / 22);
    Widget stop(String name, String what) => Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 12,
      children: [
        Expanded(child: Text(name, style: city)),
        F1AtMost(share: .4, child: Text(what, style: F1Text.sub)),
      ],
    );
    // To the middle of the first and the last line of text.
    final inset = MediaQuery.textScalerOf(context).scale(13) - 5;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: inset,
          bottom: inset,
          width: 10,
          child: const F1RouteLine(),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: Column(
            spacing: 16,
            children: [stop(from, 'Pickup'), stop(to, 'Delivery')],
          ),
        ),
      ],
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({required this.name, required this.phone});
  final String name;
  final String phone;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Call $name',
    button: true,
    excludeSemantics: true,
    onTap: () => callPhone(context, phone),
    child: F1Button(
      'Call',
      kind: F1ButtonKind.ghost,
      small: true,
      expand: false,
      onPressed: () => callPhone(context, phone),
    ),
  );
}

/// The outline shared by the two cards about the truck.
class _TruckCard extends StatelessWidget {
  const _TruckCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: F1Colors.surface,
      borderRadius: F1Radius.md,
      border: Border.all(color: F1Colors.line),
    ),
    child: Row(spacing: 12, children: children),
  );
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.shipment});
  final ShipmentModel shipment;

  @override
  Widget build(BuildContext context) {
    final name = shipment.driverName;
    return _TruckCard(
      children: [
        if (name != null) F1Avatar(name, size: 44, navy: true),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(name ?? 'Your truck', style: F1Text.rowName),
              F1Plate(shipment.truckNumber!),
              if (shipment.transporterName case final transporter?)
                Text('With $transporter', style: F1Text.sub),
            ],
          ),
        ),
        if (canCall(shipment.driverPhone))
          _CallButton(name: name ?? 'driver', phone: shipment.driverPhone!),
      ],
    );
  }
}

/// The driver stands at the receiver and needs these six digits from them.
class _CodeCard extends StatefulWidget {
  const _CodeCard({super.key, required this.shipment, required this.code});
  final ShipmentModel shipment;
  final DeliveryCode code;

  @override
  State<_CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends State<_CodeCard> {
  Timer? _end;

  @override
  void initState() {
    super.initState();
    if (widget.code.works) {
      _end = Timer(
        widget.code.expiresAt.difference(DateTime.now()),
        () => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DeliveryCode(:code, :expiresAt, :works) = widget.code;
    final name = widget.shipment.receiverName;
    if (!works) {
      return const F1Notice(
        title: 'The delivery code has expired',
        body: 'The driver can send a new one. It will show here.',
      );
    }
    return Semantics(
      liveRegion: true,
      child: F1Panel(
        zones: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text('Delivery code', style: F1Text.sub),
                    Text(
                      '${code.substring(0, 3)} ${code.substring(3)}',
                      // Read out one by one, not as a number.
                      semanticsLabel: code.split('').join(' '),
                      style: F1Text.claim,
                    ),
                    Text(
                      'Valid until '
                      '${DateFormat('h:mm a').format(expiresAt.toLocal())}',
                      style: F1Text.sub,
                    ),
                  ],
                ),
              ),
              if (canCall(widget.shipment.receiverPhone))
                _CallButton(name: name, phone: widget.shipment.receiverPhone),
            ],
          ),
          Text(
            'Pass this code on to the receiver, $name. When the goods arrive, '
            'the receiver tells it to the driver to mark the delivery '
            'completed.',
            style: F1Text.body,
          ),
          const F1Notice(
            title:
                'Do not tell the driver this code before the goods arrive at '
                'the destination',
            body:
                'First count and check the goods. If something is damaged or '
                'missing, tell the driver to note it and take photos. The code '
                'confirms the delivery.',
            kind: F1NoticeKind.warn,
          ),
        ],
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard();

  @override
  Widget build(BuildContext context) => _TruckCard(
    children: [
      ExcludeSemantics(
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(
            // Stands still for people who ask their phone for less movement.
            value: MediaQuery.disableAnimationsOf(context) ? .25 : null,
            strokeWidth: 3,
            color: F1Colors.amber,
            backgroundColor: F1Colors.line,
          ),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text('Waiting for a truck', style: F1Text.rowName),
            Text('You will see its number plate here', style: F1Text.sub),
          ],
        ),
      ),
    ],
  );
}

/// The shape of the page while it loads.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    padding: EdgeInsets.all(F1Space.gutter),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: F1Space.s12,
      children: [
        F1Skeleton(width: 160, height: 25),
        F1Skeleton(width: 200, height: 14),
        F1Skeleton(height: 70, radius: F1Radius.md),
        F1Skeleton(height: 240, radius: F1Radius.card),
        F1Skeleton(height: 80, radius: F1Radius.card),
        F1Skeleton(height: 280, radius: F1Radius.card),
      ],
    ),
  );
}
