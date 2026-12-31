import 'package:flutter/foundation.dart';

import 'number_proof.dart';
import '../errors/error_report.dart';

/// Signing in with a mobile number: our server says whether the number has a
/// login, [NumberProof] proves who holds it, and our server opens the login.
class PhoneLogin {
  PhoneLogin(this._server, this._proof);

  /// Calls the edge function `phone_login`.
  final Future<Map<String, dynamic>> Function(Map<String, String> body) _server;
  final NumberProof _proof;

  /// The code, when the phone has read it from the SMS by itself.
  final ValueNotifier<String?> read = ValueNotifier(null);
  bool _sent = false;

  /// [number] has ten digits. For a number without a login no SMS is sent, and
  /// nothing here says so: that would tell strangers who uses FLEET1.
  Future<void> send(String number) async {
    read.value = null;
    final answer = await _server({'action': 'start', 'phone': number});
    _sent = answer['send'] == true;
    if (_sent) await _proof.send('+91$number', (code) => read.value = code);
  }

  /// What opens the login, once. Safe to ask again after a lost connection.
  Future<String> open(String code) async {
    if (!_sent) throw LoginProblem.wrongCode;
    final proof = await _proof.check(code);
    final answer = await _server({'action': 'finish', 'proof': proof});
    return answer['token_hash'] as String;
  }

  /// Signed in: the proof is not needed any more.
  Future<void> done() async {
    _sent = false;
    try {
      await _proof.forget();
    } catch (e, s) {
      // It ends by itself within the hour.
      noteError(e, stack: s, what: 'phone_login_done');
    }
  }
}
