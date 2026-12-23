import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/repositories/industry_repository.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/session_service.dart';
import '../auth/widgets/boot_view.dart';

/// Shown while the app finds out whether someone is signed in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    // Long enough to be seen, not a flash.
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;

    try {
      final valid = await SessionService.isSessionValid();
      if (valid) {
        final profile = await AuthService.getCurrentProfile();
        if (profile != null && mounted) {
          context.go('/m/home');
          return;
        }
      }
    } catch (e) {
      debugPrint('Splash navigation error: $e');
      // Signed in but offline: open the home page, which offers a retry.
      if (e is! RepositoryException &&
          await SessionService.getSavedRole() == 'manufacturer') {
        if (mounted) context.go('/m/home');
        return;
      }
    }

    if (mounted) context.go('/intro');
  }

  @override
  Widget build(BuildContext context) => const BootView('Starting Fleet1…');
}
