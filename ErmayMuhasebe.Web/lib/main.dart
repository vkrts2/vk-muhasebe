import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/services/supabase_service.dart';
import 'core/theme/app_theme_service.dart';
import 'features/auth/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase Connection
  try {
    await SupabaseService.initialize();
  } catch (e) {
    debugPrint('[Main] Supabase init warning: $e');
  }

  runApp(const ProviderScope(child: ErmayMuhasebeApp()));
}

class ErmayMuhasebeApp extends StatefulWidget {
  const ErmayMuhasebeApp({super.key});

  @override
  State<ErmayMuhasebeApp> createState() => _ErmayMuhasebeAppState();
}

class _ErmayMuhasebeAppState extends State<ErmayMuhasebeApp> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppThemeService().themeNotifier,
      builder: (context, themeType, _) {
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.dark,
          darkTheme: AppThemeService().toThemeData(themeType),
          home: const LoginScreen(),
        );
      },
    );
  }
}
