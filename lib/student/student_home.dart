import 'package:darb/app_colors.dart';
import 'package:darb/bus_core.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'student_map_screen.dart';
import 'student_notifications.dart';
import 'student_profile.dart';
import 'student_search.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({
    super.key,
    this.studentName,
    this.contact,
    this.stops = const <BusStop>[],
    this.route,
    this.returnRoute,
    this.busPosition,
    this.busReturning = false,
    this.lines = const <LineOption>[],
    this.selectedLineKey,
    this.onSelectLine,
    this.notifications = const <StudentNotification>[],
    this.onNotificationTap,
    this.onLogout,
    this.onDeleteAccount,
  });

  final String? studentName;
  final String? contact;

  /// Stops of the line in OUTBOUND order (from the backend).
  final List<BusStop> stops;

  /// Outbound route (from the backend).
  final BackendRoute? route;

  /// Return route (from the backend). When null, [route] is used reversed.
  final BackendRoute? returnRoute;

  /// Live bus position (from the backend). Null when no bus is on a trip.
  final LatLng? busPosition;

  /// True when the bus is currently on its return trip.
  final bool busReturning;

  /// Bus lines the student can choose from (from the backend).
  final List<LineOption> lines;
  final String? selectedLineKey;
  final ValueChanged<String>? onSelectLine;

  final List<StudentNotification> notifications;
  final ValueChanged<StudentNotification>? onNotificationTap;
  final VoidCallback? onLogout;

  /// Asks the backend to delete the account. Return true on success.
  final Future<bool> Function()? onDeleteAccount;

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  static const int _mapTab = 1;
  static const int _searchTab = 2;
  static const int _alertsTab = 3;

  static const List<String> _titles = <String>[
    'DARB',
    'Live Map',
    'Find a Trip',
    'Notifications',
    'My Profile',
  ];

  int _selectedIndex = 0;
  String? _focusStopId;

  void _openTab(int index) => setState(() => _selectedIndex = index);

  void _showOnMap(BusStop from, BusStop to) {
    setState(() {
      _focusStopId = from.id;
      _selectedIndex = _mapTab;
    });
  }

  String get _firstName {
    final String name = (widget.studentName ?? '').trim();
    if (name.isEmpty) return 'Student';
    return name.split(' ').first;
  }

  Future<void> _pickLine() async {
    final ValueChanged<String>? onSelect = widget.onSelectLine;
    if (onSelect == null || widget.lines.isEmpty) return;

    final String? key = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text(
                  'Choose a bus line',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final LineOption line in widget.lines)
                      ListTile(
                        leading: const Icon(
                          Icons.alt_route_rounded,
                          color: AppColors.lightBlue,
                        ),
                        title: Text(
                          line.label,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: line.subtitle == null
                            ? null
                            : Text(line.subtitle!),
                        trailing: line.key == widget.selectedLineKey
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.orange,
                              )
                            : null,
                        onTap: () => Navigator.pop(sheetContext, line.key),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );

    if (key != null && key != widget.selectedLineKey) onSelect(key);
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      _HomeContent(
        firstName: _firstName,
        busLive: widget.busPosition != null,
        onMap: () => _openTab(_mapTab),
        onSearch: () => _openTab(_searchTab),
        onAlerts: () => _openTab(_alertsTab),
      ),
      StudentMapScreen(
        stops: widget.stops,
        route: widget.route,
        returnRoute: widget.returnRoute,
        busPosition: widget.busPosition,
        returning: widget.busReturning,
        selectedStopId: _focusStopId,
        isActive: _selectedIndex == _mapTab,
        onStopSelected: (BusStop stop) =>
            setState(() => _focusStopId = stop.id),
      ),
      StudentSearchScreen(stops: widget.stops, onShowOnMap: _showOnMap),
      StudentNotificationsScreen(
        notifications: widget.notifications,
        onTap: widget.onNotificationTap,
      ),
      StudentProfileScreen(
        fullName: widget.studentName,
        contact: widget.contact,
        onLogout: widget.onLogout,
        onDeleteAccount: widget.onDeleteAccount,
      ),
    ];

    final int unread = widget.notifications
        .where((StudentNotification n) => !n.isRead)
        .length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 18,
        title: Row(
          children: <Widget>[
            Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                color: AppColors.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.directions_bus_rounded,
                color: AppColors.navy,
                size: 24,
              ),
            ),
            const SizedBox(width: 11),
            Text(
              _titles[_selectedIndex],
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 20,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (widget.lines.length > 1)
            IconButton(
              tooltip: 'Bus lines',
              onPressed: _pickLine,
              icon: const Icon(Icons.alt_route_rounded, size: 25),
            ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => _openTab(_alertsTab),
            icon: Badge(
              isLabelVisible: unread > 0,
              backgroundColor: AppColors.orange,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none_rounded, size: 25),
            ),
          ),
          const SizedBox(width: 7),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        height: 72,
        backgroundColor: AppColors.white,
        indicatorColor: AppColors.surfaceTint,
        elevation: 8,
        selectedIndex: _selectedIndex,
        onDestinationSelected: _openTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: AppColors.navy),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded, color: AppColors.navy),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(
              Icons.manage_search_rounded,
              color: AppColors.navy,
            ),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded),
            selectedIcon: Icon(
              Icons.notifications_active_rounded,
              color: AppColors.navy,
            ),
            label: 'Alerts',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded, color: AppColors.navy),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// ======================================================
