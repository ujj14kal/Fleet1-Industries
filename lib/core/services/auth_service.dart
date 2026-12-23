import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../data/sample_store.dart';
import '../../shared/widgets/async_load.dart' show together;
import '../models/industry_models.dart' show TeamRole;
import '../models/profile_model.dart';
import '../repositories/backend_call.dart';
import '../repositories/industry_repository.dart';
import 'session_service.dart';

class AuthService {
  static final _client = Supabase.instance.client;

  /// Who is signed in, for parts of the app that depend on the person's role.
  static final ValueNotifier<ProfileModel?> profile = ValueNotifier(null);

  // ── Sign In ───────────────────────────────────────────────
  static Future<AuthResult> signIn(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      return AuthResult.failure('Enter your email and password.');
    }
    if (AppConfig.useSampleData) {
      SampleStore.instance.seed();
      profile.value = SampleStore.instance.profile;
      return AuthResult.success(null, SampleStore.instance.profile!);
    }
    return _attempt(() async {
      final res = await _client.auth
          .signInWithPassword(email: email, password: password)
          .timeout(kNetworkTimeout);
      return _enter(res.user!);
    });
  }

  static Future<AuthResult> _attempt(
    Future<AuthResult> Function() action,
  ) async {
    try {
      return await action();
    } on AuthRetryableFetchException {
      return AuthResult.failure(errorMessage(TimeoutException(null)));
    } on AuthException catch (e) {
      return AuthResult.failure(_mapAuthError(e));
    } catch (e) {
      return AuthResult.failure(errorMessage(e));
    }
  }

  /// Opens the app for this login, or signs it out again if it is not for a
  /// company that books shipments.
  static Future<AuthResult> _enter(User user) async {
    try {
      final loaded = await _loadProfile(user.id);
      await SessionService.saveRole(loaded.role);
      profile.value = loaded;
      return AuthResult.success(user, loaded);
    } on RepositoryException {
      await signOut();
      rethrow;
    }
  }

  // ── Sign Out ──────────────────────────────────────────────
  static Future<void> signOut() async {
    profile.value = null;
    if (AppConfig.useSampleData) {
      SampleStore.instance.signOut();
      return;
    }
    await SessionService.clear();
    try {
      // This phone only; the person may use another one too.
      await _client.auth
          .signOut(scope: SignOutScope.local)
          .timeout(kNetworkTimeout);
    } catch (_) {
      // The phone forgets the login even if the server cannot be told.
    }
  }

  // ── Setting a password: first login, or a forgotten one ───
  /// Emails a code. Returns an error message, or null when it was accepted.
  static Future<String?> sendPasswordCode(String email) async {
    if (AppConfig.useSampleData) return null;
    try {
      await _client.auth.resetPasswordForEmail(email).timeout(kNetworkTimeout);
      return null;
    } on AuthRetryableFetchException catch (e) {
      return errorMessage(e);
    } on AuthException catch (e) {
      return _mapAuthError(e);
    } catch (e) {
      return errorMessage(e);
    }
  }

  /// Checks the emailed code, saves the new password and signs in.
  static Future<AuthResult> setPassword(
    String email,
    String code,
    String password,
  ) => _attempt(() async {
    // A code works once. If only the password was refused, do not ask again.
    if (_client.auth.currentUser?.email != email.toLowerCase()) {
      await _client.auth
          .verifyOTP(type: OtpType.recovery, email: email, token: code)
          .timeout(kNetworkTimeout);
    }
    final res = await _client.auth
        .updateUser(UserAttributes(password: password))
        .timeout(kNetworkTimeout);
    return _enter(res.user!);
  });

  // ── The person's own details ──────────────────────────────
  static Future<void> updateProfile(ProfileModel changed) async {
    if (AppConfig.useSampleData) {
      SampleStore.instance.profile = changed;
    } else {
      await backendCall(
        () => _client.rpc<dynamic>(
          'save_my_profile',
          params: {
            'p_profile': {
              'full_name': changed.fullName,
              'phone': changed.phone,
              'street': changed.street,
              'city': changed.city,
              'state': changed.state,
              'pincode': changed.pincode,
            },
          },
        ),
      );
    }
    profile.value = changed;
  }

  /// Null when nobody is signed in. Throws when the server cannot be reached.
  static Future<ProfileModel?> getCurrentProfile() async {
    if (AppConfig.useSampleData) return SampleStore.instance.profile;
    final user = _client.auth.currentUser;
    if (user == null) return null;
    if (profile.value?.id == user.id) return profile.value;
    return profile.value = await _loadProfile(user.id);
  }

  /// Company and role come from the server's membership table, never the phone.
  static Future<ProfileModel> _loadProfile(String userId) async {
    final (member, details) = await together(
      backendCall(
        () => _client
            .from('organisation_members')
            .select('role, organisations(name, kind)')
            .eq('user_id', userId)
            .maybeSingle(),
      ),
      backendCall(
        () => _client.from('profiles').select().eq('id', userId).single(),
      ),
    );
    final company = member?['organisations'] as Map?;
    if (company?['kind'] != 'industry') {
      throw RepositoryException(
        'NOT_ALLOWED',
        company?['kind'] == 'transporter'
            ? 'This login is for transporters and drivers. Please use the '
                  'FLEET1 Partner app.'
            : 'This login is not part of an active company. Please contact '
                  'FLEET1.',
      );
    }
    return ProfileModel.fromJson({
      ...details,
      'role': 'manufacturer',
      'company_name': company!['name'],
    }, teamRole: TeamRole.values.byName(member!['role'] as String));
  }

  static String _mapAuthError(AuthException e) => switch (e.code) {
    'invalid_credentials' => 'Incorrect email or password.',
    'otp_expired' => 'This code is wrong or has expired. Ask for a new one.',
    'same_password' => 'Choose a password you have not used before.',
    'weak_password' => 'Choose a longer password, at least 8 characters.',
    'over_email_send_rate_limit' ||
    'over_request_rate_limit' => 'Too many tries. Please wait a few minutes.',
    _ => e.message,
  };
}

class AuthResult {
  final bool isSuccess;
  final User? user;
  final ProfileModel? profile;
  final String? error;

  AuthResult._({required this.isSuccess, this.user, this.profile, this.error});

  factory AuthResult.success(User? user, ProfileModel profile) =>
      AuthResult._(isSuccess: true, user: user, profile: profile);

  factory AuthResult.failure(String error) =>
      AuthResult._(isSuccess: false, error: error);
}
