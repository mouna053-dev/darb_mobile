import 'dart:async';

import 'package:darb/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'role_selection_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.resolveNext});

  /// Optional: decides the first screen once the splash is over
  /// (e.g. a saved session goes straight to the home screen).
  /// When null, the role selection screen is shown.
  final Future<Widget> Function()? resolveNext;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  /// Rename the file to a single extension (e.g. assets/logo.png) and update
  /// this constant and pubspec.yaml.
  static const String _logoAsset = 'assets/logo.png.jpeg';

  static const Duration _showFor = Duration(milliseconds: 2800);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_showFor, _goNext);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<Widget> _resolveNext() async {
    final Future<Widget> Function()? resolver = widget.resolveNext;
    if (resolver == null) return const RoleSelectionScreen();

    try {
      return await resolver();
    } catch (_) {
      return const RoleSelectionScreen();
    }
  }

  Future<void> _goNext() async {
    final Widget next = await _resolveNext();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
            ) => next,
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width * 0.5;

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Center(
              child:
                  Image.asset(
                        _logoAsset,
                        width: width,
                        errorBuilder:
                            (
                              BuildContext context,
                              Object error,
                              StackTrace? stackTrace,
                            ) => _FallbackLogo(size: width * 0.6),
                      )
                      .animate()
                      .fadeIn(duration: 500.ms)
                      .scale(
                        begin: const Offset(0.92, 0.92),
                        end: const Offset(1, 1),
                        duration: 600.ms,
                        curve: Curves.easeOutBack,
                      )
                      .then(delay: 1500.ms)
                      .fadeOut(duration: 400.ms),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 40,
              child: const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.orange,
                  ),
                ),
              ).animate().fadeIn(delay: 600.ms, duration: 400.ms),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the logo asset is missing or cannot be decoded.
class _FallbackLogo extends StatelessWidget {
  const _FallbackLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.orange,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        Icons.directions_bus_rounded,
        color: AppColors.navy,
        size: size * 0.6,
      ),
    );
  }
}
