import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';
import 'listing_card.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, this.listings = _sampleListings});

  final List<ListingCard> listings;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) {
      return const EmptyState(
        icon: Icons.storefront_outlined,
        title: 'Chưa có tin bán',
        description: 'Giáo trình, đồ dùng và các món đồ sinh viên đăng bán sẽ xuất hiện ở đây.',
      );
    }

    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          'Đang bán',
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
                for (final listing in listings)
                  SizedBox(width: cardWidth, child: listing),
              ],
            );
          },
        ),
      ],
    );
  }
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
