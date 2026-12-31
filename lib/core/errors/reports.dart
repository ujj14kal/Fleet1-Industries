import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../design/design.dart' show showF1Toast;
import '../auth/number_proof.dart' show LoginProblem;
import '../config/app_config.dart';
import '../config/supabase_config.dart';
import '../repositories/industry_repository.dart' show RepositoryException;
import '../router/app_router.dart';
import 'error_report.dart';

/// The version in pubspec.yaml; a test compares them.
const kAppVersion = '1.0.0+1';

/// A "no" with a reason: the person was told and can act on it.
String? refusalOf(Object error) => switch (error) {
  RepositoryException() => error.code,
  LoginProblem(cause: null) => 'LOGIN',
  _ => null,
};

/// From here on FLEET1 hears what goes wrong. The sample version sends nothing.
void startReports() {
  if (AppConfig.useSampleData || errorReporter != null) return;
  final reporter = errorReporter = ErrorReporter(
    app: 'logistics',
    url: SupabaseConfig.url,
    key: SupabaseConfig.anonKey,
    version: kAppVersion,
    refusal: refusalOf,
    user: () => Supabase.instance.client.auth.currentUser?.id,
    token: () => Supabase.instance.client.auth.currentSession?.accessToken,
    place: openPage,
    show: (words) {
      final context = rootKey.currentContext;
      if (context != null) showF1Toast(context, words);
    },
  );
  unawaited(reporter.start());
  AppLifecycleListener(onShow: reporter.resumed);
}
