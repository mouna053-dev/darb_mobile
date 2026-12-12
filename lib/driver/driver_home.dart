import 'package:flutter/material.dart';

import 'my_trips_screen.dart';
import 'driver_map_screen.dart';
import 'driver_profile_screen.dart';
import 'driver_notifications_screen.dart';

// ======================================================
// DARB COLORS
// ======================================================

class DarbColors {
  static const Color navy = Color(0xFF0B2545);
  static const Color orange = Color(0xFFFF7A00);
  static const Color lightBlue = Color(0xFF4FA3E0);
  static const Color white = Color(0xFFFFFFFF);
  static const Color background = Color(0xFFEAF4FC);

  static const Color textSecondary = Color(0xFF78899D);
  static const Color border = Color(0xFFDCE8F2);
}

// ======================================================
// DRIVER HOME
// ======================================================

class DriverHome extends StatefulWidget {
  final String driverName;
  final String vehicleNumber;
  final String email;
  final VoidCallback? onLogout;
  final Future<bool> Function()? onDeleteAccount;

  const DriverHome({
    super.key,
    this.driverName = 'Driver',
    this.vehicleNumber = '',
    this.email = '',
    this.onLogout,
    this.onDeleteAccount,
  });

  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  int selectedIndex = 0;

  static const List<String> titles = [
    'DARB',
    'My Trips',
    'Driver Map',
    'My Profile',
  ];

  void openTab(int index) {
    if (index < 0 || index >= titles.length) return;

    setState(() {
      selectedIndex = index;
    });
  }

  void openNotifications() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DriverNotificationsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _DriverHomeContent(
        driverName: widget.driverName,
        vehicleNumber: widget.vehicleNumber,
        onTrips: () => openTab(1),
        onMap: () => openTab(2),
      ),

      const MyTripsScreen(),

      const DriverMapScreen(),

      DriverProfileScreen(
        driverName: widget.driverName,
        email: widget.email,
        matricule: widget.vehicleNumber,
        onLogout: widget.onLogout,
        onDeleteAccount: widget.onDeleteAccount,
      ),
    ];

    return Scaffold(
      backgroundColor: DarbColors.background,

      appBar: AppBar(
        backgroundColor: DarbColors.navy,
        foregroundColor: DarbColors.white,
        elevation: 0,
        automaticallyImplyLeading: false,

        title: Row(
          children: [
            Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                color: DarbColors.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.directions_bus_rounded,
                color: DarbColors.navy,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              titles[selectedIndex],
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),

        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: openNotifications,
            icon: const Icon(Icons.notifications_none_rounded, size: 26),
          ),
          const SizedBox(width: 8),
        ],
      ),

      body: IndexedStack(index: selectedIndex, children: pages),

      bottomNavigationBar: NavigationBar(
        height: 72,
        backgroundColor: DarbColors.white,
        indicatorColor: DarbColors.background,
        elevation: 5,
        selectedIndex: selectedIndex,
        onDestinationSelected: openTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,

        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined, color: DarbColors.textSecondary),
            selectedIcon: Icon(Icons.home_rounded, color: DarbColors.navy),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.directions_bus_outlined,
              color: DarbColors.textSecondary,
            ),
            selectedIcon: Icon(
              Icons.directions_bus_rounded,
              color: DarbColors.navy,
            ),
            label: 'Trips',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined, color: DarbColors.textSecondary),
            selectedIcon: Icon(Icons.map_rounded, color: DarbColors.navy),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.person_outline_rounded,
              color: DarbColors.textSecondary,
            ),
            selectedIcon: Icon(Icons.person_rounded, color: DarbColors.navy),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// ======================================================
// DRIVER HOME CONTENT
// ======================================================

class _DriverHomeContent extends StatelessWidget {
  final String driverName;
  final String vehicleNumber;
  final VoidCallback onTrips;
  final VoidCallback onMap;

  const _DriverHomeContent({
    required this.driverName,
    required this.vehicleNumber,
    required this.onTrips,
    required this.onMap,
  });

