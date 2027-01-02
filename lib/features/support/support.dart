import 'dart:math';

/// Issues that people report inside the app, and the answers. FLEET1 answers on
/// the Customer issues page of its admin portal. The files in this folder are
/// the same in both apps: change them in both.
enum SupportTopic {
  latePickup('Late pickup', 'late_pickup'),
  lateDelivery('Late delivery', 'late_delivery'),
  driver('Truck or driver'),
  goods('Damaged or missing goods'),
  details('Wrong details'),
  payment('Bill or payment'),
  booking('A booking'),
  account('Login or account'),
  app('App problem'),
  terms('Question about the terms'),
  other('Something else'),

  /// Cannot be chosen: they begin at a booking, or at a request to the API.
  cancel('Cancel a booking'),
  api('API problem');

  final String label;
  final String? _server;
  const SupportTopic(this.label, [this._server]);

  /// What the server calls it.
  String get code => _server ?? name;

  static SupportTopic parse(Object? code) =>
      values.firstWhere((t) => t.code == code, orElse: () => other);

  /// For somebody who has not agreed to the terms: there is no booking yet.
  static const beforeTerms = [terms, account, app, other];

  /// What can be wrong now. Goods that were not picked up cannot be damaged,
  /// and a delivered truck is not late. [status] is null without a booking.
  static List<SupportTopic> fitting(String? status) => switch (status) {
    null => const [booking, payment, account, app, terms, other],
    'cancelled' => const [payment, app, other],
    'pending' ||
    'assigned' => const [latePickup, driver, details, payment, app, other],
    'delivered' => const [goods, driver, details, payment, app, other],
    _ => const [lateDelivery, goods, driver, details, payment, app, other],
  };
}

/// A booking as the form shows it.
typedef SupportBooking = ({
  String id,
  String code,
  String route,
  String status,
});

enum SupportStatus {
  open('Waiting for FLEET1'),
  answered('Answered'),
  solved('Solved');

  final String label;
  const SupportStatus(this.label);

  static SupportStatus parse(Object? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => open);
}

class SupportMessage {
  final String id, body;
  final bool fromFleet1;
  final DateTime at;
  const SupportMessage(this.id, this.body, this.at, {required this.fromFleet1});

  factory SupportMessage.fromJson(Map<String, dynamic> j) => SupportMessage(
    j['id'] as String,
    j['body'] as String,
    DateTime.parse(j['created_at'] as String),
    fromFleet1: j['from_fleet1'] as bool,
  );
}

/// A request of the company's own system to the order API, as it was reported.
class ReportedRequest {
  final String what;
  final bool live;
  final DateTime at;
  final String? orderNumber, reason, message, requestId;
  const ReportedRequest({
    required this.what,
    required this.live,
    required this.at,
    this.orderNumber,
    this.reason,
    this.message,
    this.requestId,
  });

  factory ReportedRequest.fromJson(Map<String, dynamic> j) => ReportedRequest(
    what: j['what'] as String,
    live: j['live'] as bool,
    at: DateTime.parse(j['at'] as String),
    orderNumber: j['order_number'] as String?,
    reason: (j['reason'] as Map?)?['name'] as String?,
    message: j['message'] as String?,
    requestId: j['request_id'] as String?,
  );
}

class SupportRequest {
  /// [code] is what people say on the phone: `HELP-1A2B3C4D`.
  final String id, code, lastMessage;
  final SupportTopic topic;
  final SupportStatus status;
  final DateTime lastMessageAt;
  final String? shipmentId, shipmentCode;

  /// Answers also go there by email.
  final String? email;

  /// Only with [SupportTopic.api].
  final ReportedRequest? reported;

  /// Oldest first. Empty in a list of requests.
  final List<SupportMessage> messages;

  const SupportRequest({
    required this.id,
    required this.code,
    required this.topic,
    required this.status,
    required this.lastMessage,
    required this.lastMessageAt,
    this.shipmentId,
    this.shipmentCode,
    this.email,
    this.reported,
    this.messages = const [],
  });

  factory SupportRequest.fromJson(Map<String, dynamic> j) => SupportRequest(
    id: j['id'] as String,
    code: j['code'] as String,
    topic: SupportTopic.parse(j['topic']),
    status: SupportStatus.parse(j['status']),
    lastMessage: j['last_message'] as String,
    lastMessageAt: DateTime.parse(j['last_message_at'] as String),
    shipmentId: j['shipment_id'] as String?,
    shipmentCode: j['shipment_code'] as String?,
    email: j['reply_email'] as String?,
    reported: j['api'] == null
        ? null
        : ReportedRequest.fromJson(Map<String, dynamic>.from(j['api'] as Map)),
    messages: [
      for (final m in j['messages'] as List? ?? const [])
        SupportMessage.fromJson(Map<String, dynamic>.from(m as Map)),
    ],
  );
}

const kSupportPage = 20;

/// Every write takes a `key`. Sending again with the same key does it once.
abstract interface class SupportDesk {
  /// The person's own issues, newest first, continuing after [after]. With
  /// [shipmentId] only those about one booking. [search] finds the number, the
  /// booking and the words of the conversation.
  Future<List<SupportRequest>> list({
    SupportRequest? after,
    String? shipmentId,
    SupportStatus? status,
    String search = '',
  });
  Future<SupportRequest> get(String id);
  Future<SupportRequest> open(
    SupportTopic topic,
    String message, {
    String? shipmentId,

    /// FLEET1's answers also go there. Empty is fine.
    String email = '',
    required String key,
  });
  Future<SupportRequest> send(String id, String message, {required String key});
  Future<SupportRequest> solve(String id, {required String key});
}

