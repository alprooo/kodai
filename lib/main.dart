import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'config/routes/app_routes.dart';
import 'core/config/supabase_config.dart';
import 'core/data/hive_database.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/repositories/supabase_auth_repository.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/pages/auth_gate.dart';
import 'features/core/presentation/pages/config_required_page.dart';
import 'features/store/data/store_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  Intl.defaultLocale = 'id_ID';
  tz.initializeTimeZones();
  await HiveDatabase.init();
  final configError = SupabaseConfig.validationError;
  if (configError != null) {
    runApp(ConfigRequiredPage(message: configError));
    return;
  }

  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.anonKey,
  );
  runApp(MyApp(client: Supabase.instance.client));
}

class MyApp extends StatelessWidget {
  final SupabaseClient client;

  const MyApp({super.key, required this.client});

  @override
  Widget build(BuildContext context) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: client),
          RepositoryProvider(create: (_) => StoreRepository(client)),
        ],
        child: BlocProvider(
          create: (_) => AuthBloc(SupabaseAuthRepository(client))
            ..add(const AuthStarted()),
          child: MaterialApp.router(
            title: 'Kodai',
            theme: AppTheme.lightTheme,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
            builder: (context, child) => AuthGate(
              resetNavigation: () => router.go('/'),
              child: child!,
            ),
            debugShowCheckedModeBanner: false,
          ),
        ),
      );
}