  @override
  Widget build(BuildContext context) {
    final name = driverName.trim().isEmpty ? 'Driver' : driverName.trim();

    final vehicle = vehicleNumber.trim();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // GREETING
          Text(
            'Hello, $name!',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: DarbColors.navy,
              letterSpacing: -0.6,
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            'Your driving workspace starts here.',
            style: TextStyle(
              fontSize: 14,
              color: DarbColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),

          const SizedBox(height: 24),

          // HERO
          _buildHero(),

          const SizedBox(height: 25),

          // VEHICLE INFORMATION
          _buildVehicleCard(vehicle),

          const SizedBox(height: 28),

          // OVERVIEW
          const Text(
            'My Overview',
            style: TextStyle(
              color: DarbColors.navy,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 13),

          Row(
            children: [
              Expanded(
                child: _statCard(
                  icon: Icons.directions_bus_rounded,
                  title: 'Assigned Trips',
                  color: DarbColors.lightBlue,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: _statCard(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'Completed Trips',
                  color: DarbColors.orange,
                ),
              ),
            ],
          ),

          const SizedBox(height: 27),

          // UPCOMING TRIP
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Upcoming Trip',
                style: TextStyle(
                  color: DarbColors.navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),

              TextButton(
                onPressed: onTrips,
                child: const Text(
                  'View all →',
                  style: TextStyle(
                    color: DarbColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          _buildEmptyTrip(),

          const SizedBox(height: 27),

          // QUICK ACCESS
          const Text(
            'Quick Access',
            style: TextStyle(
              color: DarbColors.navy,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 13),

          Row(
            children: [
              Expanded(
                child: _featureCard(
                  icon: Icons.route_rounded,
                  title: 'My Trips',
                  subtitle: 'View assigned journeys',
                  color: DarbColors.lightBlue,
                  onTap: onTrips,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: _featureCard(
                  icon: Icons.map_rounded,
                  title: 'Driver Map',
                  subtitle: 'View your location',
                  color: DarbColors.orange,
                  onTap: onMap,
                ),
              ),
            ],
          ),

          const SizedBox(height: 27),

          // FOOTER
          const Center(
            child: Text(
              'DARB  •  Your way, your journey.',
              style: TextStyle(
                color: DarbColors.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 11,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // HERO CARD
  // ====================================================

  Widget _buildHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      clipBehavior: Clip.antiAlias,

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [DarbColors.navy, Color(0xFF174B87), DarbColors.lightBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: DarbColors.navy.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),

      child: Stack(
        children: [
          Positioned(
            right: -35,
            top: -35,
            child: Container(
              width: 175,
              height: 175,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: DarbColors.white.withValues(alpha: 0.07),
              ),
            ),
          ),

          Positioned(
            right: 15,
            bottom: -65,
            child: Container(
              width: 135,
              height: 135,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: DarbColors.orange.withValues(alpha: 0.13),
              ),
            ),
          ),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: DarbColors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Text(
                      'DRIVER DASHBOARD',
                      style: TextStyle(
                        color: DarbColors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ),

                  const Icon(
                    Icons.directions_bus_rounded,
                    color: DarbColors.orange,
                    size: 35,
                  ),
                ],
              ),

              const SizedBox(height: 25),

              const Text(
                'Drive with confidence.',
                style: TextStyle(
                  color: DarbColors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                ),
              ),

              const SizedBox(height: 6),

              const Text(
                'Manage your journeys with DARB.',
                style: TextStyle(color: DarbColors.white, fontSize: 13),
              ),

              const SizedBox(height: 23),

              ElevatedButton(
                onPressed: onTrips,
                style: ElevatedButton.styleFrom(
                  backgroundColor: DarbColors.orange,
                  foregroundColor: DarbColors.navy,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 19,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),

                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View my trips',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(width: 9),
                    Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ====================================================
  // VEHICLE CARD
  // ====================================================

  Widget _buildVehicleCard(String vehicle) {
    return Container(
      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(
        color: DarbColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: DarbColors.border),
        boxShadow: [
          BoxShadow(
            color: DarbColors.navy.withValues(alpha: 0.035),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),

      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: DarbColors.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.directions_bus_rounded,
              color: DarbColors.navy,
              size: 26,
            ),
          ),

          const SizedBox(width: 13),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Vehicle',
                  style: TextStyle(
                    color: DarbColors.navy,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  vehicle.isEmpty
                      ? 'Vehicle registration not provided'
                      : 'Vehicle registration: $vehicle',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DarbColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          const Icon(
            Icons.directions_bus_outlined,
            color: DarbColors.orange,
            size: 24,
          ),
        ],
      ),
    );
  }

  // ====================================================
  // STAT CARD
  // ====================================================

  Widget _statCard({
    required IconData icon,
    required String title,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(17),

      decoration: BoxDecoration(
        color: DarbColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: DarbColors.border),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 24),
          ),

          const SizedBox(height: 14),

          const Text(
            '—',
            style: TextStyle(
              color: DarbColors.navy,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            title,
            style: const TextStyle(
              color: DarbColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // EMPTY TRIP
  // ====================================================

  Widget _buildEmptyTrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),

      decoration: BoxDecoration(
        color: DarbColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: DarbColors.border),
      ),

      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              color: DarbColors.background,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.event_note_rounded,
              color: DarbColors.navy,
              size: 27,
            ),
          ),

          const SizedBox(height: 12),

          const Text(
            'No trip assigned yet',
            style: TextStyle(
              color: DarbColors.navy,
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),

          const SizedBox(height: 5),

          const Text(
            'Your assigned trips will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: DarbColors.textSecondary, fontSize: 12),
          ),

          const SizedBox(height: 12),

          TextButton(
            onPressed: onTrips,
            child: const Text(
              'Go to My Trips →',
              style: TextStyle(
                color: DarbColors.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================
  // QUICK ACCESS CARD
  // ====================================================

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: DarbColors.white,
      borderRadius: BorderRadius.circular(20),

      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),

        child: Container(
          padding: const EdgeInsets.all(16),

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: DarbColors.border),
          ),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 25),
              ),

              const SizedBox(height: 15),

              Text(
                title,
                style: const TextStyle(
                  color: DarbColors.navy,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                subtitle,
                style: const TextStyle(
                  color: DarbColors.textSecondary,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 13),

              Icon(Icons.arrow_forward_rounded, color: color, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
