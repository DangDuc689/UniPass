import '../models/explore_models.dart';
import 'explore_query_engine.dart';

/// Số tin tối đa trong mục Tin tương tự.
const kMaxSimilarListings = 10;

final _titleSeparators = RegExp(r'[\s\p{P}\p{S}]+', unicode: true);

/// Tách tiêu đề thành tập từ không dấu, viết thường. Từ lặp chỉ giữ một lần.
Set<String> _titleWords(String title) => {
  for (final word in normalizeExploreSearchKey(title).split(_titleSeparators))
    if (word.isNotEmpty) word,
};

/// Chọn và xếp hạng tin tương tự với [current] (Issue #19).
///
/// Chỉ giữ tin khác đang công khai, cùng danh mục và cùng loại tin. Thứ tự: số
/// từ chung trong tiêu đề giảm dần, tin mới hơn trước, rồi ID tăng dần. Tin
/// không có từ chung vẫn được giữ ở cuối. Giới hạn [limit] áp dụng sau khi xếp.
List<ExploreListing> rankSimilarListings(
  ExploreListing current,
  Iterable<ExploreListing> candidates, {
  int limit = kMaxSimilarListings,
}) {
  final currentWords = _titleWords(current.title);
  final seenIds = {current.id};
  final ranked = [
    for (final item in candidates)
      if (item.isPubliclyActive &&
          item.categoryId == current.categoryId &&
          item.postType == current.postType &&
          seenIds.add(item.id))
        (
          listing: item,
          score: _titleWords(item.title).intersection(currentWords).length,
        ),
  ];

  ranked.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byTime = b.listing.createdAt.compareTo(a.listing.createdAt);
    if (byTime != 0) return byTime;
    return a.listing.id.compareTo(b.listing.id);
  });

  return List.unmodifiable(ranked.take(limit).map((entry) => entry.listing));
}
