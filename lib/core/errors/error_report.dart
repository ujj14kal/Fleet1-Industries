import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        AuthException,
        AuthRetryableFetchException,
        FunctionException,
        PostgrestException,
        StorageException;

// The same file is in both apps. It tells FLEET1 what goes wrong (the Errors
// page of the admin portal). Nothing secret leaves the phone, the same error is
// sent once with a count, it waits without internet, and it never causes an
// error itself.

/// Set in `main`. Without it, in sample mode and in tests, nothing is written.
ErrorReporter? errorReporter;

/// Words for the person, made from an error that FLEET1 should see itself.
abstract interface class HasCause {
  Object? get cause;
}

/// Errors that were written down already, on their way up to the screen, and
/// refusals that were just counted. One refusal may be used many times.
final _known = Expando<bool>();
final _counted = Expando<DateTime>();

/// Writes an error down, once however many places it passes. A refusal with a
/// reason is left out here: [noted] has counted it.
void noteError(
  Object error, {
  StackTrace? stack,
  String what = 'page',
  String? code,
  String? kind,
  bool? expected,
  String? booking,
}) {
  try {
    if (error case HasCause(:final cause?)) error = cause;
    if (_isObject(error)) {
      if (_known[error] ?? false) return;
      if (errorReporter?.refusal(error) != null) return;
      _known[error] = true;
    }
    errorReporter?.note(
      error,
      stack: stack,
      what: what,
      code: code,
      kind: kind,
      expected: expected,
      booking: booking,
    );
  } catch (_) {
    // A report never causes another error.
  }
}

/// Runs a call to the server. A refusal with a reason, such as a wrong code, is
/// counted without a name; a fault is written down after the last try.
Future<T> noted<T>(
  String what,
  Future<T> Function() call, {
  String? booking,
}) async {
  try {
    return await call();
  } catch (e, s) {
    final refused = e is HasCause && e.cause != null
        ? null
        : errorReporter?.refusal(e);
    if (refused == null) {
      noteError(e, stack: s, what: what, booking: booking);
      rethrow;
    }
    if (refused.isEmpty) rethrow;
    final now = DateTime.now(), last = _counted[e];
    if (last == null || now.difference(last) > const Duration(seconds: 1)) {
      errorReporter?.note(e, what: what, code: refused, expected: true);
    }
    _counted[e] = now;
    rethrow;
  }
}

/// These values cannot carry a mark.
bool _isObject(Object e) =>
    e is! String && e is! num && e is! bool && e is! Record;

/// What an error is: its code, its words, and whether it is no fault.
({String code, String message, bool expected, bool crash}) describeError(
  Object e,
) {
  ({String code, String message, bool expected, bool crash}) as(
    Object? code,
    String message, {
    bool expected = false,
  }) => (
    code: '${code ?? e.runtimeType}',
    message: message,
    expected: expected,
    crash: false,
  );
  return switch (e) {
    TimeoutException() => as('TIMEOUT', 'The answer took too long'),
    AuthRetryableFetchException(:final statusCode?)
        when statusCode.startsWith('5') =>
      as(statusCode, e.message),
    // No internet for a moment is only counted.
    AuthRetryableFetchException() ||
    http.ClientException() ||
    IOException() => as('UNREACHABLE', '', expected: e is! FileSystemException),
    AuthException() => as(
      e.code ?? 'AUTH',
      e.message,
      expected: _saidNo.contains(e.code),
    ),
    PostgrestException(code: 'PGRST301' || 'PGRST303') => as(
      'SIGNED_OUT',
      '',
      expected: true,
    ),
    PostgrestException(code: 'P0001') => as(
      e.message,
      '',
      expected: e.message != 'FAILED',
    ),
    PostgrestException() => as(e.code, e.message),
    FunctionException(:final Map<dynamic, dynamic> details)
        when details['code'] == 'P0001' =>
      as(details['message'], '', expected: true),
    FunctionException() => as(e.status, 'The function answered ${e.status}'),
    StorageException() => as(e.statusCode, e.message),
    FirebaseException() => as(
      e.code,
      e.message ?? '',
      expected: e.code == 'network-request-failed',
    ),
    PlatformException() => as(e.code, e.message ?? ''),
    // Their full words hold the value itself.
    FormatException() => as('FormatException', e.message),
    Error() => (
      code: '${e.runtimeType}',
      message: e is ArgumentError
          ? '${e.message ?? 'Invalid argument'} (${e.name ?? ''})'
          : '$e'.split('\n').first,
      expected: false,
      crash: true,
    ),
    _ => as(null, '$e'),
  };
}

