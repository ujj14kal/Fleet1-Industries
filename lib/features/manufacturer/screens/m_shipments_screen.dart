import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

class MShipmentsTab extends StatefulWidget {
  final int initialTab;
  const MShipmentsTab({super.key, this.initialTab = 0});

  @override
  State<MShipmentsTab> createState() => _MShipmentsTabState();
}

class _MShipmentsTabState extends State<MShipmentsTab>
    with SingleTickerProviderStateMixin, FreshWhenSeen {
  @override
  void refresh() => _list.refresh();

  static const _groups = [
    ShipmentGroup.all,
    ShipmentGroup.active,
    ShipmentGroup.delivered,
    ShipmentGroup.cancelled,
  ];
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _search = '';
  late int _tab;
  late final _list = PagedController<ShipmentModel>(
    (after) => industryRepository.listShipments(
      group: _groups[_tab],
      search: _search,
      after: after,
    ),
  );

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _tabCtrl = TabController(
      length: _groups.length,
      vsync: this,
      initialIndex: _tab,
    )..addListener(_onTab);
    _list.refresh();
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
    _list.dispose();
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onTab() {
    if (_tab == _tabCtrl.index) return;
    _tab = _tabCtrl.index;
    // May run while the tab is being changed from a rebuild.
    scheduleMicrotask(() {
      if (mounted) _list.refresh(clear: true);
    });
  }

  /// The server searches from 3 letters.
  void _onSearch(String text) {
    final search = text.length < 3 ? '' : text;
    if (search == _search) return;
    _search = search;
    _list.refresh(clear: true);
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
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          labelStyle: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          tabs: const [
            Tab(text: 'All'),
            Tab(text: 'Active'),
            Tab(text: 'Delivered'),
            Tab(text: 'Cancelled'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SearchBox(
              hint: 'Search by ID, goods, city',
              controller: _searchCtrl,
              onSearch: _onSearch,
            ),
          ),
          // List
          Expanded(
            child: PagedListView(
              controller: _list,
              itemBuilder: (s) => ShipmentCard(shipment: s),
              emptyText: 'No shipments found.',
            ),
          ),
        ],
      ),
    );
  }
}
