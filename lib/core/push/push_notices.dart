import 'dart:async';

import 'package:flutter/foundation.dart';

import 'phone_messages.dart';
import '../errors/error_report.dart';

/// Keeps the server informed which phone belongs to the person signed in, and
/// passes on the notifications that reach it. Trouble here is never shown: all
/// news is in the app too.
class PushNotices {
  PushNotices(
    this._phone, {
    required this.save,
    required this.forget,
    required this.open,
    required this.arrived,
  });

  /// Null where there are no notifications: sample mode, iPhone, tests.
  final PhoneMessages? _phone;
  final Future<void> Function(String token) save;
  final Future<void> Function(String token) forget;

  /// The person tapped a notification.
  final void Function(PhoneNews news) open;

  /// One arrived while the app is open. Android shows nothing then.
  final void Function(PhoneNews news) arrived;

  /// True while the person's phone keeps this app's notifications back.
  final ValueNotifier<bool> off = ValueNotifier(false);

  bool _on = false, _saved = false, _listening = false, _asked = false;
  String? _token;

  /// For a person who is signed in and sees their first page. May be called
  /// again, which helps after a lost connection and after the settings.
  Future<void> start() async {
    final phone = _phone;
    if (phone == null) return;
    try {
      if (_on && _saved) {
        off.value = !await phone.allowed();
        return;
      }
      _on = true;
      await phone.ready();
      if (!_listening) {
        _listening = true;
        phone.opened.listen((n) => _on ? open(n) : null);
        phone.arrived.listen((n) => _on ? arrived(n) : null);
        phone.newTokens.listen((t) => _save(t).catchError(_note));
      }
      final first = await phone.openedWith();
      if (first != null && _on) open(first);
      // The phone asks once. After a no, a notice in the app stays.
      if (!await phone.allowed() && !_asked) {
        _asked = true;
        await phone.ask();
      }
      off.value = !await phone.allowed();
      if (off.value) return;
      final token = await phone.token();
      if (token != null) await _save(token);
    } catch (e) {
      _note(e);
    }
  }

  Future<void> _save(String token) async {
    if (!_on) return;
    _token = token;
    await save(token);
    _saved = _on;
  }

  /// Before signing out, while the server still knows the person.
  Future<void> stop() async {
    final token = _token;
    _on = _saved = off.value = false;
    _token = null;
    if (token == null) return;
    const limit = Duration(seconds: 3);
    try {
      await forget(token).timeout(limit);
    } catch (e) {
      _note(e);
      // The server did not hear it. Then this phone gives up its address.
      await _phone!.dropToken().timeout(limit).catchError(_note);
    }
  }

  static void _note(Object e) {
    debugPrint('Notifications: ${e.runtimeType}');
    // A phone without Google's services has none. That is no fault.
    noteError(
      e,
      what: 'push_notices',
      expected: '$e'.contains(_notHere) ? true : null,
    );
  }

  static final _notHere = RegExp('SERVICE_NOT_AVAILABLE|MISSING_INSTANCEID');
}
