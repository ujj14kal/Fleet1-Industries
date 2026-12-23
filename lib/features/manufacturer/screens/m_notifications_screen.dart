import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

class MNotificationsScreen extends StatefulWidget {
  const MNotificationsScreen({super.key});
  @override
  State<MNotificationsScreen> createState() => _MNotificationsScreenState();
}

class _MNotificationsScreenState extends State<MNotificationsScreen>
    with FreshWhenSeen {
  @override
  void refresh() => _list.refresh();

  NoticeFilter _filter = NoticeFilter.all;
  late final _list = PagedController<AppNotification>(
    (after) =>
        industryRepository.listNotifications(filter: _filter, after: after),
  );

  @override
  void initState() {
    super.initState();
    _list.refresh();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _markRead([String? id]) async {
    try {
      await industryRepository.markRead(id);
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e));
    }
  }

  void _open(AppNotification n) {
    _markRead(n.id);
    if (n.route != null) context.push(n.route!);
  }

  static const _icons = {
    'booking': Icons.inventory_2_outlined,
    'tracking': Icons.local_shipping_outlined,
    'delivery': Icons.check_circle_outline_rounded,
    'billing': Icons.receipt_long_outlined,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(
      title: 'Notifications',
      onBack: () => goBack(context),
      actions: [
        TextButton(
          onPressed: _markRead,
          child: const Text(
            'Mark all read',
            style: TextStyle(color: AppColors.primaryAmber),
          ),
        ),
      ],
    ),
    body: PagedListView(
      controller: _list,
      itemBuilder: _tile,
      header: FilterChips(
        options: const {
          NoticeFilter.all: 'All',
          NoticeFilter.unread: 'Unread',
          NoticeFilter.booking: 'Bookings',
          NoticeFilter.tracking: 'Tracking',
          NoticeFilter.delivery: 'Deliveries',
          NoticeFilter.billing: 'Billing',
        },
        selected: _filter,
        onSelected: (f) {
          setState(() => _filter = f);
          _list.refresh(clear: true);
        },
      ),
      emptyText: 'No notifications here.',
    ),
  );

  Widget _tile(AppNotification n) => AppCard(
    onTap: () => _open(n),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(_icons[n.type], color: AppColors.primaryNavy, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                n.title,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: n.read ? FontWeight.w500 : FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(n.body, style: GoogleFonts.inter(fontSize: 13, height: 1.4)),
              const SizedBox(height: 4),
              Text(
                formatDateTime(n.createdAt),
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (!n.read)
          Semantics(
            label: 'Unread',
            child: const Icon(
              Icons.circle,
              size: 10,
              color: AppColors.primaryAmber,
            ),
          ),
      ],
    ),
  );
}
