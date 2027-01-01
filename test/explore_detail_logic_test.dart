import 'package:flutter_test/flutter_test.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/logic/listing_share_text.dart';
import 'package:unipass/features/explore/logic/similar_listings.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

void main() {
  final now = DateTime(2026, 12, 31, 9);

  ExploreListing listing(
    String id, {
    String title = 'Giáo trình Giải tích 1',
    String categoryId = 'textbooks',
    ExplorePostType postType = ExplorePostType.sell,
    int price = 85000,
    String sellerId = 'seller',
    String? sellerSchool = 'ĐH Bách khoa',
    ExploreSaleStatus saleStatus = ExploreSaleStatus.active,
    bool isHiddenByAdmin = false,
    Duration age = Duration.zero,
  }) => ExploreListing(
    id: id,
    title: title,
    categoryId: categoryId,
    postType: postType,
    price: price,
    condition: ExploreListingCondition.likeNew,
    description: 'Mô tả',
    imageUrls: const [],
    sellerId: sellerId,
    sellerName: 'Minh Anh',
    sellerSchool: sellerSchool,
    saleStatus: saleStatus,
    isHiddenByAdmin: isHiddenByAdmin,
    createdAt: now.subtract(age),
  );

  List<String> rankedIds(
    ExploreListing current,
    List<ExploreListing> candidates,
  ) => [for (final item in rankSimilarListings(current, candidates)) item.id];

  group('rankSimilarListings', () {
    test('Dữ liệu mẫu cho đúng thứ tự, bỏ chính nó và tin đã bán', () {
      final samples = createSampleExploreListings(referenceTime: now);
      expect(rankedIds(samples[0], samples), ['listing_005', 'listing_006']);
      expect(rankedIds(samples[1], samples), isEmpty);
    });

    test(
      'Chỉ giữ tin công khai cùng danh mục, cùng loại và không trùng ID',
      () {
        final result = rankedIds(listing('current'), [
          listing('current'),
          listing('reserved', saleStatus: ExploreSaleStatus.reserved),
          listing('sold', saleStatus: ExploreSaleStatus.sold),
          listing('removed', saleStatus: ExploreSaleStatus.removed),
          listing('hidden', isHiddenByAdmin: true),
          listing('other_category', categoryId: 'electronics'),
          listing('buy', postType: ExplorePostType.buy),
          listing('free', price: 0),
          listing('free', price: 0),
        ]);
        expect(result, ['free']);
      },
    );

    test('Tin tìm mua chỉ gợi ý tin tìm mua', () {
      final result = rankedIds(listing('c', postType: ExplorePostType.buy), [
        listing('sell'),
        listing('buy', postType: ExplorePostType.buy),
      ]);
      expect(result, ['buy']);
    });

    test('Xếp hạng trước khi cắt 10 tin nên tin cũ trùng nhiều từ lên đầu', () {
      final result = rankedIds(listing('current', title: 'Casio fx 580'), [
        for (var i = 0; i < 12; i++)
          listing(
            'new_$i',
            title: 'Casio $i',
            age: Duration(minutes: i),
          ),
        listing(
          'old',
          title: 'Bán Casio FX-580',
          age: const Duration(days: 90),
        ),
      ]);
      expect(result, hasLength(10));
      expect(result.first, 'old');
      expect(result.last, 'new_8');
    });

    test('Bỏ dấu, tách dấu câu và từ lặp chỉ tính một lần', () {
      final result = rankedIds(
        listing('current', title: 'Đèn bàn, đèn học (LED)'),
        [
          listing('repeat', title: 'Đèn đèn đèn đèn'),
          listing(
            'no_accent',
            title: 'den/ban - led',
            age: const Duration(days: 1),
          ),
        ],
      );
      expect(result, ['no_accent', 'repeat']);
    });

    test('Đồng điểm thì mới hơn trước, rồi ID tăng dần, tin 0 điểm ở cuối', () {
      final result = rankedIds(listing('current', title: 'Sách Toán'), [
        listing('zero', title: 'Vở viết'),
        listing('b', title: 'Toán', age: const Duration(hours: 1)),
        listing('a', title: 'Sách', age: const Duration(hours: 1)),
        listing('newer', title: 'Toán', age: const Duration(minutes: 1)),
        listing('zero_old', title: '!!!', age: const Duration(hours: 9)),
      ]);
      expect(result, ['newer', 'a', 'b', 'zero', 'zero_old']);
    });
  });

  test('Chỉ chia sẻ đường dẫn của tin đang xem', () {
    for (final type in ExplorePostType.values) {
      expect(
        buildListingShareText(
          listing('a', postType: type, sellerSchool: 'ĐH A'),
        ),
        'https://unipass-share.pages.dev/listing/a',
      );
    }
  });
}