const _saidNo = {
  'invalid_credentials',
  'otp_expired',
  'signup_disabled',
  'same_password',
  'weak_password',
  'over_email_send_rate_limit',
  'over_request_rate_limit',
  'user_banned',
  ...loginEnded,
};

/// The person must sign in again.
const loginEnded = {
  'session_expired',
  'session_not_found',
  'refresh_token_not_found',
  'refresh_token_already_used',
};

/// Takes out passwords, codes, keys, numbers and names of people. The server
/// does the same again.
String cleanText(String text, int most) {
  var t = text.length > 8000 ? text.substring(0, 8000) : text;
  for (final (find, put) in _secrets) {
    t = t.replaceAllMapped(find, put);
  }
  t = t.trim();
  return t.length > most ? t.substring(0, most) : t;
}

RegExp _any(String find) => RegExp(find, caseSensitive: false);
String _removed(Match _) => '[removed]';
final List<(RegExp, String Function(Match))> _secrets = [
  // What the database says about a row holds the row itself.
  (_any(r'Failing row contains.*'), (_) => 'Failing row contains [removed]'),
  (RegExp(r'\)=\([^)]*\)'), (_) => ')=([removed])'),
  (RegExp(r'[{\[]\s*"[\s\S]*[}\]]'), (_) => '[data removed]'),
  (RegExp(r'[{\[]\s*"[\s\S]*$'), (_) => '[data removed]'),
  // A map of Dart, as it prints itself.
  (RegExp(r'\{\s*\w+: [^}]*\}?'), (_) => '[data removed]'),
  (_any(r'<(!doctype|html)[\s\S]*$'), (_) => '[page removed]'),
  (_any('(https?://[^\\s?#"\'<>)]*)[?#][^\\s"\'<>)]*'), (m) => m[1]!),
  (RegExp(r'eyJ[\w-]+(\.[\w-]*){0,4}'), _removed),
  (_any('\\b(bearer|basic)\\s+[^\\s"\',;]+'), (m) => '${m[1]} [removed]'),
  (
    RegExp(
      r'\b(f1_(live|test)|sb_(secret|publishable)|sk|pk|rk|whsec|xkeysib|xsmtpsib|AIza|ya29)[-_.]?[\w.-]{8,}',
    ),
    _removed,
  ),
  (
    _any(
      r'\b([\w-]*(password|passwd|pwd|passcode|secret|token|api[_-]?key|authorization|cookie|session|otp|pin|cvv|ifsc|utr|upi|account[_ -]?(number|no)?))'
      '(["\']?\\s*(:|=|\\bis\\b)\\s*)("[^"]*"|\'[^\']*\'|[^\\s,;&)]+)',
    ),
    (m) => '${m[1]}${m[4]}[removed]',
  ),
  (
    RegExp('[^\\s@<>"\'(]+@[^\\s@<>"\')]+\\.[^\\s@<>"\').,;]+'),
    (_) => '[email]',
  ),
  (_any(r'\b[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\b'), (_) => '[id]'),
  (RegExp(r'\b[A-Z]{4}0[A-Z0-9]{6}\b'), _removed),
  (RegExp(r'\b(?=\w*\d)(?=\w*[A-Za-z])\w{24,}\b'), _removed),
  // Only the line and column of a file may be long.
  (
    RegExp(r'(\.(?:dart|kt|java)(?::\d+){1,2})|\+?\d([ -]?\d){3,}'),
    (m) => m[1] ?? '[number]',
  ),
];

typedef _Item = Map<String, dynamic>;

class ErrorReporter {
  ErrorReporter({
    required this.app,
    required this.url,
    required this.key,
    required this.version,
    this.refusal = _none,
    this.user = _nobody,
    this.token = _nobody,
    this.place = _nowhere,
    this.show,
    this.box = 'fleet1_errors',
    this.keepOnly = false,
    http.Client? client,
    DateTime Function()? now,
  }) : _client = client,
       _now = now ?? DateTime.now;

  final String app, url, key, version, box;

