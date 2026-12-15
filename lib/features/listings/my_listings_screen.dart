import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';

class MyListingsScreen extends StatelessWidget {
  const MyListingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.sell_outlined,
      title: 'Bạn chưa đăng tin nào',
      description:
          'Các tin bạn đăng bán và trạng thái của từng món sẽ xuất hiện ở đây.',
    );
  }
}
