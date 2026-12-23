import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// A truck photo from the catalogue, or the drawn truck when it is missing.
class TruckAssetImage extends StatelessWidget {
  const TruckAssetImage({super.key, required this.asset});
  final String asset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: Image.asset(
      asset,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => const F1Rig(width: 80),
    ),
  );
}
