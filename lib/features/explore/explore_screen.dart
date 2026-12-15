import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.storefront_outlined,
      title: 'Chưa có tin bán',
      description: 'Giáo trình, đồ dùng và các món đồ sinh viên đăng bán sẽ xuất hiện ở đây.',
    );
  }
}
