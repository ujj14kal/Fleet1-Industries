import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import 'm_shipment_parts.dart';

/// What the driver found damaged before loading. FLEET1 has checked every
/// report that arrives here.
class DamageCard extends StatelessWidget {
  const DamageCard({super.key, required this.reports, required this.total});
  final List<DamageReport> reports;
  final int? total;

  @override
  Widget build(BuildContext context) => F1Panel(
    zones: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Semantics(
            header: true,
            child: Text('Goods damaged before loading', style: F1Text.heading),
          ),
          Text(
            'The driver found this at the pickup, before the goods were '
            'loaded. FLEET1 has checked the photos.',
            style: F1Text.sub,
          ),
        ],
      ),
      for (final r in reports)
        Column(
          key: ValueKey(r.id),
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(_damaged(r), style: F1Text.name),
            Text(
              '${r.packages.length == 1 ? 'Package' : 'Packages'} '
              '${r.packages.join(', ')}',
              style: F1Text.body,
            ),
            if (r.note case final note?) Text(note, style: F1Text.body),
            Text(
              'Reported ${shipmentDay(r.createdAt)}, '
              '${shipmentTime(r.createdAt)}',
              style: F1Text.sub,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (i, path) in r.photos.indexed)
                  _Photo(path, name: 'Photo ${i + 1} of the damage'),
              ],
            ),
          ],
        ),
    ],
  );

  String _damaged(DamageReport r) {
    final n = r.packages.length, all = total ?? n;
    final word = all == 1 ? 'package' : 'packages';
    return total == null ? '$n $word damaged' : '$n of $all $word damaged';
  }
}

/// A small photo that opens large.
class _Photo extends StatefulWidget {
  const _Photo(this.path, {required this.name});
  final String path, name;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late Future<Uint8List> _photo = industryRepository.damagePhoto(widget.path);
  static const _width = 136.0, _height = 102.0;

  void _again() {
    final again = industryRepository.damagePhoto(widget.path);
    setState(() {
      _photo = again;
    });
  }

  Widget _broken() => Center(
    child: Text(
      'This photo could not be shown',
      textAlign: TextAlign.center,
      style: F1Text.sub,
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _photo,
    builder: (context, photo) {
      if (photo.connectionState != ConnectionState.done) {
        return const F1Skeleton(
          width: _width,
          height: _height,
          radius: F1Radius.md,
        );
      }
      final data = photo.data;
      if (data == null) {
        return F1Button(
          'Load the photo again',
          kind: F1ButtonKind.ghost,
          small: true,
          expand: false,
          onPressed: _again,
        );
      }
      void open() => showF1Sheet<void>(
        context,
        title: 'Photo of the damage',
        builder: (_) => ClipRRect(
          borderRadius: F1Radius.md,
          child: InteractiveViewer(
            maxScale: 5,
            child: Image.memory(
              data,
              semanticLabel: 'The damaged goods, taken by the driver',
              errorBuilder: (_, _, _) => _broken(),
            ),
          ),
        ),
      );
      return Semantics(
        button: true,
        label: widget.name,
        excludeSemantics: true,
        onTap: open,
        child: GestureDetector(
          onTap: open,
          child: ClipRRect(
            borderRadius: F1Radius.md,
            child: SizedBox(
              width: _width,
              height: _height,
              child: Image.memory(
                data,
                fit: BoxFit.cover,
                cacheWidth: 408,
                errorBuilder: (_, _, _) => _broken(),
              ),
            ),
          ),
        ),
      );
    },
  );
}
