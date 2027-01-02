import 'package:flutter/widgets.dart';

/// The truck on the "How should it travel?" cards, with its boxes: all yours,
/// or half of the space left for other goods.
class CargoTruck extends StatelessWidget {
  const CargoTruck({super.key, required this.full});
  final bool full;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/load_${full ? 'full' : 'part'}.webp',
    width: 96,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}
