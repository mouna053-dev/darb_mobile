import 'package:flutter/material.dart';
import 'package:darb/app_colors.dart';

enum StudentNotificationType { approaching, delay, cancellation, info }

/// A notification coming from the backend.
class StudentNotification {
  const StudentNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.time,
    this.type = StudentNotificationType.info,
    this.isRead = false,
  });

  final String id;
  final String title;
  final String message;
  final DateTime time;
  final StudentNotificationType type;
  final bool isRead;
}

class StudentNotificationsScreen extends StatelessWidget {
  const StudentNotificationsScreen({
    super.key,
    this.notifications = const <StudentNotification>[],
    this.onTap,
  });

  final List<StudentNotification> notifications;
  final ValueChanged<StudentNotification>? onTap;

  @override
  Widget build(BuildContext context) {
    final int unread = notifications
        .where((StudentNotification n) => !n.isRead)
        .length;

    return Container(
      color: AppColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Stay updated with your transport',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: unread > 0
                        ? AppColors.orange.withValues(alpha: 0.14)
                        : AppColors.lightBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    unread > 0 ? '$unread new' : 'All read',
                    style: TextStyle(
                      color: unread > 0
                          ? AppColors.orange
                          : AppColors.lightBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: notifications.isEmpty
                ? const _EmptyNotificationsState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: notifications.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int i) {
                      final StudentNotification item = notifications[i];
                      return _NotificationTile(
                        item: item,
                        onTap: onTap == null ? null : () => onTap!(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, this.onTap});

  final StudentNotification item;
  final VoidCallback? onTap;

  IconData get _icon {
    switch (item.type) {
      case StudentNotificationType.approaching:
        return Icons.directions_bus_rounded;
      case StudentNotificationType.delay:
        return Icons.schedule_rounded;
      case StudentNotificationType.cancellation:
        return Icons.cancel_outlined;
      case StudentNotificationType.info:
        return Icons.info_outline_rounded;
    }
  }

  Color get _color {
    switch (item.type) {
      case StudentNotificationType.approaching:
        return AppColors.lightBlue;
      case StudentNotificationType.delay:
        return AppColors.orange;
      case StudentNotificationType.cancellation:
        return AppColors.navy;
      case StudentNotificationType.info:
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

class _EmptyNotificationsState extends StatelessWidget {
  const _EmptyNotificationsState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 35),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 140,
              height: 140,
              decoration: const BoxDecoration(
                color: AppColors.surfaceTint,
                shape: BoxShape.circle,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Container(
                    width: 100,
                    height: 100,
                    decoration: const BoxDecoration(
                      color: AppColors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const Icon(
                    Icons.notifications_none_rounded,
                    size: 56,
                    color: AppColors.lightBlue,
                  ),
                  Positioned(
                    top: 36,
                    right: 34,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: const BoxDecoration(
                        color: AppColors.orange,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'You’re all caught up!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'No notifications right now.\n'
              'We’ll let you know when there are updates about your transport.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.7,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
