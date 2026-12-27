import 'package:flutter_test/flutter_test.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/logic/explore_formatters.dart';
import 'package:unipass/features/explore/logic/explore_query_engine.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 23, 12, 0);

  group('Chuẩn hóa tìm kiếm và kiểm tra khoảng giá', () {
    test('Chuẩn hóa tiếng Việt bỏ dấu, hoa thường, chữ đ và dấu tổ hợp', () {
      expect(normalizeExploreSearchKey('  GIẢI   Tích 1 '), 'giai tich 1');
      expect(normalizeExploreSearchKey('ĐÈN bàn'), 'den ban');
      expect(normalizeExploreSearchKey('Đe\u0300n ba\u0300n'), 'den ban');
    });

    test('Kiểm tra chuỗi giá hợp lệ và không hợp lệ', () {
      expect(parseExplorePriceInput('').value, isNull);
      expect(parseExplorePriceInput('').error, isNull);
      expect(parseExplorePriceInput('150.000').value, 150000);
      expect(parseExplorePriceInput('85,000').value, 85000);
      expect(parseExplorePriceInput('0').value, 0);

      expect(parseExplorePriceInput('-10000').error, 'Giá không được âm.');
      expect(
        parseExplorePriceInput('abc').error,
        'Vui lòng chỉ nhập số hợp lệ.',
      );
    });

    test('Kiểm tra giá tối thiểu lớn hơn giá tối đa', () {
      final invalid = validateExplorePriceRange(
        minText: '200.000',
        maxText: '100.000',
      );
      expect(invalid.isValid, isFalse);
      expect(
        invalid.rangeError,
        'Giá tối thiểu không được lớn hơn giá tối đa.',
      );

      final valid = validateExplorePriceRange(
        minText: '85.000',
        maxText: '150.000',
      );
      expect(valid.isValid, isTrue);
      expect(valid.minPrice, 85000);
      expect(valid.maxPrice, 150000);
    });
  });

  group('Lọc kết hợp AND, sắp xếp và trạng thái tin công khai', () {
    test('Tiêu chí nghiệm thu: kết hợp từ khóa, danh mục và khoảng giá theo điều kiện AND', () {
      final listings = [
        ExploreListing(
          id: 'book_cheap',
          title: 'Giáo trình Giải tích 1',
          categoryId: 'textbooks',
          price: 85000,
          condition: ExploreListingCondition.likeNew,
          description: 'Sách sạch đẹp.',
          imageUrls: const ['assets/explore/calculus.jpg'],
          sellerId: 's1',
          sellerName: 'Minh Anh',
          createdAt: fixedNow.subtract(const Duration(minutes: 10)),
        ),
        ExploreListing(
          id: 'book_expensive',
          title: 'Giáo trình Giải tích 2',
          categoryId: 'textbooks',
          price: 220000,
          condition: ExploreListingCondition.brandNew,
          description: 'Bản mới.',
          imageUrls: const ['assets/explore/calculus.jpg'],
          sellerId: 's2',
          sellerName: 'Minh Khôi',
          createdAt: fixedNow.subtract(const Duration(minutes: 5)),
        ),
        ExploreListing(
          id: 'other_category_same_keyword_and_price',
          title: 'Bút ghi chú Giải tích',
          categoryId: 'study_supplies',
          price: 90000,
          condition: ExploreListingCondition.good,
          description: 'Thuộc danh mục khác.',
          imageUrls: const ['assets/explore/backpack.jpg'],
          sellerId: 's3',
          sellerName: 'Hoàng Nam',
          createdAt: fixedNow.subtract(const Duration(minutes: 1)),
        ),
      ];

      final result = filterAndSortListings(
        listings,
        const ExploreFilter(
          query: 'giai tich',
          categoryId: 'textbooks',
          minPrice: 50000,
          maxPrice: 150000,
        ),
      );

      expect(result.map((e) => e.id).toList(), ['book_cheap']);
    });

    test('Sắp xếp đúng theo thời gian đăng (createdAt) và giá thấp/cao khi đang lọc', () {
      final listings = [
        ExploreListing(
          id: 'a',
          title: 'Giáo trình A',
          categoryId: 'textbooks',
          price: 120000,
          condition: ExploreListingCondition.good,
          description: 'A',
          imageUrls: const ['assets/explore/calculus.jpg'],
          sellerId: 's1',
          sellerName: 'A',
          createdAt: DateTime(2026, 12, 20, 8, 0),
        ),
        ExploreListing(
          id: 'b',
          title: 'Giáo trình B',
          categoryId: 'textbooks',
          price: 60000,
          condition: ExploreListingCondition.good,
          description: 'B',
          imageUrls: const ['assets/explore/calculus.jpg'],
          sellerId: 's2',
          sellerName: 'B',
          createdAt: DateTime(2026, 12, 22, 9, 0),
        ),
        ExploreListing(
          id: 'c',
          title: 'Giáo trình C',
          categoryId: 'textbooks',
          price: 180000,
          condition: ExploreListingCondition.good,
          description: 'C',
          imageUrls: const ['assets/explore/calculus.jpg'],
          sellerId: 's3',
          sellerName: 'C',
          createdAt: DateTime(2026, 12, 21, 15, 0),
        ),
      ];

      final newest = filterAndSortListings(
        listings,
        const ExploreFilter(
          query: 'giao trinh',
          categoryId: 'textbooks',
          sortOrder: ExploreSortOrder.newest,
        ),
      );
      expect(newest.map((e) => e.id).toList(), ['b', 'c', 'a']);

      final priceAsc = filterAndSortListings(
        listings,
        const ExploreFilter(
          query: 'giao trinh',
          categoryId: 'textbooks',
          sortOrder: ExploreSortOrder.priceAsc,
        ),
      );
      expect(priceAsc.map((e) => e.id).toList(), ['b', 'a', 'c']);

      final priceDesc = filterAndSortListings(
        listings,
        const ExploreFilter(
          query: 'giao trinh',
          categoryId: 'textbooks',
          sortOrder: ExploreSortOrder.priceDesc,
        ),
      );
      expect(priceDesc.map((e) => e.id).toList(), ['c', 'a', 'b']);
    });

    test('Tin đã bán, đã giữ chỗ, đã gỡ hoặc bị admin ẩn không xuất hiện trong danh sách đang bán', () async {
      final repo = InMemoryExploreRepository(referenceTime: fixedNow);
      final initial = await repo.getPublicListings();
      expect(initial.map((e) => e.id), isNot(contains('listing_007'))); // sold
      expect(
        initial.map((e) => e.id),
        isNot(contains('listing_008')),
      ); // hidden
      expect(
        initial.map((e) => e.id),
        isNot(contains('listing_009')),
      ); // removed
      expect(initial.length, 6);

      // Chuyển một tin đang bán sang đã bán và ẩn một tin khác.
      repo.updateSaleStatus('listing_001', ExploreSaleStatus.sold);
      repo.setAdminHidden('listing_002', true);

      final afterReload = await repo.getPublicListings();
      expect(afterReload.map((e) => e.id), isNot(contains('listing_001')));
      expect(afterReload.map((e) => e.id), isNot(contains('listing_002')));

      // Đổi trạng thái bán của tin bị ẩn về active vẫn không làm tin hiện công khai.
      repo.updateSaleStatus('listing_002', ExploreSaleStatus.active);
      final stillHidden = await repo.getListingById('listing_002');
      expect(stillHidden?.saleStatus, ExploreSaleStatus.active);
      expect(stillHidden?.isHiddenByAdmin, isTrue);
      expect(stillHidden?.isPubliclyActive, isFalse);

      final afterResetStatus = await repo.getPublicListings();
      expect(afterResetStatus.map((e) => e.id), isNot(contains('listing_002')));
    });

    test('Danh mục bị ẩn không xuất hiện trong getActiveCategories', () async {
      final repo = InMemoryExploreRepository(referenceTime: fixedNow);
      final categories = await repo.getActiveCategories();
      expect(categories.any((c) => c.id == 'fashion'), isFalse);
      expect(categories.any((c) => c.id == 'textbooks'), isTrue);
    });
  });

  group('Định dạng hiển thị tiền, thời gian và nhãn khoảng giá', () {
    test('formatVnd và formatPriceRangeChipLabel hoạt động chính xác', () {
      expect(formatVnd(85000), '85.000 đ');
      expect(formatPriceRangeChipLabel(), isNull);
      expect(formatPriceRangeChipLabel(maxPrice: 150000), 'Dưới 150.000 đ');
      expect(formatPriceRangeChipLabel(minPrice: 50000), 'Từ 50.000 đ');
      expect(
        formatPriceRangeChipLabel(minPrice: 50000, maxPrice: 150000),
        '50.000 – 150.000 đ',
      );
    });

    test(
      'formatRelativeTime và subtitle hiển thị đúng trường và thời gian',
      () {
        final listing = createSampleExploreListings(referenceTime: fixedNow)
            .first;
        expect(formatRelativeTime(listing.createdAt, now: fixedNow), '5 phút');
        expect(
          formatRelativeTime(
            listing.createdAt,
            now: fixedNow,
            withSuffix: true,
          ),
          '5 phút trước',
        );
        expect(
          formatListingCardSubtitle(listing, now: fixedNow),
          'ĐH Bách khoa · 5 phút',
        );
      },
    );
  });
}
