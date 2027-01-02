import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../design/design.dart';
import 'm_shipment_cancel.dart';

/// Shown right after a booking is made.
class ShipmentConfirmationScreen extends StatelessWidget {
  final ShipmentModel shipment;
  const ShipmentConfirmationScreen({super.key, required this.shipment});

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: shipment.displayCode));
    showF1Toast(context, 'Shipment code copied');
  }

  @override
  Widget build(BuildContext context) {
    final units = shipment.quantity ?? 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: F1Colors.background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(alignment: Alignment.centerLeft, child: _Tick()),
                  const SizedBox(height: 20),
                  Semantics(
                    header: true,
                    child: Text('Shipment booked', style: F1Text.claim),
                  ),
                  const SizedBox(height: 4),
                  F1Route(
                    shipment.pickupCity,
                    shipment.receiverCity,
                    style: F1Text.name,
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          shipment.displayCode,
                          style: F1Text.body.copyWith(color: F1Colors.ink2),
                        ),
                      ),
                      const SizedBox(width: 4),
                      F1Link('Copy code', onTap: () => _copy(context)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  F1Panel(
                    padding: EdgeInsets.zero,
                    zones: [
                      F1Fact('Goods', shipment.goodsDescription),
                      F1Fact(
                        'Travels as',
                        shipment.loadTypeRequired == 'full_load'
                            ? 'Full truck'
                            : 'Part load',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Our team will assign a transporter shortly. The live map '
                    'starts once a truck is assigned.',
                    style: F1Text.body.copyWith(color: F1Colors.ink2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'There is nothing to pay now. The bill will come on your '
                    'Billing and payments page.',
                    style: F1Text.body.copyWith(color: F1Colors.ink2),
                  ),
                  const SizedBox(height: 16),
                  NoCancelling(code: shipment.displayCode),
                  const SizedBox(height: 20),
                  F1Button.go(
                    'Track it',
                    onPressed: () => context.push('/m/shipment/${shipment.id}'),
                  ),
                  const SizedBox(height: 12),
                  F1Button(
                    'Get QR tags ($units)',
                    kind: F1ButtonKind.navy,
                    onPressed: () =>
                        context.push('/m/shipment/${shipment.id}/tags'),
                  ),
                  const SizedBox(height: 12),
                  F1Button(
                    'Book another',
                    kind: F1ButtonKind.ghost,
                    onPressed: () => context.go('/m/create'),
                  ),
                  const SizedBox(height: 4),
                  F1Link('Back to home', onTap: () => context.go('/m/home')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: .4, end: 1.0),
    duration: F1Motion.of(context, const Duration(milliseconds: 500)),
    curve: Curves.easeOutBack,
    builder: (_, value, child) => Transform.scale(scale: value, child: child),
    child: Container(
      width: 88,
      height: 88,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: F1Colors.greenTint,
        shape: BoxShape.circle,
      ),
      child: const F1Icon(F1Icons.check, size: 44, color: F1Colors.greenInk),
    ),
  );
}
