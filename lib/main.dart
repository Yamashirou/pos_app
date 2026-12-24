import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/constants/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/widgets/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Wajib agar format tanggal Indonesia ('id_ID') berjalan tanpa error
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

class PosKelontongApp extends StatelessWidget {
  const PosKelontongApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS Toko Kelontong',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainShell(),
    );
  }
}
