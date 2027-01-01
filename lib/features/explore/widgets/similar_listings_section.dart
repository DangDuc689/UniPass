import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../listing_card.dart';
import '../models/explore_models.dart';
import 'similar_listings_skeleton.dart';

/// Mục Tin tương tự cuộn ngang ở cuối màn Chi tiết tin (Issue #19).
///
/// Hiện skeleton khi [listings] là `null`, hoặc dòng báo lỗi khi [hasError].
/// Màn cha không dựng mục này khi danh sách rỗng.
class SimilarListingsSection extends StatelessWidget {
  const SimilarListingsSection({
    super.key,
    required this.listings,
    required this.onSelected,
    required this.onRetry,
    this.hasError = false,
    this.now,
  });

  final List<ExploreListing>? listings;
  final bool hasError;
  final ValueChanged<ExploreListing> onSelected;
  final VoidCallback onRetry;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(
          height: 1,
          indent: 16,
          endIndent: 16,
          color: Color(0xFFE7EEEC),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Text(
            'Tin tương tự',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        _buildContent(context),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (hasError) return _SimilarListingsError(onRetry: onRetry);

    // Thẻ rộng theo cỡ chữ nhưng vẫn để lộ mép thẻ kế tiếp trên màn hẹp. Lấy tỷ
    // lệ từ cỡ 14 vì Android phóng chữ phi tuyến, số lớn gần như giữ nguyên.
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardWidth = math.min(
      156 * textScale,
      MediaQuery.sizeOf(context).width - 56,
    );

    final listings = this.listings;
    if (listings == null) return SimilarListingsSkeleton(cardWidth: cardWidth);

    // Row tự cao theo thẻ dài nhất nên chữ lớn không bị cắt.
    return SingleChildScrollView(
      key: const Key('detail_similar_scroll'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final listing in listings)
            SizedBox(
              key: ValueKey('similar_listing_${listing.id}'),
              width: cardWidth,
              child: ListingCard(
                listing: listing,
                now: now,
                onTap: () => onSelected(listing),
              ),
            ),
        ],
      ),
    );
  }
}

class _SimilarListingsError extends StatelessWidget {
  const _SimilarListingsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Không thể tải tin tương tự',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          TextButton(
            key: const Key('detail_similar_retry'),
            onPressed: onRetry,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
