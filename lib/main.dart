import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/theme/ktu_theme.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/shell/app_shell.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'widgets/ktu_cards.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR', null);

  await NotificationService.instance.init();

  final initialPasswordRecovery = kIsWeb &&
      (Uri.base.fragment.contains('type=recovery') ||
          Uri.base.queryParameters['type'] == 'recovery');

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      publishableKey: SupabaseConfig.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );
  }

  runApp(
    ChangeNotifierProvider<AppState>(
      create: (_) => AppState(
        initialPasswordRecovery: initialPasswordRecovery,
      )..initialize(),
      child: const KtuAjandaApp(),
    ),
  );
}

class KtuAjandaApp extends StatelessWidget {
  const KtuAjandaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((s) => s.themeMode);

    return MaterialApp(
      title: 'Üniversite Ajandam',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: KtuTheme.light(),
      darkTheme: KtuTheme.dark(),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const <Locale>[
        Locale('tr', 'TR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.initializing) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KtuLogoMark(size: 56),
              SizedBox(height: 16),
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ],
          ),
        ),
      );
    }

    if (!state.isAuthenticated) {
      return const AuthScreen();
    }

    return const AppShell();
  }
}
