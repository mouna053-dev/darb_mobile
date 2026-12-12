import 'package:darb/app_colors.dart';
import 'package:flutter/material.dart';

enum DriverNotificationType { assignment, routeChange, cancellation, info }

/// A notification coming from the backend.
class DriverNotification {
  const DriverNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.time,
    this.type = DriverNotificationType.info,
    this.isRead = false,
  });

  final String id;
  final String title;
  final String message;
  final DateTime time;
  final DriverNotificationType type;
  final bool isRead;
}

class DriverNotificationsScreen extends StatelessWidget {
  const DriverNotificationsScreen({
    super.key,
    this.notifications = const <DriverNotification>[],
    this.onTap,
    this.onRefresh,
  });

  final List<DriverNotification> notifications;
  final ValueChanged<DriverNotification>? onTap;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final Widget body = notifications.isEmpty
        ? const _EmptyState()
        : ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            itemCount: notifications.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(height: 10),
            itemBuilder: (BuildContext context, int i) {
              final DriverNotification item = notifications[i];
              return _NotificationTile(
                item: item,
                onTap: onTap == null ? null : () => onTap!(item),
              );
            },
          );

    final Future<void> Function()? refresh = onRefresh;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        elevation: 0,
        title: const Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: refresh == null || notifications.isEmpty
          ? body
          : RefreshIndicator(
              color: AppColors.orange,
              onRefresh: refresh,
              child: body,
            ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, this.onTap});

  final DriverNotification item;
  final VoidCallback? onTap;

  IconData get _icon {
    switch (item.type) {
      case DriverNotificationType.assignment:
        return Icons.assignment_turned_in_outlined;
      case DriverNotificationType.routeChange:
        return Icons.alt_route_rounded;
      case DriverNotificationType.cancellation:
        return Icons.cancel_outlined;
      case DriverNotificationType.info:
        return Icons.info_outline_rounded;
    }
  }

  Color get _color {
    switch (item.type) {
      case DriverNotificationType.assignment:
        return AppColors.lightBlue;
      case DriverNotificationType.routeChange:
        return AppColors.orange;
      case DriverNotificationType.cancellation:
        return AppColors.navy;
      case DriverNotificationType.info:
        return AppColors.lightBlue;
    }
  }

  String get _timeText {
    final Duration diff = DateTime.now().difference(item.time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    return '${diff.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: item.isRead
                  ? AppColors.border
                  : AppColors.orange.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_icon, color: _color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!item.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.orange,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.message,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _timeText,
                      style: TextStyle(
                        color: AppColors.navy.withValues(alpha: 0.45),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              height: 84,
              width: 84,
              decoration: BoxDecoration(
                color: AppColors.lightBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.lightBlue,
                size: 42,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'No Notifications Yet',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 9),
            const Text(
              'Important updates about your trips and route changes will '
              'appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.5,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