/// Calls the server's functions, through the app's own way of calling them.
class ServerSupport implements SupportDesk {
  final Future<dynamic> Function(String name, [Map<String, dynamic>? params])
  _rpc;
  const ServerSupport(this._rpc);

  static SupportRequest _read(dynamic row) =>
      SupportRequest.fromJson(Map<String, dynamic>.from(row as Map));

  @override
  Future<List<SupportRequest>> list({
    SupportRequest? after,
    String? shipmentId,
    SupportStatus? status,
    String search = '',
  }) async => [
    for (final row
        in await _rpc('list_support_requests', {
              'p_before': after?.lastMessageAt.toUtc().toIso8601String(),
              'p_before_id': after?.id,
              'p_limit': kSupportPage,
              'p_shipment_id': ?shipmentId,
              'p_status': ?status?.name,
              if (search.isNotEmpty) 'p_search': search,
            })
            as List)
      _read(row),
  ];

  @override
  Future<SupportRequest> get(String id) async =>
      _read(await _rpc('get_support_request', {'p_id': id}));

  @override
  Future<SupportRequest> open(
    SupportTopic topic,
    String message, {
    String? shipmentId,
    String email = '',
    required String key,
  }) async => _read(
    await _rpc('open_support_request', {
      'p_topic': topic.code,
      'p_message': message,
      'p_shipment_id': shipmentId,
      'p_key': key,
      if (email.isNotEmpty) 'p_email': email,
    }),
  );

  @override
  Future<SupportRequest> send(
    String id,
    String message, {
    required String key,
  }) async => _read(
    await _rpc('send_support_message', {
      'p_request_id': id,
      'p_message': message,
      'p_key': key,
    }),
  );

  @override
  Future<SupportRequest> solve(String id, {required String key}) async => _read(
    await _rpc('set_support_solved', {
      'p_request_id': id,
      'p_solved': true,
      'p_key': key,
    }),
  );
}

/// Stands in for the server in sample mode. Forgets everything on restart.
class SampleSupport implements SupportDesk {
  /// Runs before every call, so that sample mode can be slow or offline.
  final Future<void> Function()? reach;
  SampleSupport({this.reach});

  final _all = <String, SupportRequest>{};
  final _done = <String, String>{};

  SupportRequest _find(String id) =>
      _all[id] ?? (throw StateError('Request not found.'));

  Future<SupportRequest> _once(
    String key,
    SupportRequest Function() work,
  ) async {
    await reach?.call();
    if (_done[key] case final id?) return _find(id);
    final r = work();
    _all[r.id] = r;
    _done[key] = r.id;
    return r;
  }

  SupportRequest _with(
    SupportRequest r,
    SupportStatus status, [
    String? body,
    bool fromFleet1 = false,
  ]) => SupportRequest(
    id: r.id,
    code: r.code,
    topic: r.topic,
    status: status,
    shipmentId: r.shipmentId,
    shipmentCode: r.shipmentCode,
    email: r.email,
    reported: r.reported,
    lastMessage: body ?? r.lastMessage,
    lastMessageAt: body == null ? r.lastMessageAt : DateTime.now(),
    messages: [
      ...r.messages,
      if (body != null)
        SupportMessage(
          '${r.id}-${r.messages.length}',
          body,
          DateTime.now(),
          fromFleet1: fromFleet1,
        ),
    ],
  );

  /// For tests: what FLEET1 would write in the portal.
  void answer(String id, String body) =>
      _all[id] = _with(_find(id), SupportStatus.answered, body, true);

  @override
  Future<List<SupportRequest>> list({
    SupportRequest? after,
    String? shipmentId,
    SupportStatus? status,
    String search = '',
  }) async {
    await reach?.call();
    final all = [
      for (final r in _all.values)
        if ((shipmentId == null || r.shipmentId == shipmentId) &&
            (status == null || r.status == status) &&
            [
              r.code,
              r.shipmentCode ?? '',
              for (final m in r.messages) m.body,
            ].any((t) => t.toLowerCase().contains(search.toLowerCase())))
          r,
    ]..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    final from = after == null ? 0 : all.indexWhere((r) => r.id == after.id);
    return all.skip(after == null ? 0 : from + 1).take(kSupportPage).toList();
  }

  @override
  Future<SupportRequest> get(String id) async {
    await reach?.call();
    return _find(id);
  }

  @override
  Future<SupportRequest> open(
    SupportTopic topic,
    String message, {
    String? shipmentId,
    String email = '',
    ReportedRequest? reported,
    required String key,
  }) => _once(key, () {
    final n = '${Random().nextInt(0x7fffffff).toRadixString(16)}${_all.length}';
    return _with(
      SupportRequest(
        id: 'sample-help-$n',
        code: 'HELP-${n.toUpperCase()}',
        topic: topic,
        status: SupportStatus.open,
        lastMessage: message,
        lastMessageAt: DateTime.now(),
        shipmentId: shipmentId,
        shipmentCode: shipmentId == null ? null : 'your shipment',
        email: email.isEmpty ? null : email,
        reported: reported,
      ),
      SupportStatus.open,
      message,
    );
  });

  @override
  Future<SupportRequest> send(
    String id,
    String message, {
    required String key,
  }) => _once(key, () => _with(_find(id), SupportStatus.open, message));

  @override
  Future<SupportRequest> solve(String id, {required String key}) =>
      _once(key, () => _with(_find(id), SupportStatus.solved));
}
