import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/google_login.dart';
import '../auth/number_proof.dart';
import '../auth/phone_login.dart';
import '../config/app_config.dart';
import '../data/sample_store.dart';
import '../errors/error_report.dart';
import '../../shared/widgets/async_load.dart' show together;
import '../push/app_push.dart';
import '../models/industry_models.dart' show TeamRole;
import '../models/profile_model.dart';
import '../../features/terms/terms_page.dart' show Terms;
import '../repositories/backend_call.dart';
import '../repositories/industry_repository.dart';
import 'booking_draft.dart';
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
    if (AppConfig.useSampleData) return _enterSample();
    return _attempt('sign_in', () async {
      final res = await _client.auth
          .signInWithPassword(email: email, password: password)
          .timeout(kNetworkTimeout);
      return _enter(res.user!);
    });
  }

  static AuthResult _enterSample() {
    SampleStore.instance.seed();
    profile.value = SampleStore.instance.profile;
    return AuthResult.success(null, SampleStore.instance.profile!);
  }

  // ── With a mobile number ──────────────────────────────────
  static final _phone = PhoneLogin(
    (body) => _ask(
      'phone_login',
      () async => Map<String, dynamic>.from(
        (await _client.functions.invoke('phone_login', body: body)).data as Map,
      ),
    ),
    FirebaseNumberProof(),
  );

  /// The code, once the phone has read it from the SMS by itself.
  static ValueListenable<String?> get readCode => _phone.read;

  /// Sends a code by SMS. Returns what went wrong, or null.
  static Future<String?> sendPhoneCode(String number) async {
    if (AppConfig.useSampleData) return null;
    try {
      await noted('send_phone_code', () => _phone.send(number));
      return null;
    } catch (e) {
      return e is LoginProblem ? e.message : errorMessage(e);
    }
  }

  static Future<AuthResult> signInWithPhone(String code) async {
    if (AppConfig.useSampleData) return _enterSample();
    return _attempt('sign_in_phone', () async {
      final hash = await _phone.open(code);
      final res = await _client.auth
          .verifyOTP(type: OtpType.magiclink, tokenHash: hash)
          .timeout(kNetworkTimeout);
      await _phone.done();
      return _enter(res.user!);
    });
  }

  // ── With Google ───────────────────────────────────────────
  /// Null when the person closed the list of accounts.
  static Future<AuthResult?> signInWithGoogle() async {
    if (AppConfig.useSampleData) return _enterSample();
    GoogleProof? google;
    final result = await _attempt('sign_in_google', () async {
      google = await chooseGoogleAccount();
      if (google == null) return AuthResult.failure('');
      final res = await _client.auth
          .signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: google!.idToken,
            nonce: google!.nonce,
          )
          .timeout(kNetworkTimeout);
      return _enter(res.user!);
    });
    return google == null && result.error == '' ? null : result;
  }

  /// One call to the server. [what] names it for FLEET1 when it fails.
  static Future<T> _ask<T>(String what, Future<T> Function() call) =>
      noted(what, () => backendCall(call));

  static Future<AuthResult> _attempt(
    String what,
    Future<AuthResult> Function() action,
  ) async {
    try {
      return await noted(what, action);
    } on AuthRetryableFetchException {
      return AuthResult.failure(errorMessage(TimeoutException(null)));
    } on AuthException catch (e) {
      return AuthResult.failure(_mapAuthError(e));
    } on LoginProblem catch (e) {
      return AuthResult.failure(e.message);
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
    await BookingDraft.clear();
    if (AppConfig.useSampleData) {
      SampleStore.instance.signOut();
      return;
    }
    await appPush.stop();
    await SessionService.clear();
    try {
      // This phone only; the person may use another one too.
      await _client.auth
          .signOut(scope: SignOutScope.local)
          .timeout(kNetworkTimeout);
    } catch (e, s) {
      // The phone forgets the login even if the server cannot be told.
      noteError(e, stack: s, what: 'sign_out');
    }
  }

  // ── Setting a password: first login, or a forgotten one ───
  /// Emails a code. Returns an error message, or null when it was accepted.
  static Future<String?> sendPasswordCode(String email) async {
    if (AppConfig.useSampleData) return null;
    try {
      await noted(
        'send_password_code',
        () =>
            _client.auth.resetPasswordForEmail(email).timeout(kNetworkTimeout),
      );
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
  ) => _attempt('set_password', () async {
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
      await _ask(
        'save_my_profile',
        () => _client.rpc<dynamic>(
          'save_my_profile',
          params: {
            'p_profile': {
              'full_name': changed.fullName,
              'phone': changed.phone,
            },
          },
        ),
      );
    }
    profile.value = changed;
  }

  /// The billing details of the company. Only its owner may save them. The
  /// server answers with what is still missing.
  static Future<ProfileModel> saveCompany(CompanyProfile company) async {
    final saved = AppConfig.useSampleData
        ? company
        : CompanyProfile.fromJson(
            _map(
              await _ask(
                'save_company_profile',
                () => _client.rpc<dynamic>(
                  'save_company_profile',
                  params: {'p_profile': company.toJson()},
                ),
              ),
            ),
          );
    return _putCompany(saved);
  }

  /// The owner says that the details on the bills are correct.
  static Future<void> reviewCompany() async {
    if (AppConfig.useSampleData) {
      _putCompany(SampleStore.instance.profile!.company.asReviewed);
      return;
    }
    final json = await backendCall(
      () => _client.rpc<dynamic>('review_company_profile'),
    );
    _putCompany(CompanyProfile.fromJson(_map(json)));
  }

  /// A new name for the company. FLEET1, transporters and new bills see it too.
  static Future<ProfileModel> renameCompany(String name, String key) async {
    if (AppConfig.useSampleData) {
      return profile.value = SampleStore.instance.profile = SampleStore
          .instance
          .profile!
          .change(companyName: name);
    }
    final saved = _map(
      await _ask(
        'rename_company',
        () => _client.rpc<dynamic>(
          'rename_company',
          params: {'p_name': name, 'p_key': key},
        ),
      ),
    );
    return profile.value = profile.value!.change(
      companyName: saved['name'] as String,
    );
  }

  /// Asks again: the owner may have changed it on another phone, or FLEET1 in
  /// the office.
  static Future<void> refreshCompany() async {
    final now = profile.value;
    if (AppConfig.useSampleData || now == null) return;
    // Just loaded, for example when the app starts.
    if (DateTime.now().difference(_companyAt) < const Duration(seconds: 10)) {
      return;
    }
    final company = await _loadCompany();
    // Someone else may have signed in meanwhile.
    if (profile.value?.id == now.id) _putCompany(company);
  }

  /// Agrees to the terms that were on the screen.
  static Future<void> agreeToTerms() async {
    final version = profile.value!.terms.version;
    if (!AppConfig.useSampleData) {
      await _ask(
        'agree_to_terms',
        () => _client.rpc<dynamic>(
          'agree_to_terms',
          params: {'p_version': version},
        ),
      );
    }
    final changed = profile.value?.change(terms: Terms(version: version));
    if (AppConfig.useSampleData) SampleStore.instance.profile = changed;
    profile.value = changed;
  }

  static DateTime _companyAt = DateTime(0);

  static Future<CompanyProfile> _loadCompany() async {
    final json = await _ask(
      'get_company_profile',
      () => _client.rpc<dynamic>('get_company_profile'),
    );
    _companyAt = DateTime.now();
    return CompanyProfile.fromJson(_map(json));
  }

  static Map<String, dynamic> _map(Object? json) =>
      Map<String, dynamic>.from(json as Map);

  static ProfileModel _putCompany(CompanyProfile company) {
    final before = AppConfig.useSampleData
        ? SampleStore.instance.profile!
        : profile.value!;
    final changed = before.change(companyName: company.name, company: company);
    if (AppConfig.useSampleData) SampleStore.instance.profile = changed;
    return profile.value = changed;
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
    final terms = _ask('my_terms', () => _client.rpc<dynamic>('my_terms'));
    // Waited for below; a failure of the others must not leave it unheard.
    terms.ignore();
    final (member, details) = await together(
      _ask(
        'my_company',
        () => _client
            .from('organisation_members')
            .select('role, organisations(name, kind)')
            .eq('user_id', userId)
            .maybeSingle(),
      ),
      _ask(
        'my_profile',
        () => _client.from('profiles').select().eq('id', userId).single(),
      ),
    );
    final company = member?['organisations'] as Map?;
    if (company?['kind'] != 'industry') {
      throw RepositoryException(
        'NOT_ALLOWED',
        company?['kind'] == 'transporter'
            ? 'This login is for transporters and drivers. Please use the '
                  'Fleet1 Network app.'
            : 'This login is not part of an active company. Please contact '
                  'FLEET1.',
      );
    }
    final email = _client.auth.currentUser?.email;
    return ProfileModel.fromJson(
      {
        ...details,
        'role': 'manufacturer',
        'company_name': company!['name'],
        // The server makes one up for a login with a number only.
        'email': email?.endsWith('.invalid') ?? true ? null : email,
      },
      teamRole: TeamRole.values.byName(member!['role'] as String),
      company: await _loadCompany(),
      terms: Terms.fromJson(_map(await terms)),
    );
  }

  static String _mapAuthError(AuthException e) => switch (e.code) {
    'invalid_credentials' => 'Incorrect email or password.',
    'otp_expired' => 'This code is wrong or has expired. Ask for a new one.',
    'signup_disabled' => noGoogleLogin,
    'same_password' => 'Choose a password you have not used before.',
    'weak_password' => 'Choose a longer password, at least 8 characters.',
    'over_email_send_rate_limit' ||
    'over_request_rate_limit' => 'Too many tries. Please wait a few minutes.',
    'user_banned' => 'This login is switched off. Please contact FLEET1.',
    _ when loginEnded.contains(e.code) =>
      'Your login has expired. Please sign in again.',
    // Nothing the person can put right, so not the server's own words.
    _ => 'Signing in did not work. Please try again.',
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
