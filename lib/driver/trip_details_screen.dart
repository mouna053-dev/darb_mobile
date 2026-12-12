import 'package:darb/app_colors.dart';
import 'package:flutter/material.dart';

import 'active_trip_screen.dart';
import 'my_trips_screen.dart';

class TripDetailsScreen extends StatelessWidget {
  const TripDetailsScreen({
    super.key,
    required this.tripId,
    required this.departure,
    required this.destination,
    required this.date,
    required this.time,
    required this.status,
  });

  final String tripId;
  final String departure;
  final String destination;
  final String date;
  final String time;
  final String status;

  /// A finished or cancelled trip cannot be started again.
  bool get _canOpen {
    final TripStatus parsed = parseTripStatus(status);
    return parsed != TripStatus.completed && parsed != TripStatus.cancelled;
  }

  String get _blockedReason {
    return parseTripStatus(status) == TripStatus.cancelled
        ? 'This trip was cancelled.'
        : 'This trip is already completed.';
  }

  void _openActiveTrip(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ActiveTripScreen(
          tripId: tripId,
          departure: departure,
          destination: destination,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool canOpen = _canOpen;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        elevation: 0,
        title: const Text(
          'Trip Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[
                  AppColors.navy,
                  AppColors.navyMid,
                  AppColors.lightBlue,
                ],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'TRIP REFERENCE',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  '#$tripId',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                _StatusChip(value: status),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Route Information'),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              children: <Widget>[
                _RoutePoint(
                  icon: Icons.trip_origin_rounded,
                  label: 'Departure',
                  value: departure,
                  color: AppColors.lightBlue,
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      height: 35,
                      width: 2,
                      color: const Color(0xFFDCE5F2),
                    ),
                  ),
                ),
                _RoutePoint(
                  icon: Icons.location_on_rounded,
                  label: 'Destination',
                  value: destination,
                  color: AppColors.orange,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Schedule'),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              children: <Widget>[
                _InfoRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Date',
                  value: date,
                ),
                const Divider(height: 25),
                _InfoRow(
                  icon: Icons.access_time_rounded,
                  label: 'Departure Time',
                  value: time,
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: canOpen ? () => _openActiveTrip(context) : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text(
                'Open Active Trip',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: AppColors.white,
                disabledBackgroundColor: AppColors.navy.withValues(alpha: 0.12),
                disabledForegroundColor: AppColors.navy.withValues(alpha: 0.4),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          if (!canOpen) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _blockedReason,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: AppColors.navy,
        fontSize: 17,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _RoutePoint extends StatelessWidget {
  const _RoutePoint({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, color: color, size: 21),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, color: AppColors.lightBlue, size: 20),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: Colors.blueGrey)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        value,
        style: const TextStyle(
          color: AppColors.white,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
