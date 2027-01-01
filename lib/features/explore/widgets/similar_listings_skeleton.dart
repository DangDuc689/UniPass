import 'package:material_ui/material_ui.dart';

/// Khung chờ của mục Tin tương tự, cùng kích thước với `ListingCard` để nội
/// dung không nhảy khi dữ liệu về.
///
/// Hiệu ứng shimmer là một dải sáng chạy ngang, vẽ đè lên các khối màu bằng
/// [ShaderMask]. Dải sáng đứng yên khi người dùng tắt hiệu ứng động.
class SimilarListingsSkeleton extends StatefulWidget {
  const SimilarListingsSkeleton({super.key, required this.cardWidth});

  final double cardWidth;

  @override
  State<SimilarListingsSkeleton> createState() =>
      _SimilarListingsSkeletonState();
}

class _SimilarListingsSkeletonState extends State<SimilarListingsSkeleton>
    with SingleTickerProviderStateMixin {
  static const _baseColor = Color(0xFFE4EFEB);
  static const _highlightColor = Color(0xFFF6FBF9);

  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải tin tương tự',
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _shimmer,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              // Tâm dải sáng đi từ ngoài mép trái sang ngoài mép phải.
              final center = -2 + 4 * _shimmer.value;
              return LinearGradient(
                begin: Alignment(center - 1, 0),
                end: Alignment(center + 1, 0),
                colors: const [_baseColor, _highlightColor, _baseColor],
              ).createShader(bounds);
            },
            child: child,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++)
                  SizedBox(width: widget.cardWidth, child: _buildCard(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Các khoảng cách và kiểu chữ lấy theo `ListingCard`.
  Widget _buildCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(aspectRatio: 1, child: _block(radius: 14)),
          const SizedBox(height: 8),
          _line(textTheme.titleSmall, widthFactor: 1),
          _line(textTheme.titleSmall, widthFactor: 0.6),
          const SizedBox(height: 2),
          _line(textTheme.titleMedium, widthFactor: 0.5),
          const SizedBox(height: 2),
          _line(textTheme.bodySmall, widthFactor: 0.8),
        ],
      ),
    );
  }

  Widget _block({required double radius}) => DecoratedBox(
    decoration: BoxDecoration(
      color: _baseColor,
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  /// Thanh thay cho một dòng chữ. [Text] rỗng giữ đúng chiều cao của dòng thật,
  /// kể cả khi người dùng phóng to chữ.
  Widget _line(TextStyle? style, {required double widthFactor}) => Stack(
    children: [
      Text(' ', style: style),
      Positioned.fill(
        top: 3,
        bottom: 3,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: widthFactor,
          child: _block(radius: 6),
        ),
      ),
    ],
  );
}
