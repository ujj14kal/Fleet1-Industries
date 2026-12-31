import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' show ClientException;

import '../config/firebase_start.dart';
import '../errors/error_report.dart';

/// Why signing in did not work, in words for the person.
class LoginProblem implements Exception, HasCause {
  const LoginProblem(this.message, {this.cause});
  final String message;

  /// Set when it is our fault or Google's, and not the person's.
  @override
  final Object? cause;

  static const wrongCode = LoginProblem('That code is not correct.');

  @override
  String toString() => message;
}

/// Proves that this person holds a mobile number. Firebase does it today.
/// Another SMS company needs only another class like [FirebaseNumberProof] and
/// its check on the server (`functions/phone_login/provers.ts`).
abstract interface class NumberProof {
  /// Sends an SMS to [phone] (+91…) and completes when it is on its way.
  /// [onRead] gets the code if the phone reads it by itself. It is empty when
  /// the number was proven without one.
  Future<void> send(String phone, void Function(String code) onRead);

  /// The proof for our server. May be asked again after a failed connection.
  Future<String> check(String code);

  Future<void> forget();
}

class FirebaseNumberProof implements NumberProof {
  String? _verification;
  int? _resend;
  PhoneAuthCredential? _ready;
  User? _user;

  /// Firebase starts only when somebody asks for a code, not with the app.
  Future<FirebaseAuth> _auth() async {
    await startFirebase();
    return FirebaseAuth.instance;
  }

  @override
  Future<void> send(String phone, void Function(String code) onRead) =>
      _named(() async {
        final auth = await _auth();
        _verification = _ready = _user = null;
        final sent = Completer<void>();
        await auth.verifyPhoneNumber(
          phoneNumber: phone,
          forceResendingToken: _resend,
          timeout: const Duration(seconds: 60),
          codeSent: (id, resend) {
            _verification = id;
            _resend = resend;
            if (!sent.isCompleted) sent.complete();
          },
          verificationCompleted: (credential) {
            _ready = credential;
            if (!sent.isCompleted) sent.complete();
            onRead(credential.smsCode ?? '');
          },
          verificationFailed: (e) {
            if (!sent.isCompleted) sent.completeError(e);
          },
          codeAutoRetrievalTimeout: (id) => _verification = id,
        );
        // Google may first ask the person to prove that they are not a robot.
        await sent.future.timeout(const Duration(minutes: 2));
      });

  @override
  Future<String> check(String code) => _named(() async {
    // A code works once. If only our server was out of reach, use it again.
    if (_user == null) {
      final ready = _ready;
      final PhoneAuthCredential credential;
      if (ready != null && (ready.smsCode ?? code) == code) {
        credential = ready;
      } else if (_verification case final id?) {
        credential = PhoneAuthProvider.credential(
          verificationId: id,
          smsCode: code,
        );
      } else {
        throw LoginProblem.wrongCode;
      }
      final auth = await _auth();
      _user = (await auth.signInWithCredential(credential)).user;
    }
    return (await _user!.getIdToken())!;
  });

  @override
  Future<void> forget() async {
    _verification = _ready = _user = _resend = null;
    if (firebaseStarted) await FirebaseAuth.instance.signOut();
  }

  static Future<T> _named<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw switch (e.code) {
        'invalid-verification-code' => LoginProblem.wrongCode,
        'session-expired' || 'code-expired' => const LoginProblem(
          'This code has expired. Ask for a new one.',
        ),
        'too-many-requests' => const LoginProblem(
          'Too many tries with this phone. Wait a few hours, or sign in with '
          'your email.',
        ),
        'network-request-failed' => ClientException('No connection'),
        'invalid-phone-number' => const LoginProblem(
          'Enter a valid 10-digit mobile number.',
        ),
        _ => LoginProblem(
          'SMS codes are not working right now. Please sign in with your '
          'email.',
          cause: e,
        ),
      };
    }
  }
}
