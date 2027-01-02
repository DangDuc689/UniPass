import 'package:material_ui/material_ui.dart';

import 'saved_controller.dart';

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.controller,
    required this.listingId,
    this.ownerId,
  });
  final SavedController controller;
  final String listingId;
  final String? ownerId;

  @override
  Widget build(BuildContext context) {
    if (controller.service.userId == ownerId) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final saved = controller.contains(listingId);
        final disabled = controller.loading || controller.busy(listingId);
        return Material(
          color: Colors.white.withValues(alpha: 0.92),
          shape: const CircleBorder(),
          elevation: 2,
          child: IconButton(
            tooltip: controller.failed
                ? 'Tải lại tin đã lưu'
                : saved
                ? 'Bỏ lưu'
                : 'Lưu tin',
            icon: Icon(
              controller.failed
                  ? Icons.refresh
                  : saved
                  ? Icons.favorite
                  : Icons.favorite_border,
            ),
            color: saved ? const Color(0xffba1a1a) : const Color(0xff005142),
            onPressed: () async {
              // Vẫn nhận lần chạm thứ hai để thẻ bên dưới không mở Chi tiết.
              if (disabled) return;
              try {
                if (controller.failed) {
                  await controller.refresh();
                  if (!controller.failed) return;
                } else {
                  await controller.toggle(listingId);
                  return;
                }
              } catch (_) {
                // Giữ nguyên trạng thái nếu máy chủ từ chối thao tác.
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Không thể cập nhật tin đã lưu. Vui lòng thử lại.',
                    ),
                  ),
                );
              }
            },
          ),
        );
      },
    );
  }
}
