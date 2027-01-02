import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/constants/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/widgets/main_shell.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/auth/presentation/auth_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);

  final database = AppDatabase();
  await database.seedInitialWarungDataIfEmpty();

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: const PosKelontongApp(),
    ),
  );
}

class PosKelontongApp extends ConsumerWidget {
  const PosKelontongApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    return MaterialApp(
      title: 'POS Toko Kelontong',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: switch (authState.status) {
        AuthStatus.loading => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        AuthStatus.authenticated => const MainShell(),
        AuthStatus.unauthenticated => const AuthScreen(),
      },
    );
  }
}
