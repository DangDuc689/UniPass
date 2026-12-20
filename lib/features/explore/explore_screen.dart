import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';
import 'listing_card.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.listings = _sampleListings});

  final List<ListingCard> listings;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _updateSearch(String text) {
    setState(() => _query = _searchKey(text));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.listings.isEmpty) {
      return const EmptyState(
        icon: Icons.storefront_outlined,
        title: 'Chưa có tin bán',
        description: 'Giáo trình, đồ dùng và các món đồ sinh viên đăng bán sẽ xuất hiện ở đây.',
      );
    }

    final results = _query.isEmpty
        ? widget.listings
        : widget.listings
              .where((listing) => _searchKey(listing.title).contains(_query))
              .toList();
    final theme = Theme.of(context);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _buildSearchField(),
        const SizedBox(height: 16),
        if (results.isEmpty)
          const EmptyState(
            icon: Icons.search_off,
            title: 'Không tìm thấy tin',
            description: 'Hãy thử từ khóa khác.',
          )
        else ...[
          Text(
            _query.isEmpty ? 'Đang bán' : '${results.length} kết quả',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              final width = constraints.maxWidth;
              final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
              final cardWidth = width < 280 || largeText
                  ? width
                  : (width - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: 16,
                children: [
                  for (final listing in results)
                    SizedBox(width: cardWidth, child: listing),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: _updateSearch,
      onTapOutside: (_) => FocusScope.of(context).unfocus(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Tìm đồ bạn cần',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Xóa từ khóa',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () {
                  _searchController.clear();
                  _updateSearch('');
                },
              ),
        filled: true,
        fillColor: const Color(0xFFDCF9F1),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

// Hỗ trợ cả chữ có dấu sẵn và dấu kết hợp do bàn phím nhập riêng.
final _searchReplacements = {
  RegExp('[àáảãạăằắẳẵặâầấẩẫậ]'): 'a',
  RegExp('[èéẻẽẹêềếểễệ]'): 'e',
  RegExp('[ìíỉĩị]'): 'i',
  RegExp('[òóỏõọôồốổỗộơờớởỡợ]'): 'o',
  RegExp('[ùúủũụưừứửữự]'): 'u',
  RegExp('[ỳýỷỹỵ]'): 'y',
  RegExp('đ'): 'd',
  RegExp(r'[\u0300\u0301\u0302\u0303\u0306\u0309\u031B\u0323]'): '',
  RegExp(r'\s+'): ' ',
};

String _searchKey(String text) {
  var key = text.toLowerCase();
  for (final entry in _searchReplacements.entries) {
    key = key.replaceAll(entry.key, entry.value);
  }
  return key.trim();
}

// Mẫu theo màn 01, dùng đến khi ghép dữ liệu tin công khai từ issue #3.
const _sampleListings = [
  ListingCard(
    image: AssetImage('assets/explore/calculus.jpg'),
    title: 'Giáo trình Giải tích 1',
    price: 85000,
    subtitle: 'ĐH Bách khoa · 5 phút',
  ),
  ListingCard(
    image: AssetImage('assets/explore/headphones.jpg'),
    title: 'Tai nghe Sony',
    price: 450000,
    subtitle: 'ĐH Kinh tế · 12 phút',
  ),
  ListingCard(
    image: AssetImage('assets/explore/desk_lamp.jpg'),
    title: 'Đèn bàn học',
    price: 120000,
    subtitle: 'ĐH KHTN · 28 phút',
  ),
  ListingCard(
    image: AssetImage('assets/explore/backpack.jpg'),
    title: 'Balo vải canvas',
    price: 160000,
    subtitle: 'ĐH Sư phạm · 1 giờ',
  ),
];
