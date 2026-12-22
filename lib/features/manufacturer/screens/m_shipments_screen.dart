import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/models/profile_model.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/shipment_service.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/truck_loader.dart';

class MShipmentsTab extends StatefulWidget {
  final int initialTab;
  const MShipmentsTab({super.key, this.initialTab = 0});

  @override
  State<MShipmentsTab> createState() => _MShipmentsTabState();
}

class _MShipmentsTabState extends State<MShipmentsTab>
    with SingleTickerProviderStateMixin {
  ProfileModel? _profile;
  final List<ShipmentModel> _items = [];
  ({int all, int active, int delivered})? _counts;
  bool _loading = true, _loadingMore = false, _hasMore = false;
  bool _failed = false;
  String _search = '';
  int _tab = 0;
  // Goes up on every reload, so a slow old reply cannot overwrite a newer one.
  int _request = 0;
  Timer? _searchDelay;
  late TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _tabCtrl.addListener(_onTabChanged);
    _scrollCtrl.addListener(() {
      if (_scrollCtrl.position.extentAfter < 400) _loadMore();
    });
    _load();
  }

  @override
  void didUpdateWidget(covariant MShipmentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tabCtrl.index = widget.initialTab;
    }
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabCtrl.index == _tab) return;
    _tab = _tabCtrl.index;
    _load();
  }

  void _onSearchChanged(String value) {
    // Wait for a pause in typing before asking the database.
    _searchDelay?.cancel();
    _searchDelay = Timer(const Duration(milliseconds: 350), () {
      _search = value.trim();
      _load();
    });
  }

  Future<List<ShipmentModel>> _fetchPage(int offset) {
    return ShipmentService.getManufacturerShipmentPage(
      _profile!.id,
      offset: offset,
      activeOnly: _tab == 1,
      deliveredOnly: _tab == 2,
      search: _search,
    );
  }

  /// Loads the first page. [showLoader] is false for pull-to-refresh, which
  /// draws its own spinner over the list.
  Future<void> _load({bool showLoader = true}) async {
    final request = ++_request;
    setState(() {
      _loading = showLoader;
      _loadingMore = false;
      _failed = false;
    });
    try {
      _profile ??= await AuthService.getCurrentProfile();
      if (_profile == null) return;
      final (counts, page) = await (
        ShipmentService.getManufacturerShipmentCounts(_profile!.id),
        _fetchPage(0),
      ).wait;
      if (!mounted || request != _request) return;
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
      setState(() {
        _counts = (
          all: counts.all,
          active: counts.active,
          delivered: counts.delivered,
        );
        _items
          ..clear()
          ..addAll(page);
        _hasMore = page.length == ShipmentService.shipmentPageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _items.clear();
        _hasMore = false;
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final request = _request;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetchPage(_items.length);
      if (!mounted || request != _request) return;
      // A shipment created meanwhile shifts the pages, so skip repeats.
      final seen = _items.map((s) => s.id).toSet();
      setState(() {
        _items.addAll(page.where((s) => !seen.contains(s.id)));
        _hasMore = page.length == ShipmentService.shipmentPageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryNavy,
        elevation: 0,
        title: Text(
          'My Shipments',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: AppColors.primaryAmber,
          unselectedLabelColor: Colors.white60,
          indicatorColor: AppColors.primaryAmber,
          indicatorWeight: 2.5,
          labelStyle: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          tabs: [
            Tab(text: 'All (${_counts?.all ?? 0})'),
            Tab(text: 'Active (${_counts?.active ?? 0})'),
            Tab(text: 'Delivered (${_counts?.delivered ?? 0})'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search bar
          Container(
            color: AppColors.white,
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search by ID, goods, city...',
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textMuted,
                  size: 20,
                ),
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                hintStyle: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          // List
          Expanded(
            child: _loading
                ? const Center(
                    child: TruckLoader(message: 'Loading shipments...'),
                  )
                : _items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.inbox_rounded,
                          size: 48,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _failed
                              ? 'Could not load shipments'
                              : 'No shipments found',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (_failed)
                          TextButton(
                            onPressed: _load,
                            child: const Text('Try again'),
                          ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    color: AppColors.primaryAmber,
                    onRefresh: () => _load(showLoader: false),
                    child: ListView.separated(
                      controller: _scrollCtrl,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: _items.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        if (i < _items.length) {
                          return _ShipmentListTile(shipment: _items[i]);
                        }
                        return Center(
                          child: _loadingMore
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: CircularProgressIndicator(
                                    color: AppColors.primaryAmber,
                                  ),
                                )
                              : TextButton(
                                  onPressed: _loadMore,
                                  child: const Text('Load more'),
                                ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ShipmentListTile extends StatelessWidget {
  final ShipmentModel shipment;
  const _ShipmentListTile({required this.shipment});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                shipment.displayCode,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryAmber,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (shipment.loadTypeRequired != null) ...[
                LoadTypeBadge(loadType: shipment.loadTypeRequired!),
                const SizedBox(width: 6),
              ],
              StatusBadge(status: shipment.status),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.radio_button_checked,
                size: 12,
                color: AppColors.primaryNavy,
              ),
              const SizedBox(width: 6),
              Text(
                shipment.pickupCity,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
              ),
              const Icon(
                Icons.location_on,
                size: 12,
                color: AppColors.secondaryRed,
              ),
              const SizedBox(width: 6),
              Text(
                shipment.receiverCity,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 12,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                shipment.goodsDescription,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 12),
              const Icon(
                Icons.calendar_today_outlined,
                size: 11,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                DateFormat('d MMM').format(shipment.createdAt),
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          if (shipment.truckTypeRequired != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.local_shipping_rounded,
                  size: 12,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Truck required: ${shipment.truckTypeLabel}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
