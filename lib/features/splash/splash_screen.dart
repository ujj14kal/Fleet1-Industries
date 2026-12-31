import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/repositories/industry_repository.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/session_service.dart';
import '../auth/opening/opening.dart';
import '../../core/errors/error_report.dart';

/// Shown while the app finds out whether someone is signed in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.welcome = false, this.login});
  final bool welcome;
  final Widget? login;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    if (_checking) _navigate();
  }

  bool get _checking => !widget.welcome && widget.login == null;

  @override
  void didUpdateWidget(SplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_checking && (oldWidget.welcome || oldWidget.login != null)) {
      _navigate();
    }
  }

  Future<void> _navigate() async {
    // Long enough to be seen, not a flash.
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted || !_checking) return;

    try {
      final valid = await SessionService.isSessionValid();
      if (valid) {
        final profile = await AuthService.getCurrentProfile();
        if (profile != null && mounted && _checking) {
          context.go('/m/home');
          return;
        }
      }
    } catch (e, s) {
      noteError(e, stack: s, what: 'start');
      // Signed in but offline: open the home page, which offers a retry.
      if (e is! RepositoryException &&
          await SessionService.getSavedRole() == 'manufacturer') {
        if (mounted && _checking) context.go('/m/home');
        return;
      }
    }

    if (mounted && _checking) context.go('/intro');
  }

  @override
  Widget build(BuildContext context) =>
      Opening('Starting Fleet1…', welcome: widget.welcome, login: widget.login);
}