  /// The code of an error that is a "no" with a reason, or null. Empty for one
  /// that was made from another error, which is written down already.
  final String? Function(Object error) refusal;

  /// Who is signed in, and the proof. The server believes only the proof.
  final String? Function() user, token;

  /// The page that is open.
  String Function() place;

  /// Tells the person, at most every ten seconds.
  void Function(String words)? show;

  /// For a part of the app that runs without the login: it only stores what
  /// happened, and the app sends it when it is open ([takeOver]).
  final bool keepOnly;
  final http.Client? _client;
  final DateTime Function() _now;

  static String? _none(Object _) => null;
  static String? _nobody() => null;
  static String _nowhere() => '';

  static const plain = 'Something went wrong. Please try again.';
  static const _most = 30, _atOnce = 20;
  static const _first = Duration(seconds: 5), _pause = Duration(seconds: 30);
  static const _longest = Duration(minutes: 30), _keep = Duration(days: 7);

  List<_Item> _waiting = [];
  Timer? _timer;
  bool _sending = false, _started = false;
  int _misses = 0;
  DateTime? _sentAt, _shownAt;
  Future<void> _storing = Future.value();

  List<Map<String, dynamic>> get waiting => List.unmodifiable(_waiting);

  /// Done when everything so far is on the phone.
  Future<void> get saved => _storing;

  /// Gets what an earlier visit could not send.
  Future<void> start() async {
    await takeOver(box);
    _started = true;
    if (_waiting.isNotEmpty) _save();
    _plan();
  }

  /// Takes what is stored under [name], for example by a [keepOnly] reporter.
  Future<void> takeOver(String name) => _store((prefs) async {
    await prefs.reload();
    final old = _read(prefs, name);
    if (old.isEmpty) return;
    await prefs.remove(name);
    final oldest = _now().subtract(_keep).millisecondsSinceEpoch;
    for (final item in old) {
      if ((item['at'] as int) > oldest) _add(item);
    }
    await prefs.setString(box, jsonEncode(_waiting));
    _plan();
  });

  @visibleForTesting
  void stop() => _timer?.cancel();

  /// The app is on the screen again.
  void resumed() {
    _misses = 0;
    _timer?.cancel();
    _timer = null;
    _plan();
  }

  void note(
    Object error, {
    StackTrace? stack,
    String what = '',
    String? code,
    String? kind,
    bool? expected,
    String? booking,
  }) {
    try {
      final e = describeError(error);
      final counted = expected ?? e.expected;
      final crash = (kind ?? (e.crash ? 'crash' : 'call')) == 'crash';
      _add({
        'kind': kind ?? (crash ? 'crash' : 'call'),
        'what': cleanText(what, 60),
        'place': cleanText(_try(place) ?? '', 120),
        'code': cleanText(code ?? e.code, 60),
        'expected': counted,
        'message': counted ? '' : cleanText(e.message, 300),
        'detail': counted || !crash || stack == null
            ? ''
            : cleanText('$stack', 3000),
        'booking': ?booking,
        'at': _now().millisecondsSinceEpoch,
        'times': 1,
        'by': _try(user),
      });
      _save();
      _plan();
    } catch (_) {
      // A report never causes another error.
    }
  }

  static T? _try<T>(T Function() get) {
    try {
      return get();
    } catch (_) {
      return null; // Before the login is ready, for example.
    }
  }

  static const _same = ['kind', 'what', 'place', 'code', 'expected', 'by'];
  static final _digits = RegExp(r'\d+');
  static void _addTo(List<_Item> list, _Item item) {
    String words(_Item i) => '${i['message']}'.replaceAll(_digits, '#');
    for (final old in list) {
      if (_same.every((k) => old[k] == item[k]) && words(old) == words(item)) {
        old['times'] = min(
          1000,
          (old['times'] as int) + (item['times'] as int),
        );
        old['at'] = max(old['at'] as int, item['at'] as int);
        if (item['booking'] != null) old['booking'] = item['booking'];
        return;
      }
    }
    if (list.length < _most) list.add(item);
  }

  void _add(_Item item) => _addTo(_waiting, item);

  static List<_Item> _read(SharedPreferences prefs, String name) {
    try {
      return [
        for (final i in jsonDecode(prefs.getString(name) ?? '[]') as List)
          if (i case {'at': int _, 'times': int _}) _Item.from(i),
      ];
    } catch (_) {
      return []; // Cut off, for example by an empty battery.
    }
  }

