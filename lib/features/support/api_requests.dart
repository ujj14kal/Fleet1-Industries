import 'support.dart';

/// The order API as a customer sees it: what the company's own system sent,
/// how it ended, and the way to report a problem. Only in Fleet1 Logistics.
enum ApiResult {
  ok('Successful'),
  incomplete('Details missing'),
  failed('Failed');

  final String label;
  const ApiResult(this.label);

  static ApiResult parse(Object? name) =>
      values.firstWhere((r) => r.name == name, orElse: () => failed);
}

class ApiRequest {
  final int id;
  final String requestId, what;
  final DateTime at;
  final ApiResult result;
  final String? orderNumber, message;

  /// Why it failed, and what to do about it.
  final String? reason, todo;

  /// More than 1: the same failure so many times at once.
  final int times;

  /// The support request it was reported with.
  final String? reportId;
  final SupportStatus? reportStatus;

  const ApiRequest({
    required this.id,
    required this.requestId,
    required this.what,
    required this.at,
    required this.result,
    this.orderNumber,
    this.message,
    this.reason,
    this.todo,
    this.times = 1,
    this.reportId,
    this.reportStatus,
  });

  factory ApiRequest.fromJson(Map<String, dynamic> j) {
    final why = j['reason'] as Map?, report = j['report'] as Map?;
    return ApiRequest(
      id: j['id'] as int,
      requestId: j['request_id'] as String,
      what: j['what'] as String,
      at: DateTime.parse(j['at'] as String),
      result: ApiResult.parse(j['result']),
      orderNumber: j['order_number'] as String?,
      message: j['message'] as String?,
      reason: why?['name'] as String?,
      todo: why?['todo'] as String?,
      times: j['times'] as int,
      reportId: report?['id'] as String?,
      reportStatus: report == null
          ? null
          : SupportStatus.parse(report['status']),
    );
  }
}

const kApiPage = 20;

abstract interface class ApiDesk {
  /// Whether the company has a key at all. Most do not.
  Future<bool> used();

  /// Newest first, continuing after [after].
  Future<List<ApiRequest>> list({
    required bool live,
    required bool problems,
    ApiRequest? after,
  });

  /// Opens a support request, or joins the open one about the same failure.
  /// Sending again with the same [key] does it once.
  Future<SupportRequest> report(int id, String message, {required String key});
}

class ServerApiDesk implements ApiDesk {
  final Future<dynamic> Function(String name, [Map<String, dynamic>? params])
  _rpc;
  const ServerApiDesk(this._rpc);

  static Map<String, dynamic> _map(dynamic row) =>
      Map<String, dynamic>.from(row as Map);

  @override
  Future<bool> used() async => await _rpc('get_api_access') as bool;

  @override
  Future<List<ApiRequest>> list({
    required bool live,
    required bool problems,
    ApiRequest? after,
  }) async => [
    for (final row
        in await _rpc('list_my_api_requests', {
              'p_live': live,
              'p_problems': problems,
              'p_before': after?.at.toUtc().toIso8601String(),
              'p_before_id': after?.id,
              'p_limit': kApiPage,
            })
            as List)
      ApiRequest.fromJson(_map(row)),
  ];

  @override
  Future<SupportRequest> report(
    int id,
    String message, {
    required String key,
  }) async => SupportRequest.fromJson(
    _map(
      await _rpc('report_api_request', {
        'p_id': id,
        'p_message': message.isEmpty ? null : message,
        'p_key': key,
      }),
    ),
  );
}

/// Stands in for the server in sample mode, with invented requests.
class SampleApiDesk implements ApiDesk {
  final SampleSupport support;
  final Future<void> Function()? reach;
  SampleApiDesk(this.support, {this.reach});

  final _reports = <int, String>{};

  static const _fails = [
    (
      'Send an order',
      ApiResult.incomplete,
      'Order saved, details missing',
      'Send the corrected order, or let FLEET1 correct it.',
      'The receiver needs a 10-digit mobile number.',
    ),
    (
      'Cancel an order',
      ApiResult.failed,
      'Too late for this change',
      'The order has already moved on. Call FLEET1 if it really has to change.',
      'A truck is already arranged. Please call FLEET1 to cancel.',
    ),
    (
      'Send an order',
      ApiResult.failed,
      'Order number used twice',
      'Use a new order number, or correct the first order.',
      'This order was already sent with other details. Nothing was changed.',
    ),
  ];
  static final _start = DateTime.now();

  static bool _live(int i) => i % 9 != 8;
  static ApiRequest _make(int i) {
    final fail = i % 5 == 1 ? _fails[(i ~/ 5) % _fails.length] : null;
    return ApiRequest(
      id: 45 - i,
      requestId: '00000000-0000-4000-8000-${'${45 - i}'.padLeft(12, '0')}',
      what: fail?.$1 ?? (i % 3 == 0 ? 'Follow an order' : 'Send an order'),
      at: _start.subtract(Duration(minutes: 47 * (i + 1))),
      result: fail?.$2 ?? ApiResult.ok,
      orderNumber: 'WEB-${1045 - i}',
      reason: fail?.$3,
      todo: fail?.$4,
      message: fail?.$5,
    );
  }

  @override
  Future<bool> used() async {
    await reach?.call();
    return true;
  }

  @override
  Future<List<ApiRequest>> list({
    required bool live,
    required bool problems,
    ApiRequest? after,
  }) async {
    await reach?.call();
    final rows = [
      for (var i = 0; i < 45; i++)
        if (_live(i) == live) _make(i),
    ].where((r) => !problems || r.result != ApiResult.ok);
    return [
      for (final r
          in rows.where((r) => after == null || r.id < after.id).take(kApiPage))
        if (_reports[r.id] case final help?)
          ApiRequest(
            id: r.id,
            requestId: r.requestId,
            what: r.what,
            at: r.at,
            result: r.result,
            orderNumber: r.orderNumber,
            message: r.message,
            reason: r.reason,
            todo: r.todo,
            reportId: help,
            reportStatus: (await support.get(help)).status,
          )
        else
          r,
    ];
  }

  @override
  Future<SupportRequest> report(
    int id,
    String message, {
    required String key,
  }) async {
    await reach?.call();
    final q = _make(45 - id);
    final help = await support.open(
      SupportTopic.api,
      message.isEmpty ? 'Please look at this.' : message,
      key: key,
      reported: ReportedRequest(
        what: q.what,
        live: _live(45 - id),
        at: q.at,
        orderNumber: q.orderNumber,
        reason: q.reason,
        message: q.message,
        requestId: q.requestId,
      ),
    );
    _reports[id] = help.id;
    return help;
  }
}
