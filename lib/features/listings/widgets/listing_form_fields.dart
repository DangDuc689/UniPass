import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/listing_image_uploader.dart';

/// Bảng màu dùng riêng cho biểu mẫu đăng / sửa tin, bám sát thiết kế UniPass.
abstract final class ListingFormColors {
  static const Color primary = Color(0xFF006B58);
  static const Color background = Colors.white;
  static const Color fieldFill = Color(0xFFE3F7F2);
  static const Color fieldBorder = Color(0xFFCDE7DF);
  static const Color toggleActiveFill = Color(0xFF93EED6);
  static const Color addPhotoFill = Color(0xFFEBF9F5);
  static const Color addPhotoBorder = Color(0xFF9EC7BC);
  static const Color textPrimary = Color(0xFF0F241F);
  static const Color textSecondary = Color(0xFF4F635E);
  static const Color toggleInactiveText = Color(0xFF28463F);
  static const Color error = Color(0xFFB91C1C);
}

/// Dữ liệu hiển thị cho mỗi ô ảnh trong biểu mẫu.
class ListingPhotoPreview {
  const ListingPhotoPreview({
    required this.id,
    this.imageUrl,
    this.imageBytes,
    this.label,
    this.isUploading = false,
    this.hasError = false,
  });

  final String id;
  final String? imageUrl;
  final Uint8List? imageBytes;
  final String? label;
  final bool isUploading;
  final bool hasError;
}

/// Thanh chuyển đổi giữa "Đăng bán" và "Tìm mua" ở màn Đăng tin.
class ListingPostTypeSwitch extends StatelessWidget {
  const ListingPostTypeSwitch({
    super.key,
    required this.isSelling,
    required this.onChanged,
  });

  final bool isSelling;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ListingFormColors.fieldFill,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ListingFormColors.fieldBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ToggleSegment(
              label: 'Đăng bán',
              selected: isSelling,
              onTap: () => onChanged(true),
            ),
          ),
          Expanded(
            child: _ToggleSegment(
              label: 'Tìm mua',
              selected: !isSelling,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleSegment extends StatelessWidget {
  const _ToggleSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? ListingFormColors.toggleActiveFill
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? ListingFormColors.textPrimary
                : ListingFormColors.toggleInactiveText,
          ),
        ),
      ),
    );
  }
}

/// Công tắc bật/tắt "Cho tặng miễn phí" trong biểu mẫu đăng và sửa tin bán.
class ListingFreeGiftSwitch extends StatelessWidget {
  const ListingFreeGiftSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: value
          ? ListingFormColors.addPhotoFill
          : ListingFormColors.fieldFill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: enabled ? () => onChanged(!value) : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: value
                  ? ListingFormColors.primary
                  : ListingFormColors.fieldBorder,
              width: value ? 1.5 : 1.2,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.card_giftcard_rounded,
                size: 20,
                color: ListingFormColors.primary,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cho tặng miễn phí',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: ListingFormColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Đặt giá về 0 đ và hiển thị ở mục Miễn phí',
                      style: TextStyle(
                        fontSize: 12,
                        color: ListingFormColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                key: const Key('listing_free_gift_switch'),
                value: value,
                onChanged: enabled ? onChanged : null,
                activeThumbColor: ListingFormColors.primary,
                activeTrackColor: ListingFormColors.toggleActiveFill,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nhãn tiêu đề cho từng trường nhập liệu.
class ListingFieldLabel extends StatelessWidget {
  const ListingFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: ListingFormColors.textPrimary,
      ),
    );
  }
}

/// Dòng thông báo lỗi hiển thị bên dưới trường nhập liệu.
class ListingFieldErrorText extends StatelessWidget {
  const ListingFieldErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline,
            size: 16,
            color: ListingFormColors.error,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: ListingFormColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ô nhập liệu văn bản / số / nhiều dòng theo phong cách xanh bạc hà của UniPass.
class ListingTextField extends StatelessWidget {
  const ListingTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.suffixText,
    this.errorText,
    this.keyboardType,
    this.minLines = 1,
    this.maxLines = 1,
    this.enabled = true,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final String? suffixText;
  final String? errorText;
  final TextInputType? keyboardType;
  final int minLines;
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;
    final borderColor = hasError
        ? ListingFormColors.error
        : ListingFormColors.fieldBorder;
    final focusedBorderColor = hasError
        ? ListingFormColors.error
        : ListingFormColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListingFieldLabel(label),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          enabled: enabled,
          keyboardType: keyboardType,
          minLines: minLines,
          maxLines: maxLines,
          onChanged: onChanged,
          style: TextStyle(
            fontSize: 14.5,
            color: enabled
                ? ListingFormColors.textPrimary
                : ListingFormColors.textSecondary,
            height: 1.4,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              fontSize: 14.5,
              color: ListingFormColors.textSecondary.withValues(alpha: 0.7),
            ),
            filled: true,
            fillColor: enabled
                ? ListingFormColors.fieldFill
                : const Color(0xFFF3F6F5),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            suffixIcon: suffixText == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(right: 16, left: 8),
                    child: Text(
                      suffixText!,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ListingFormColors.textPrimary,
                      ),
                    ),
                  ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: borderColor,
                width: hasError ? 1.6 : 1.2,
              ),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor, width: 1.2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: focusedBorderColor, width: 1.6),
            ),
          ),
        ),
        if (hasError) ListingFieldErrorText(errorText!),
      ],
    );
  }
}

