import 'package:material_ui/material_ui.dart';

/// Hàng nút trên ảnh của màn Chi tiết tin: Quay lại bên trái, bên phải lần lượt
/// Chia sẻ, Tim, Báo cáo. Hàng nút cuộn theo ảnh.
///
/// Điểm gắn cho nhóm: truyền [favoriteAction] (Issue #23) và [reportAction]
/// (Issue #22), dùng [ListingDetailCircleButton] để đồng bộ kiểu nút. Cả hai tự
/// ẩn với chủ tin và không chiếm chỗ khi chưa được truyền.
class ListingDetailTopBar extends StatelessWidget {
  const ListingDetailTopBar({
    super.key,
    required this.isOwnListing,
    required this.onBack,
    this.onShare,
    this.favoriteAction,
    this.reportAction,
  });

  final bool isOwnListing;
  final VoidCallback onBack;

  /// Nhận vùng của nút Chia sẻ để iPad đặt bảng chia sẻ cạnh nút.
  /// Nút bị ẩn khi giá trị này là `null`.
  final ValueChanged<Rect?>? onShare;
  final Widget? favoriteAction;
  final Widget? reportAction;

  @override
  Widget build(BuildContext context) {
    final onShare = this.onShare;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          spacing: 8,
          children: [
            ListingDetailCircleButton(
              tooltip: 'Quay lại',
              icon: Icons.arrow_back,
              onPressed: onBack,
            ),
            const Spacer(),
            if (onShare != null)
              Builder(
                builder: (buttonContext) => ListingDetailCircleButton(
                  key: const Key('detail_share_button'),
                  tooltip: 'Chia sẻ',
                  icon: Icons.share_outlined,
                  onPressed: () => onShare(_globalRectOf(buttonContext)),
                ),
              ),
            if (!isOwnListing) ...[?favoriteAction, ?reportAction],
          ],
        ),
      ),
    );
  }

  static Rect? _globalRectOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

/// Nút tròn nền sáng đặt trên ảnh ở màn Chi tiết tin.
class ListingDetailCircleButton extends StatelessWidget {
  const ListingDetailCircleButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 2,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: onPressed,
      ),
    );
  }
}
