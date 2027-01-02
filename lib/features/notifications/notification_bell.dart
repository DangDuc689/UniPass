import 'package:material_ui/material_ui.dart';

import 'notification_controller.dart';

class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.controller,
    required this.onPressed,
  });

  final NotificationController controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (_, _) => IconButton(
      tooltip: 'Thông báo',
      onPressed: onPressed,
      icon: Badge.count(
        count: controller.unreadCount,
        maxCount: 99,
        isLabelVisible: controller.unreadCount > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    ),
  );
}
