import 'package:darb/api/auth_service.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/app_settings.dart';
import 'package:darb/screens/role_selection_screen.dart';
import 'package:darb/screens/splash_screen.dart';
import 'package:darb/student/student_root.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  runApp(const DarbApp());
}

/// A saved student session opens the student app directly.
Future<Widget> _resolveStart() async {
  final AuthUser? user = await AuthService.instance.restoreSession();
  if (user == null) return const RoleSelectionScreen();
  return StudentRoot(user: user);
}

class DarbApp extends StatelessWidget {
  const DarbApp({super.key});

  static final ThemeData _light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.light(
      primary: AppColors.navy,
      secondary: AppColors.orange,
      surface: AppColors.white,
      onSurface: AppColors.navy,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.navy,
      foregroundColor: AppColors.white,
      elevation: 0,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (BuildContext context, Widget? child) {
        final AppSettings settings = AppSettings.instance;
        return MaterialApp(
          title: 'DARB',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: _light,
          darkTheme: AppTheme.dark,
          builder: (BuildContext context, Widget? child) => Directionality(
            textDirection: settings.isRtl
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
          home: SplashScreen(resolveNext: _resolveStart),
        );
      },
    );
  }
}
