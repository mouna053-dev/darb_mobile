import 'package:flutter/material.dart';
import 'package:darb/app_colors.dart';
import 'auth_screens.dart';

/// Clears the navigation stack and shows the role selection screen.
void goToRoleSelection(BuildContext context) {
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const RoleSelectionScreen()),
    (Route<dynamic> route) => false,
  );
}

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key, this.onSubmit});

  /// Backend sign-in, forwarded to the sign-in screens. See [AuthSubmit].
  final AuthSubmit? onSubmit;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.directions_bus_rounded,
                    color: AppColors.navy,
                    size: 44,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'DARB',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your journey, made easier.',
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                ),
                const SizedBox(height: 42),
                const Text(
                  'Choose Your Identity',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                _RoleCard(
                  title: 'Student',
                  subtitle: 'Access your student account',
                  icon: Icons.school_rounded,
                  onTap: () => _open(context, UserRole.student),
                ),
                const SizedBox(height: 16),
                _RoleCard(
                  title: 'Driver',
                  subtitle: 'Access your driver account',
                  icon: Icons.directions_bus_rounded,
                  onTap: () => _open(context, UserRole.driver),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, UserRole role) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AuthScreen(role: role, onSubmit: onSubmit),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.navyMid,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.orange.withValues(alpha: 0.6)),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: AppColors.orange, size: 38),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: AppColors.orange,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
