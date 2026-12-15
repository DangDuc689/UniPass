import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.person_outline,
      title: 'Hồ sơ cá nhân',
      description: 'Tên, ảnh đại diện và trường của bạn sẽ hiển thị ở đây sau khi đăng nhập.',
    );
  }
}
