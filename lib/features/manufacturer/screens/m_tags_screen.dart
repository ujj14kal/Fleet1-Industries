import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/pdf_service.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/primary_button.dart';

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
      if (mounted) showMessage(context, 'Could not create the PDF.');
    }
    if (mounted) setState(() => _printing = false);
  }

  void _show(PackageTag tag) => showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 240,
              child: QrImageView(data: tag.qrData, semanticsLabel: 'QR code'),
            ),
            const SizedBox(height: 12),
            Text(
              tag.packageId,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(tag.printedCode),
            Text('Package ${tag.number} of ${tag.total}'),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(
      title: 'Package QR Tags',
      onBack: () => goBack(context),
    ),
    body: whenLoaded(() {
      final tags = _found();
      return _shipment == null || _tags.isEmpty
          ? const Center(child: Text('No tags for this shipment.'))
          : Column(
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                        sliver: SliverList.list(
                          children: [
                            const Notice(
                              'Print these and attach one to each package. They '
                              'are scanned at pickup and again at delivery.',
                            ),
                            if (_tags.length > 8) ...[
                              const SizedBox(height: 12),
                              SearchBox(
                                hint: 'Find a package by its number',
                                controller: _search,
                                onSearch: (_) => setState(() {}),
                              ),
                            ],
                            if (tags.isEmpty) ...[
                              const SizedBox(height: 24),
                              const Center(child: Text('No package matches.')),
                            ],
                          ],
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.all(20),
                        sliver: SliverGrid.builder(
                          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220,
                            // The QR stays the same size when letters are large.
                            mainAxisExtent:
                                160 +
                                MediaQuery.textScalerOf(context).scale(40),
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: tags.length,
                          itemBuilder: (_, i) => AppCard(
                            onTap: () => _show(tags[i]),
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Expanded(
                                  child: QrImageView(
                                    data: tags[i].qrData,
                                    padding: EdgeInsets.zero,
                                    semanticsLabel: 'QR code',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FittedBox(
                                  child: Text(
                                    tags[i].packageId,
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${tags[i].number} of ${tags[i].total}',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: PrimaryButton(
                      label: 'Print or Share ${_tags.length} Tags',
                      icon: Icons.print_outlined,
                      loading: _printing,
                      onTap: _print,
                    ),
                  ),
                ),
              ],
            );
    }),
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