/// Ô chọn danh sách tổng quát (Danh mục, Tình trạng) đồng bộ kiểu dáng với [ListingTextField].
class ListingDropdownField<T> extends StatelessWidget {
  const ListingDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabelBuilder,
    required this.onChanged,
    this.hintText,
    this.errorText,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T item) itemLabelBuilder;
  final ValueChanged<T?>? onChanged;
  final String? hintText;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;
    final borderColor = hasError
        ? ListingFormColors.error
        : ListingFormColors.fieldBorder;
    final focusedBorderColor = hasError
        ? ListingFormColors.error
        : ListingFormColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListingFieldLabel(label),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 22,
            color: ListingFormColors.toggleInactiveText,
          ),
          style: const TextStyle(
            fontSize: 14.5,
            color: ListingFormColors.textPrimary,
          ),
          hint: hintText == null
              ? null
              : Text(
                  hintText!,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: ListingFormColors.textSecondary.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
          decoration: InputDecoration(
            filled: true,
            fillColor: ListingFormColors.fieldFill,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: borderColor,
                width: hasError ? 1.6 : 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: focusedBorderColor, width: 1.6),
            ),
          ),
          items: items
              .map(
                (item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(itemLabelBuilder(item)),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
        if (hasError) ListingFieldErrorText(errorText!),
      ],
    );
  }
}

/// Khu vực chọn và hiển thị ảnh sản phẩm (có nhãn "Ảnh bìa", nút xóa, trạng thái tải & thử lại).
class ListingPhotoPickerSection extends StatelessWidget {
  const ListingPhotoPickerSection({
    super.key,
    required this.photos,
    required this.addIcon,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    this.onRetryPhoto,
    this.errorText,
  });

  final List<ListingPhotoPreview> photos;
  final IconData addIcon;
  final VoidCallback onAddPhoto;
  final ValueChanged<int> onRemovePhoto;
  final ValueChanged<int>? onRetryPhoto;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ListingFieldLabel('Ảnh sản phẩm'),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < photos.length; i++) ...[
                _PhotoPreviewTile(
                  photo: photos[i],
                  isCover: i == 0,
                  onRemove: () => onRemovePhoto(i),
                  onRetry: onRetryPhoto == null ? null : () => onRetryPhoto!(i),
                ),
                const SizedBox(width: 12),
              ],
              _AddPhotoTile(
                icon: addIcon,
                hasError: hasError,
                onTap: onAddPhoto,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (hasError)
          ListingFieldErrorText(errorText!)
        else
          const Text(
            'Cần ít nhất 1 ảnh',
            style: TextStyle(
              fontSize: 12.5,
              color: ListingFormColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class _PhotoPreviewTile extends StatelessWidget {
  const _PhotoPreviewTile({
    required this.photo,
    required this.isCover,
    required this.onRemove,
    this.onRetry,
  });

  final ListingPhotoPreview photo;
  final bool isCover;
  final VoidCallback onRemove;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: photo.hasError
                ? _PhotoErrorOverlay(onRetry: onRetry)
                : _PhotoImageContent(photo: photo),
          ),
          if (photo.isUploading)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: const Color(0x88000000),
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 6,
            right: 6,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: Color(0xB3000000),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
          if (isCover && !photo.hasError && !photo.isUploading)
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xB8000000),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Ảnh bìa',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PhotoImageContent extends StatelessWidget {
  const _PhotoImageContent({required this.photo});

  final ListingPhotoPreview photo;

  @override
  Widget build(BuildContext context) {
    final bytes =
        photo.imageBytes ?? ListingLocalImageCache.get(photo.imageUrl);
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _PlaceholderThumbnail(label: photo.label),
      );
    }

    final url = photo.imageUrl;
    final isHttpUrl =
        url != null &&
        (url.startsWith('http://') || url.startsWith('https://'));
    if (isHttpUrl) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _PlaceholderThumbnail(label: photo.label),
      );
    }
    return _PlaceholderThumbnail(label: photo.label);
  }
}

class _PlaceholderThumbnail extends StatelessWidget {
  const _PlaceholderThumbnail({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9EDE6), Color(0xFF9ED4C4)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.menu_book_rounded,
              size: 28,
              color: ListingFormColors.primary,
            ),
            if (label != null && label!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                label!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: ListingFormColors.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PhotoErrorOverlay extends StatelessWidget {
  const _PhotoErrorOverlay({this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRetry,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ListingFormColors.error, width: 1.2),
        ),
        padding: const EdgeInsets.all(8),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.refresh_rounded,
              size: 22,
              color: ListingFormColors.error,
            ),
            SizedBox(height: 4),
            Text(
              'Thử lại',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ListingFormColors.error,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({
    required this.icon,
    required this.hasError,
    required this.onTap,
  });

  final IconData icon;
  final bool hasError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: CustomPaint(
          painter: _DashedRoundedRectPainter(
            color: hasError
                ? ListingFormColors.error
                : ListingFormColors.addPhotoBorder,
            radius: 16,
            strokeWidth: 1.4,
            dashWidth: 5,
            dashSpace: 4,
          ),
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: ListingFormColors.addPhotoFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 24, color: ListingFormColors.primary),
                const SizedBox(height: 6),
                const Text(
                  'Thêm ảnh',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: ListingFormColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dashWidth,
    required this.dashSpace,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(strokeWidth / 2);

    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashWidth != dashWidth ||
        oldDelegate.dashSpace != dashSpace;
  }
}
