import 'package:darb/app_colors.dart';
import 'package:flutter/material.dart';

import 'trip_details_screen.dart';

class DriverTrip {
  final String id;
  final String departure;
  final String destination;
  final String date;
  final String time;
  final String status;

  const DriverTrip({
    required this.id,
    required this.departure,
    required this.destination,
    required this.date,
    required this.time,
    required this.status,
  });
}

enum TripStatus { scheduled, inProgress, completed, cancelled, unknown }

TripStatus parseTripStatus(String raw) {
  final String value = raw.trim().toLowerCase().replaceAll(
    RegExp(r'[\s_-]'),
    '',
  );
  switch (value) {
    case 'scheduled':
    case 'upcoming':
    case 'assigned':
    case 'pending':
      return TripStatus.scheduled;
    case 'inprogress':
    case 'active':
    case 'ongoing':
      return TripStatus.inProgress;
    case 'completed':
    case 'done':
    case 'finished':
      return TripStatus.completed;
    case 'cancelled':
    case 'canceled':
      return TripStatus.cancelled;
    default:
      return TripStatus.unknown;
  }
}

class MyTripsScreen extends StatelessWidget {
  const MyTripsScreen({
    super.key,
    this.trips = const <DriverTrip>[],
    this.isLoading = false,
    this.errorMessage,
    this.onRefresh,
  });

  final List<DriverTrip> trips;

  /// True while the first load is running.
  final bool isLoading;

  /// Message shown when loading failed. Tap Retry calls [onRefresh].
  final String? errorMessage;

  /// Pull-to-refresh and Retry. Provided by the backend layer.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final Widget content;

    if (isLoading && trips.isEmpty) {
      content = const Center(
        child: CircularProgressIndicator(color: AppColors.orange),
      );
    } else if (errorMessage != null && trips.isEmpty) {
      content = _StateView(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load trips',
        message: errorMessage!,
        actionLabel: onRefresh == null ? null : 'Retry',
        onAction: onRefresh,
      );
    } else if (trips.isEmpty) {
      content = const _StateView(
        icon: Icons.route_rounded,
        title: 'No Trips Assigned',
        message:
            'Your assigned trips will appear here once they are available.',
      );
    } else {
      content = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        itemCount: trips.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(height: 14),
        itemBuilder: (BuildContext context, int index) =>
            _TripCard(trip: trips[index]),
      );
    }

    final Future<void> Function()? refresh = onRefresh;

    return Container(
      color: AppColors.background,
      child: refresh == null
          ? content
          : RefreshIndicator(
              color: AppColors.orange,
              onRefresh: refresh,
              child: trips.isEmpty
                  ? LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints box) =>
                          SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: box.maxHeight,
                              child: content,
                            ),
                          ),
                    )
                  : content,
            ),
    );
  }
}

class _StateView extends StatelessWidget {
  const _StateView({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: AppColors.lightBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(25),
              ),
              child: Icon(icon, size: 40, color: AppColors.lightBlue),
            ),
            const SizedBox(height: 22),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                height: 1.5,
                fontSize: 14,
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => onAction!(),
                style: TextButton.styleFrom(foregroundColor: AppColors.orange),
                child: Text(
                  actionLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});

  final DriverTrip trip;

  void _open(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TripDetailsScreen(
          tripId: trip.id,
          departure: trip.departure,
          destination: trip.destination,
          date: trip.date,
          time: trip.time,
          status: trip.status,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(context),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.directions_bus_rounded,
                    color: AppColors.lightBlue,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Trip #${trip.id}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(status: trip.status),
                ],
              ),
              const SizedBox(height: 18),
              _LocationRow(
                icon: Icons.trip_origin_rounded,
                value: trip.departure,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 7),
                child: Container(
                  height: 22,
                  width: 2,
                  color: const Color(0xFFDCE5F2),
                ),
              ),
              _LocationRow(
                icon: Icons.location_on_rounded,
                value: trip.destination,
              ),
              const Divider(height: 26),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: Colors.blueGrey,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      trip.date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.access_time_rounded,
                    size: 16,
                    color: Colors.blueGrey,
                  ),
                  const SizedBox(width: 7),
                  Text(trip.time),
                ],
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'View Details  →',
                  style: TextStyle(
                    color: AppColors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 17, color: AppColors.lightBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  Color get _color {
    switch (parseTripStatus(status)) {
      case TripStatus.inProgress:
        return AppColors.orange;
      case TripStatus.completed:
        return AppColors.lightBlue;
      case TripStatus.cancelled:
        return AppColors.navy;
      case TripStatus.scheduled:
      case TripStatus.unknown:
        return AppColors.lightBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color color = _color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color == AppColors.lightBlue ? AppColors.navyMid : color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