  /// One step after another. A full phone only costs the reports.
  Future<void> _store(Future<void> Function(SharedPreferences) step) =>
      _storing = _storing
          .then((_) async => step(await SharedPreferences.getInstance()))
          .catchError((Object _) {});

  void _save() => _store((prefs) async {
    if (!keepOnly) {
      await (_waiting.isEmpty
          ? prefs.remove(box)
          // Before the start, what is stored has not been read yet.
          : _started
          ? prefs.setString(box, jsonEncode(_waiting))
          : Future<bool>.value(true));
      return;
    }
    await prefs.reload();
    final all = _read(prefs, box);
    for (final item in _waiting) {
      _addTo(all, item);
    }
    _waiting = [];
    await prefs.setString(box, jsonEncode(all));
  });

  void _plan() {
    if (keepOnly || !_started || _sending || _waiting.isEmpty) return;
    if (_timer != null) return;
    final sent = _sentAt;
    final soon = sent == null ? _first : _pause - _now().difference(sent);
    final wait = _misses > 0
        ? _pause * pow(2, min(_misses, 6)).toInt()
        : soon < _first
        ? _first
        : soon;
    _timer = Timer(wait > _longest ? _longest : wait, () {
      _timer = null;
      unawaited(flush());
    });
  }

  /// Sends what is waiting. An error of another login, or from before the
  /// login, goes without a name.
  Future<void> flush() async {
    if (_sending || keepOnly || _waiting.isEmpty) return;
    _sending = true;
    try {
      final now = _try(user);
      final by = now != null && _waiting.any((i) => i['by'] == now)
          ? now
          : _waiting.first['by'];
      final batch = _waiting.where((i) => i['by'] == by).take(_atOnce).toList();
      final sent = [for (final i in batch) i['times'] as int];
      await _send([
        for (final i in batch) {...i},
      ], by != null && by == now ? _try<String?>(token) : null);
      // What came in the meantime stays.
      for (final (n, i) in batch.indexed) {
        i['times'] = (i['times'] as int) - sent[n];
      }
      _waiting = _waiting.where((i) => (i['times'] as int) > 0).toList();
      _misses = 0;
    } catch (_) {
      _misses++;
    }
    _sentAt = _now();
    _sending = false;
    _save();
    _plan();
  }

  Future<void> _send(List<_Item> items, String? login) async {
    final now = _now().millisecondsSinceEpoch;
    final body = jsonEncode({
      'p_app': app,
      'p_version': version,
      'p_device': _device(),
      'p_items': [
        for (final i in items)
          {
            for (final e in i.entries)
              if (e.key != 'at' && e.key != 'by') e.key: e.value,
            'ago': max(0, (now - (i['at'] as int)) ~/ 1000),
          },
      ],
    });
    final client = _client ?? http.Client();
    final int status;
    try {
      final answer = await client
          .post(
            Uri.parse('$url/rest/v1/rpc/report_errors'),
            headers: {
              'content-type': 'application/json',
              'apikey': key,
              'authorization': 'Bearer ${login ?? key}',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 15));
      status = answer.statusCode;
    } finally {
      if (_client == null) client.close();
    }
    // Anything else that the server refuses, it would refuse every time.
    if (status == 408 || status == 429 || status >= 500) {
      throw const HttpException('later');
    }
    if (status == 401 && login != null) {
      // The login may be renewed any moment. If not: without a name.
      if (_misses < 3) throw const HttpException('later');
      await _send(items, null);
    }
  }

  static String _device() {
    final version = Platform.operatingSystemVersion;
    if (Platform.isIOS) {
      return 'iPhone ${RegExp(r'\d+(\.\d+)*').stringMatch(version) ?? ''}'
          .trim();
    }
    return '${Platform.isAndroid ? 'Android' : Platform.operatingSystem} '
        '${version.length > 40 ? version.substring(0, 40) : version}';
  }

  /// Something broke that nobody expected, so no page has told the person.
  void tell() {
    final now = _now(), last = _shownAt;
    if (last != null && now.difference(last) < const Duration(seconds: 10)) {
      return;
    }
    _shownAt = now;
    _try(() => show?.call(plain));
  }
}