// HOME TAB
// ======================================================

class _HomeContent extends StatelessWidget {
  const _HomeContent({
    required this.firstName,
    required this.busLive,
    required this.onMap,
    required this.onSearch,
    required this.onAlerts,
  });

  final String firstName;
  final bool busLive;
  final VoidCallback onMap;
  final VoidCallback onSearch;
  final VoidCallback onAlerts;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 23, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Hello, $firstName!',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w900,
              color: AppColors.navy,
              letterSpacing: -0.7,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your next journey is just a tap away.',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 22),
          _buildLiveCard(),
          const SizedBox(height: 22),
          _buildHero(),
          const SizedBox(height: 22),
          _buildSearch(),
          const SizedBox(height: 26),
          Row(
            children: <Widget>[
              Expanded(
                child: _featureCard(
                  icon: Icons.map_rounded,
                  title: 'Live Map',
                  subtitle: 'Follow your bus',
                  color: AppColors.lightBlue,
                  background: AppColors.surfaceTint,
                  onTap: onMap,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: _featureCard(
                  icon: Icons.notifications_active_rounded,
                  title: 'Alerts',
                  subtitle: 'Stay informed',
                  color: AppColors.orange,
                  background: const Color(0xFFFFF0E3),
                  onTap: onAlerts,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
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

  Widget _buildLiveCard() {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onMap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: busLive
                  ? AppColors.orange.withValues(alpha: 0.5)
                  : AppColors.border,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: busLive
                      ? AppColors.orange.withValues(alpha: 0.14)
                      : AppColors.surfaceTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.directions_bus_rounded,
                  color: busLive ? AppColors.orange : AppColors.lightBlue,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      busLive ? 'A bus is on the road' : 'No bus on a trip',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      busLive
                          ? 'Tap to follow it live on the map.'
                          : 'Live tracking starts when a driver begins a trip.',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.lightBlue,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[
            AppColors.navy,
            AppColors.navyMid,
            AppColors.lightBlue,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.lightBlue.withValues(alpha: 0.22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            right: -35,
            top: -35,
            child: Container(
              width: 175,
              height: 175,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.white.withValues(alpha: 0.07),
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
                color: AppColors.orange.withValues(alpha: 0.13),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.12),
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
                    color: AppColors.orange,
                    size: 37,
                  ),
                ],
              ),
              const SizedBox(height: 25),
              const Text(
                'Move smarter.',
                style: TextStyle(
                  color: AppColors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                ),
              ),
              const Text(
                'Explore more.',
                style: TextStyle(
                  color: AppColors.orange,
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
                  backgroundColor: AppColors.orange,
                  foregroundColor: AppColors.white,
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
                  children: <Widget>[
                    Text(
                      'Open the live map',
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

  Widget _buildSearch() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.045),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Where to next?',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pick your stops in just a few taps.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Material(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(13),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Row(
                  children: <Widget>[
                    Icon(
                      Icons.search_rounded,
                      color: AppColors.lightBlue,
                      size: 23,
                    ),
                    SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'Search your destination...',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: AppColors.lightBlue,
                      size: 15,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 13),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onSearch,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: AppColors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: const Icon(Icons.travel_explore_rounded, size: 19),
              label: const Text(
                'Find a trip',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required Color background,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 25),
              ),
              const SizedBox(height: 17),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.textSecondary,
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
