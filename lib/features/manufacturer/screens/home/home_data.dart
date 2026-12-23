import '../../../../core/models/shipment_model.dart';
import '../../../../core/repositories/industry_repository.dart';
import '../../../../design/design.dart';
import '../../../../shared/widgets/async_load.dart';

/// Everything the home screen shows, loaded in one go.
class HomeData {
  const HomeData({
    required this.summary,
    this.stages,
    this.sendAgain = const [],
  });

  final DashboardSummary summary;

  /// Shipments at each of [F1Status.stages]. Null when the company has more on
  /// the road than the app may count: then only the server's totals are shown.
  final List<int>? stages;

  /// The latest delivered shipment of each route, newest first.
  final List<ShipmentModel> sendAgain;

  /// Booked, but no truck has collected it yet.
  int get waiting => stages?.first ?? summary.active - summary.inTransit;

  /// The server has totals but not one for each step. Up to this many pages of
  /// active shipments are read to work the steps out.
  static const mostPages = 5;
  static const _routes = 2;

  static Future<HomeData> load(
    IndustryRepository repo, {
    required bool canBook,
  }) async {
    final (summary, (active, done)) = await together(
      repo.dashboardSummary(),
      together(
        repo.listShipments(group: ShipmentGroup.active),
        canBook
            ? repo.listShipments(group: ShipmentGroup.delivered)
            : Future.value(const PageOf<ShipmentModel>([], null)),
      ),
    );
    return HomeData(
      summary: summary,
      stages: await _count(repo, summary, active),
      sendAgain: _latestOfEachRoute(done.items),
    );
  }

  /// Counts the steps from every active shipment, never from some of them.
  static Future<List<int>?> _count(
    IndustryRepository repo,
    DashboardSummary summary,
    PageOf<ShipmentModel> first,
  ) async {
    if (summary.active > mostPages * kPageSize) return null;
    final rows = [...first.items];
    var next = first.next;
    for (var page = 1; next != null && page < mostPages; page++) {
      final more = await repo.listShipments(
        group: ShipmentGroup.active,
        after: next,
      );
      rows.addAll(more.items);
      next = more.next;
    }
    // The server's own total is the proof that none is missing.
    if (rows.length != summary.active) return null;
    final counts = List.filled(F1Status.stages.length, 0);
    for (final s in rows) {
      final stage = F1Status.of(s.status).stage;
      if (stage >= 0) counts[stage]++;
    }
    counts.last = summary.delivered;
    return counts;
  }

  static List<ShipmentModel> _latestOfEachRoute(List<ShipmentModel> rows) {
    final seen = <String>{};
    return rows.where((s) => seen.add(s.route)).take(_routes).toList();
  }
}
