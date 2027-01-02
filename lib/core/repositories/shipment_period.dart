import '../models/shipment_model.dart';
import 'industry_repository.dart';

/// When a shipment was booked, by the calendar of India.
enum ShipmentPeriod {
  any('Any time'),
  month('This month'),
  lastMonth('Last month'),
  quarter('Last 3 months'),
  year('This year'),
  lastYear('Last year');

  const ShipmentPeriod(this.label);
  final String label;

  /// From and until (not included).
  ({DateTime? from, DateTime? until}) bounds([DateTime? at]) {
    const india = Duration(hours: 5, minutes: 30);
    final now = (at ?? DateTime.now()).toUtc().add(india);
    DateTime first(int month) => DateTime.utc(now.year, month).subtract(india);
    return switch (this) {
      any => (from: null, until: null),
      month => (from: first(now.month), until: null),
      lastMonth => (from: first(now.month - 1), until: first(now.month)),
      quarter => (from: first(now.month - 2), until: null),
      year => (from: first(1), until: null),
      lastYear => (from: first(-11), until: first(1)),
    };
  }
}

/// One page of a period. The list runs from new to old, so it starts where the
/// period ends and stops where it began: the server reads only these rows, with
/// the index it already has.
Future<PageOf<ShipmentModel>> shipmentsIn(
  ShipmentPeriod period, {
  required ShipmentGroup group,
  required String search,
  PageCursor? after,
}) async {
  final (:from, :until) = period.bounds();
  final page = await industryRepository.listShipments(
    group: group,
    search: search,
    after:
        after ??
        (until == null
            ? null
            : PageCursor(until, '00000000-0000-0000-0000-000000000000')),
  );
  if (from == null) return page;
  final items = [
    for (final s in page.items)
      if (!s.createdAt.isBefore(from)) s,
  ];
  return PageOf(items, items.length < page.items.length ? null : page.next);
}
