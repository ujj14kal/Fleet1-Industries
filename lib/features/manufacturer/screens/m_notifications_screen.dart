import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart' show PagedController, PagedEnd;
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDateTime, goBack;
import 'm_shipment_parts.dart' show ShipmentSearch;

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
  final _text = TextEditingController();
  String _search = '';
  late final _list = PagedController<AppNotification>(
    (after) => industryRepository.listNotifications(
      filter: _filter,
      search: _search,
      after: after,
    ),
  );

  @override
  void initState() {
    super.initState();
    _list.refresh();
  }

  @override
  void dispose() {
    _list.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _markRead([String? id]) async {
    try {
      await industryRepository.markRead(id);
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
  }

  void _open(AppNotification n) {
    _markRead(n.id);
    if (n.route != null) context.push(n.route!);
  }

  void _show(NoticeFilter filter) {
    setState(() => _filter = filter);
    _list.refresh(clear: true);
  }

  /// From 3 letters, as everywhere.
  void _find(String text) {
    final search = text.length < 3 ? '' : text;
    if (search == _search) return;
    _search = search;
    _list.refresh(clear: true);
  }

  static const _filters = {
    NoticeFilter.all: 'All',
    NoticeFilter.unread: 'Unread',
    NoticeFilter.booking: 'Bookings',
    NoticeFilter.tracking: 'Tracking',
    NoticeFilter.delivery: 'Deliveries',
    NoticeFilter.billing: 'Billing',
    NoticeFilter.support: 'Support',
  };

  static const _icons = {
    'booking': F1Icons.shipments,
    'tracking': F1Icons.tracking,
    'delivery': F1Icons.check,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Notifications',
          onBack: () => goBack(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: F1Space.gutter),
                child: ShipmentSearch(
                  placeholder: 'Booking, bill or city',
                  controller: _text,
                  onSearch: _find,
                ),
              ),
              F1Chips(
                chips: [
                  for (final MapEntry(key: value, value: label)
                      in _filters.entries)
                    (value: value, label: label, count: null),
                ],
                selected: _filter,
                onSelected: _show,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: _list,
            builder: (context, _) => RefreshIndicator(
              color: F1Colors.navy,
              onRefresh: _list.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  F1Space.gutter,
                  8,
                  F1Space.gutter,
                  F1Space.s24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: F1Link('Mark all read', onTap: _markRead),
                  ),
                  if (_list.items.isNotEmpty)
                    F1Panel(
                      padding: EdgeInsets.zero,
                      zones: [for (final n in _list.rows) _row(n)],
                    ),
                  _end(),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _row(AppNotification n) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: () => _open(n),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            _icon(n),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    n.title,
                    style: n.read
                        ? F1Text.rowName.copyWith(
                            color: F1Colors.ink2,
                            fontWeight: FontWeight.w600,
                          )
                        : F1Text.rowName,
                  ),
                  Text(n.body, style: F1Text.sub),
                  Text(
                    formatDateTime(n.createdAt),
                    style: F1Text.fine.copyWith(
                      color: F1Colors.ink3,
                      fontFeatures: F1Text.tabular,
                    ),
                  ),
                ],
              ),
            ),
            if (!n.read)
              Semantics(
                label: 'Unread',
                child: Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: const BoxDecoration(
                    color: F1Colors.amber,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _icon(AppNotification n) {
    final color = n.read ? F1Colors.ink3 : F1Colors.navy;
    // The kit has no drawing of a bill.
    return n.type == 'billing'
        ? SvgPicture.string(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
            'fill="none" stroke="#000" stroke-width="1.75" '
            'stroke-linecap="round" stroke-linejoin="round">'
            '<path d="M6 3.5h12v17l-3-2-3 2-3-2-3 2zM9.25 8.5h5.5M9.25 12.5h5.5"/>'
            '</svg>',
            width: 24,
            height: 24,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          )
        : F1Icon(_icons[n.type] ?? F1Icons.bell, color: color);
  }

  /// What comes after the rows: an error, "nothing here" or more loading.
  Widget _end() {
    if (_list.items.isNotEmpty) {
      return PagedEnd(_list, padding: const EdgeInsets.only(top: 8));
    }
    if (_list.error case final error?) {
      return F1LoadFailed(
        title: 'Could not load',
        body: errorMessage(error),
        onRetry: _list.refresh,
      );
    }
    if (_list.loaded) {
      return F1Empty(
        icon: F1Icons.bell,
        title: 'Nothing here',
        body: _search.isNotEmpty
            ? 'No notification matches. Try another word.'
            : _filter == NoticeFilter.all
            ? 'News about your shipments and bills will show here.'
            : 'No notifications of this kind.',
      );
    }
    return Padding(
      padding: EdgeInsets.zero,
      child: Semantics(
        label: 'Loading',
        child: F1Panel(
          zones: [
            for (var i = 0; i < 4; i++)
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  F1Skeleton(width: 160),
                  F1Skeleton(),
                  F1Skeleton(width: 100, height: 12),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
