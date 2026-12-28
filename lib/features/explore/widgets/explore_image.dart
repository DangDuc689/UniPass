import 'package:material_ui/material_ui.dart';

/// Hiển thị ảnh sản phẩm an toàn cho cả ảnh local (`assets/`), ảnh mạng (`http(s)`)
/// và fallback khi ảnh lỗi hoặc đường dẫn mock chưa tải được.
class ExploreImage extends StatelessWidget {
  const ExploreImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
  });

  final String? imageUrl;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    if (url == null || url.isEmpty) {
      return const _ExploreImageFallback();
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const _ExploreImageFallback(isLoading: true);
        },
      );
    }

    if (url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
      );
    }

    return const _ExploreImageFallback();
  }
}

class _ExploreImageFallback extends StatelessWidget {
  const _ExploreImageFallback({this.isLoading = false});

  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: const Color(0xFFEBF5F2),
      child: Center(
        child: isLoading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: colors.primary,
                ),
              )
            : Icon(
                Icons.image_outlined,
                size: 32,
                color: colors.primary.withValues(alpha: 0.45),
              ),
      ),
    );
  }
}
