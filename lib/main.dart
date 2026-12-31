import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/config/secure_login.dart';
import 'core/config/supabase_config.dart';
import 'core/errors/reports.dart';
import 'core/errors/start_safely.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  listenForErrors();
  startReports();
  await startSafely(_open);
}

Future<Widget> _open() async {
  // Lock to portrait mode
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Ensure status bar and system overlays match the app's brand (dark icons on light backgrounds,
  // light icons on dark app bars). Transparent background so app bars control color.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );

  // The sample version never touches the network.
  if (!AppConfig.useSampleData) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureLogin(SupabaseConfig.url),
      ),
    );
  }

  return const Fleet1App();
}

class Fleet1App extends StatelessWidget {
  const Fleet1App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Fleet1 Logistics',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: appRouter,
    );
  }
}
