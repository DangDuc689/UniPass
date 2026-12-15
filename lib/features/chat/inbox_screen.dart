import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.chat_bubble_outline,
      title: 'Chưa có cuộc trò chuyện',
      description: 'Khi bạn nhắn tin hỏi mua hoặc có người hỏi về món đồ của bạn, cuộc trò chuyện sẽ hiện ở đây.',
    );
  }
}
