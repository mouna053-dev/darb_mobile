import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  runApp(const DarbApp());
}

class DarbApp extends StatelessWidget {
  const DarbApp({super.key});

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
          // theme: <your current light theme>,
          darkTheme: AppTheme.dark,
          builder: (BuildContext context, Widget? child) => Directionality(
            textDirection: settings.isRtl
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}
