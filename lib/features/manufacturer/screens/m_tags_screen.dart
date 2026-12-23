import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import 'm_shipment_parts.dart';

class MTagsScreen extends StatefulWidget {
  final String shipmentId;
  const MTagsScreen({super.key, required this.shipmentId});
  @override
  State<MTagsScreen> createState() => _MTagsScreenState();
}

class _MTagsScreenState extends State<MTagsScreen> with AsyncLoad<MTagsScreen> {
  ShipmentModel? _shipment;
  List<PackageTag> _tags = [];
  bool _printing = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<VoidCallback> fetch() async {
    final (shipment, tags) = await together(
      industryRepository.getShipment(widget.shipmentId),
      industryRepository.getTags(widget.shipmentId),
    );
    return () {
      _shipment = shipment;
      _tags = tags;
    };
  }

  Future<void> _print() async {
    setState(() => _printing = true);
    try {
      final s = _shipment!;
      await PdfService.share(
        'QR-tags-${s.displayCode}',
        await PdfService.tags(s, _tags),
      );
    } catch (_) {
      if (mounted) showF1Toast(context, 'Could not create the PDF.');
    }
    if (mounted) setState(() => _printing = false);
  }

  void _show(PackageTag tag) => showF1Sheet<void>(
    context,
    title: tag.packageId,
    builder: (_) => Column(
      spacing: 4,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: AspectRatio(
            aspectRatio: 1,
            child: QrImageView(data: tag.qrData, semanticsLabel: 'QR code'),
          ),
        ),
        Text(tag.printedCode, textAlign: TextAlign.center, style: F1Text.name),
        Text(
          'Package ${tag.number} of ${tag.total}',
          textAlign: TextAlign.center,
          style: F1Text.sub,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ready = !loading && error == null;
    final hasTags = ready && _shipment != null && _tags.isNotEmpty;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: 'Package QR Tags',
            onBack: () => goBack(context),
            child: hasTags && _tags.length > 8
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: F1Space.gutter,
                    ),
                    child: ShipmentSearch(
                      placeholder: 'Package number',
                      controller: _search,
                      onSearch: (_) => setState(() {}),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: loading
                ? const _Skeleton()
                : error != null
                ? ShipmentLoadFailed(error: error!, onRetry: load)
                : hasTags
                ? _grid()
                : const SingleChildScrollView(
                    padding: EdgeInsets.all(F1Space.gutter),
                    child: F1Empty(
                      icon: F1Icons.units,
                      title: 'No tags',
                      body: 'This shipment has no package tags',
                    ),
                  ),
          ),
          if (hasTags)
            F1ActionBar(
              action: F1Button(
                _tags.length == 1
                    ? 'Print or share 1 tag'
                    : 'Print or share ${_tags.length} tags',
                loading: _printing,
                onPressed: _print,
              ),
            ),
        ],
      ),
    );
  }

  Widget _grid() {
    final tags = _found();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverList.list(
            children: [
              const F1Notice(
                icon: F1Icons.units,
                title: 'Put one tag on each package',
                body: 'They are scanned at pickup and again at delivery.',
              ),
              if (tags.isEmpty) ...[
                const SizedBox(height: 12),
                F1Empty(
                  icon: F1Icons.search,
                  title: 'No package matches',
                  body: 'Try a number from 1 to ${_tags.length}',
                ),
              ],
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              // The QR stays the same size when letters are large.
              mainAxisExtent: 168 + MediaQuery.textScalerOf(context).scale(40),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: tags.length,
            itemBuilder: (_, i) => _tag(tags[i]),
          ),
        ),
      ],
    );
  }

  Widget _tag(PackageTag tag) => Material(
    color: F1Colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: F1Radius.card,
      side: BorderSide(color: F1Colors.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _show(tag),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: QrImageView(
                data: tag.qrData,
                padding: EdgeInsets.zero,
                semanticsLabel: 'QR code',
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(child: Text(tag.packageId, style: F1Text.rowName)),
            Text('${tag.number} of ${tag.total}', style: F1Text.sub),
          ],
        ),
      ),
    ),
  );

  /// "7" finds package 7 first; other text is part of the printed code.
  List<PackageTag> _found() {
    final text = _search.text.trim();
    final number = int.tryParse(text);
    return number != null
        ? _tags.where((t) => t.number == number).toList()
        : _tags
              .where((t) => matchesSearch(text, [t.packageId, t.printedCode]))
              .toList();
  }
}

/// The shape of the page while it loads.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(F1Space.gutter),
    child: Column(
      spacing: 12,
      children: [
        const F1Skeleton(height: 66, radius: F1Radius.md),
        for (var i = 0; i < 3; i++)
          const Row(
            spacing: 12,
            children: [
              Expanded(child: F1Skeleton(height: 208, radius: F1Radius.card)),
              Expanded(child: F1Skeleton(height: 208, radius: F1Radius.card)),
            ],
          ),
      ],
    ),
  );
}
