import 'package:flutter/material.dart';

import 'student_map_screen.dart';
import 'student_search.dart';
import 'student_notifications.dart';
import 'student_profile.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  int selectedIndex = 0;

  static const navy = Color(0xFF101D36);
  static const blue = Color(0xFF2878E8);
  static const orange = Color(0xFFFF9638);
  static const background = Color(0xFFF1F5FC);

  void openTab(int index) {
    setState(() => selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeContent(
        onMap: () => openTab(1),
        onSearch: () => openTab(2),
        onAlerts: () => openTab(3),
      ),
      const StudentMapScreen(),
      const StudentSearchScreen(),
      const StudentNotificationsScreen(),
      const StudentProfileScreen(),
    ];

    const titles = [
      'DARB',
      'Explore Map',
      'Find a Trip',
      'Alerts',
      'My Profile',
    ];

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Container(
              width: 37,
              height: 37,
              decoration: BoxDecoration(
                color: orange,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.directions_bus_rounded,
                color: navy,
                size: 23,
              ),
            ),
            const SizedBox(width: 11),
            Text(
              titles[selectedIndex],
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 21,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => openTab(3),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),

      body: IndexedStack(index: selectedIndex, children: pages),

      bottomNavigationBar: NavigationBar(
        height: 70,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE6F0FF),
        elevation: 8,
        selectedIndex: selectedIndex,
        onDestinationSelected: openTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: blue),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded, color: blue),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.search_rounded, color: blue),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded),
            selectedIcon: Icon(Icons.notifications_active_rounded, color: blue),
            label: 'Alerts',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded, color: blue),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// =====================================================
// HOME CONTENT
// =====================================================

class _HomeContent extends StatelessWidget {
  final VoidCallback onMap;
  final VoidCallback onSearch;
  final VoidCallback onAlerts;

  const _HomeContent({
    required this.onMap,
    required this.onSearch,
    required this.onAlerts,
  });

  static const navy = Color(0xFF101D36);
  static const blue = Color(0xFF2878E8);
  static const orange = Color(0xFFFF9638);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 23, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // GREETING
          const Text(
            'Hello, Student!',
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w900,
              color: navy,
              letterSpacing: -0.7,
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            'Your next journey is just a tap away.',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF78869B),
              fontWeight: FontWeight.w500,
            ),
          ),

          const SizedBox(height: 24),

          // HERO SECTION
          _buildHero(context),

          const SizedBox(height: 23),

          // SEARCH SECTION
          _buildSearch(),

          const SizedBox(height: 29),

          // QUICK ACCESS
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Explore DARB',
                style: TextStyle(
                  color: navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),

              TextButton(
                onPressed: onMap,
                child: const Text(
                  'View map →',
                  style: TextStyle(color: blue, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: _featureCard(
                  icon: Icons.map_rounded,
                  title: 'Explore Map',
                  subtitle: 'Discover routes',
                  color: blue,
                  onTap: onMap,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: _featureCard(
                  icon: Icons.notifications_active_rounded,
                  title: 'Alerts',
                  subtitle: 'Stay informed',
                  color: orange,
                  onTap: onAlerts,
                ),
              ),
            ],
          ),

          const SizedBox(height: 23),

          // BOTTOM BANNER
          Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(19),
            ),
            child: Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.route_rounded, color: blue, size: 25),
                ),

                const SizedBox(width: 13),

                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Plan your next trip',
                        style: TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Find the route that suits you.',
                        style: TextStyle(
                          color: Color(0xFF667994),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                IconButton(
                  onPressed: onSearch,
                  icon: const Icon(Icons.arrow_forward_rounded, color: blue),
                ),
              ],
            ),
          ),

          const SizedBox(height: 27),

          Center(
            child: Text(
              'DARB  •  Your way, your journey.',
              style: TextStyle(
                color: Colors.blueGrey.shade400,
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

  // ===================================================
  // HERO CARD
  // ===================================================

  Widget _buildHero(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF101D36), Color(0xFF174B87), Color(0xFF2878E8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.23),
            blurRadius: 22,
            offset: const Offset(0, 10),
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
                color: Colors.white.withOpacity(0.07),
              ),
            ),
          ),

          Positioned(
            right: 20,
            bottom: -65,
            child: Container(
              width: 135,
              height: 135,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: orange.withOpacity(0.13),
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
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Text(
                      'YOUR JOURNEY STARTS HERE',
                      style: TextStyle(
                        color: Color(0xFFDCEBFF),
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ),

                  const Icon(
                    Icons.directions_bus_rounded,
                    color: orange,
                    size: 35,
                  ),
                ],
              ),

              const SizedBox(height: 25),

              const Text(
                'Move smarter.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                ),
              ),

              const Text(
                'Explore more.',
                style: TextStyle(
                  color: Color(0xFFFFA34D),
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                ),
              ),

              const SizedBox(height: 10),

              const Text(
                'Discover your way around Béchar.',
                style: TextStyle(color: Color(0xFFD7E7FC), fontSize: 13),
              ),

              const SizedBox(height: 24),

              ElevatedButton(
                onPressed: onMap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: orange,
                  foregroundColor: navy,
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
                      'Explore the map',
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

  // ===================================================
  // SEARCH CARD
  // ===================================================

  Widget _buildSearch() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EEF7)),
        boxShadow: [
          BoxShadow(
            color: navy.withOpacity(0.035),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Where to next?',
            style: TextStyle(
              color: navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            'Find your destination in just a few steps.',
            style: TextStyle(color: Color(0xFF8995A7), fontSize: 12),
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5FC),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFE5ECF6)),
            ),
            child: const Row(
              children: [
                Icon(Icons.search_rounded, color: blue, size: 23),
                SizedBox(width: 11),
                Expanded(
                  child: Text(
                    'Search your destination...',
                    style: TextStyle(color: Color(0xFF8592A5), fontSize: 13),
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded, color: blue, size: 15),
              ],
            ),
          ),

          const SizedBox(height: 13),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: onSearch,
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.travel_explore_rounded, size: 19),
                  SizedBox(width: 9),
                  Text(
                    'Find a trip',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===================================================
  // FEATURE CARD
  // ===================================================

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE8EEF6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 25),
              ),

              const SizedBox(height: 17),

              Text(
                title,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF8995A7),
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
