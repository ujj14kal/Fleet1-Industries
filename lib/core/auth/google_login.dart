import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';

import '../config/login_config.dart';
import 'number_proof.dart' show LoginProblem;

/// What Google says about the person. Our server checks it with Google's keys.
typedef GoogleProof = ({String idToken, String nonce});

/// Lets the person choose a Google account. Null when they closed the list.
Future<GoogleProof?> chooseGoogleAccount() async {
  final google = GoogleSignIn.instance;
  Object cause = StateError('Google gave no proof of the account');
  try {
    await (_starting ??= google.initialize(
      serverClientId: LoginConfig.googleClientId,
      nonce: sha256.convert(utf8.encode(_nonce)).toString(),
    ));
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    // So that the next time asks again which account to use.
    await google.signOut();
    if (idToken != null) return (idToken: idToken, nonce: _nonce);
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled ||
        e.code == GoogleSignInExceptionCode.interrupted) {
      return null;
    }
    cause = PlatformException(code: e.code.name, message: e.description);
  }
  throw LoginProblem(
    'Google sign-in is not working right now. Please sign in another way.',
    cause: cause,
  );
}

const noGoogleLogin =
    'This Google account has no FLEET1 login. Choose the one with the email '
    'your company added, or sign in another way.';

Future<void>? _starting;

/// Ties Google's answer to this start of the app.
final _nonce = base64Url.encode(
  List.generate(24, (_) => Random.secure().nextInt(256)),
);
