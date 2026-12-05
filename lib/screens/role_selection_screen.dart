import 'package:flutter/material.dart';
import 'auth_screens.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  static const Color navy = Color(0xFF101D35);
  static const Color orange = Color(0xFFFF8A24);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.route, color: orange, size: 65),
              const SizedBox(height: 15),
              const Text(
                'DARB',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Welcome to DARB',
                style: TextStyle(color: Colors.white70, fontSize: 17),
              ),
              const SizedBox(height: 45),
              const Text(
                'Choose Your Identity',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 25),

              _roleCard(
                context,
                title: 'Student',
                subtitle: 'Access your student account',
                icon: Icons.school,
                role: UserRole.student,
              ),

              const SizedBox(height: 18),

              _roleCard(
                context,
                title: 'Driver',
                subtitle: 'Access your driver account',
                icon: Icons.directions_bus,
                role: UserRole.driver,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roleCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required UserRole role,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AuthScreen(role: role)),
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1C304F),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: orange.withOpacity(0.6)),
        ),
        child: Row(
          children: [
            Icon(icon, color: orange, size: 38),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: orange, size: 18),
          ],
        ),
      ),
    );
  }
}
