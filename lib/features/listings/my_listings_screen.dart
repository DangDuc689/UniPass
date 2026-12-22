import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';
import 'data/listing_repository.dart';
import 'listing_form_screen.dart';
import 'logic/listing_form_validator.dart';
import 'models/listing_models.dart';
import 'services/listing_image_uploader.dart';
import 'widgets/listing_form_fields.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key, this.repository, this.ownerProvider});

  final ListingRepository? repository;
  final CurrentListingOwnerProvider? ownerProvider;

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  late final ListingRepository _repository;
  List<Listing> _myListings = const [];
  bool _isLoading = true;

  ListingOwner get _currentOwner =>
      widget.ownerProvider?.call() ?? ListingsServiceLocator.currentOwner;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ListingsServiceLocator.repository;
    _repository.addListener(_loadMyListings);
    _loadMyListings();
  }

  @override
  void dispose() {
    _repository.removeListener(_loadMyListings);
    super.dispose();
  }

  Future<void> _loadMyListings() async {
    final listings = await _repository.getListingsByOwner(_currentOwner.id);
    if (!mounted) return;
    setState(() {
      _myListings = listings;
      _isLoading = false;
    });
  }

  Future<void> _openCreateForm() async {
    final created = await Navigator.of(context).push<Listing>(
      MaterialPageRoute<Listing>(
        builder: (_) => ListingFormScreen(
          mode: ListingFormMode.create,
          repository: _repository,
        ),
      ),
    );

    if (created != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã đăng tin "${created.title}".')),
        );
    }
  }

  Future<void> _openEditForm(Listing listing) async {
    final updated = await Navigator.of(context).push<Listing>(
      MaterialPageRoute<Listing>(
        builder: (_) => ListingFormScreen(
          mode: ListingFormMode.edit,
          existingListing: listing,
          repository: _repository,
        ),
      ),
    );

    if (updated != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã cập nhật tin "${updated.title}".')),
        );
    }
  }

  Future<void> _confirmAndRemoveListing(Listing listing) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Gỡ bài đăng?'),
          content: Text(
            'Tin "${listing.title}" sẽ bị gỡ và không còn xuất hiện công khai.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: ListingFormColors.error,
                foregroundColor: Colors.white,
              ),
              child: const Text('Gỡ tin'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await _repository.removeListing(listing.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã gỡ tin "${listing.title}".')),
        );
    } on ListingException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_myListings.isEmpty) {
      return Column(
        children: [
          const Expanded(
            child: EmptyState(
              icon: Icons.sell_outlined,
              title: 'Bạn chưa đăng tin nào',
              description: 'Các tin bạn đăng bán và trạng thái của từng món sẽ xuất hiện ở đây.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _openCreateForm,
                  style: FilledButton.styleFrom(
                    backgroundColor: ListingFormColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Đăng tin',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tin của tôi (${_myListings.length})',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: ListingFormColors.textPrimary,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _openCreateForm,
                style: FilledButton.styleFrom(
                  backgroundColor: ListingFormColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'Đăng tin',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: _myListings.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final listing = _myListings[index];
              return _MyListingCard(
                listing: listing,
                onEdit: () => _openEditForm(listing),
                onRemove: () => _confirmAndRemoveListing(listing),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MyListingCard extends StatelessWidget {
  const _MyListingCard({
    required this.listing,
    required this.onEdit,
    required this.onRemove,
  });

  final Listing listing;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final formattedPrice =
        '${ListingFormValidator.formatPrice(listing.price)} đ';
    final categoryLabel = listingCategoryLabel(listing.categoryId);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ListingFormColors.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardThumbnail(imageUrl: listing.coverImageUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _StatusBadge(
                          label: listing.saleStatus.label,
                          backgroundColor: ListingFormColors.fieldFill,
                          textColor: ListingFormColors.primary,
                        ),
                        _StatusBadge(
                          label: listing.postType.label,
                          backgroundColor: const Color(0xFFF3F4F6),
                          textColor: ListingFormColors.textSecondary,
                        ),
                        if (listing.isHiddenByAdmin)
                          const _StatusBadge(
                            label: 'Bị ẩn do kiểm duyệt',
                            backgroundColor: Color(0xFFFEE2E2),
                            textColor: ListingFormColors.error,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: ListingFormColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formattedPrice,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ListingFormColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$categoryLabel · ${listing.condition.label} · ${listing.imageUrls.length} ảnh',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: ListingFormColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ListingFormColors.primary,
                    side: const BorderSide(color: ListingFormColors.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Sửa tin'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRemove,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ListingFormColors.error,
                    side: const BorderSide(color: ListingFormColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Gỡ tin'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardThumbnail extends StatelessWidget {
  const _CardThumbnail({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final localBytes = ListingLocalImageCache.get(imageUrl);
    final isHttpUrl =
        imageUrl != null &&
        (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'));

    Widget imageWidget;
    if (localBytes != null && localBytes.isNotEmpty) {
      imageWidget = Image.memory(
        localBytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else if (isHttpUrl) {
      imageWidget = Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else {
      imageWidget = _fallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(width: 76, height: 76, child: imageWidget),
    );
  }

  Widget _fallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9EDE6), Color(0xFF9ED4C4)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.menu_book_rounded,
        size: 28,
        color: ListingFormColors.primary,
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}
