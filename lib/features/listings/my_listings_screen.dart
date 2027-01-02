import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/auth_gate.dart';
import '../../shared/widgets/empty_state.dart';
import 'data/listing_repository.dart';
import 'data/supabase_listing_repository.dart';
import 'listing_form_screen.dart';
import 'logic/listing_form_validator.dart';
import 'models/listing_models.dart';
import 'services/listing_image_uploader.dart';
import 'widgets/listing_form_fields.dart';

/// Ba trạng thái bán mà chủ tin được phép chuyển đổi qua lại.
const List<ListingSaleStatus> kSelectableSaleStatuses = [
  ListingSaleStatus.active,
  ListingSaleStatus.reserved,
  ListingSaleStatus.sold,
];

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({
    super.key,
    this.repository,
    this.ownerProvider,
    this.galleryPicker,
    this.imageUploader,
    this.refreshTrigger = 0,
  });

  final ListingRepository? repository;
  final CurrentListingOwnerProvider? ownerProvider;
  final ListingGalleryPicker? galleryPicker;
  final ListingImageUploader? imageUploader;

  /// Tăng giá trị này mỗi khi người dùng mở/chuyển lại tab Tin của tôi để tự làm mới ngầm.
  final int refreshTrigger;

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  ListingRepository? _repository;
  String? _activeOwnerId;

  List<Listing> _myListings = const [];
  List<ListingCategoryOption> _categories = kDefaultListingCategories;
  ListingSaleStatus? _selectedFilter;

  bool _isLoading = true;
  String? _loadError;
  int _loadSequence = 0;

  final Set<String> _updatingStatusIds = <String>{};
  final Set<String> _removingIds = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRepositoryAndOwner();
  }

  @override
  void didUpdateWidget(covariant MyListingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.ownerProvider != widget.ownerProvider) {
      _syncRepositoryAndOwner(forceReload: true);
    } else if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _loadMyListings(showLoader: false);
    }
  }

  @override
  void dispose() {
    _detachRepository();
    super.dispose();
  }

  SupabaseClient? _tryGetSupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void _detachRepository() {
    final repo = _repository;
    if (repo != null) {
      repo.removeListener(_onRepositoryChanged);
    }
    _repository = null;
  }

  void _syncRepositoryAndOwner({bool forceReload = false}) {
    final inheritedUserId = CurrentUser.idOf(context);
    final resolvedOwnerId =
        widget.ownerProvider?.call().id ??
        inheritedUserId ??
        ListingsServiceLocator.currentOwner.id;

    final ListingRepository nextRepo;

    if (widget.repository != null) {
      nextRepo = widget.repository!;
    } else if (inheritedUserId != null) {
      final client = _tryGetSupabaseClient();
      if (client != null) {
        // Dùng instance chia sẻ theo (client, ownerId) để không bị dispose khi
        // ProfileGate tạm gỡ cây widget lúc ứng dụng mở thư viện ảnh.
        nextRepo = SupabaseListingRepository.forClient(
          client,
          ownerId: inheritedUserId,
        );
      } else {
        nextRepo = ListingsServiceLocator.repository;
      }
    } else {
      nextRepo = ListingsServiceLocator.repository;
    }

    final repoChanged = !identical(nextRepo, _repository);
    final ownerChanged = resolvedOwnerId != _activeOwnerId;

    if (!repoChanged && !ownerChanged && !forceReload) {
      return;
    }

    if (repoChanged) {
      _detachRepository();
      _repository = nextRepo;
      _repository!.addListener(_onRepositoryChanged);
    }

    _activeOwnerId = resolvedOwnerId;
    if (ownerChanged) {
      _selectedFilter = null;
      _myListings = const [];
      _updatingStatusIds.clear();
      _removingIds.clear();
    }

    final showLoader = _myListings.isEmpty;
    if (showLoader) {
      _isLoading = true;
      _loadError = null;
    }
    _loadMyListings(showLoader: false);
  }

  void _onRepositoryChanged() {
    if (!mounted) return;
    _loadMyListings(showLoader: false);
  }

  Future<void> _loadMyListings({bool showLoader = true}) async {
    final repo = _repository;
    final ownerId = _activeOwnerId;
    if (repo == null || ownerId == null) return;

    final requestId = ++_loadSequence;
    if (showLoader && mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final results = await Future.wait<Object>([
        repo.getListingsByOwner(ownerId),
        repo.getActiveCategories(),
      ]);
      if (!mounted || requestId != _loadSequence) return;

      final listings = results[0] as List<Listing>;
      final categories = results[1] as List<ListingCategoryOption>;
      setState(() {
        _myListings = listings;
        _categories = categories;
        _isLoading = false;
        _loadError = null;
      });
    } on ListingException catch (error) {
      if (!mounted || requestId != _loadSequence) return;
      if (_myListings.isEmpty) {
        setState(() {
          _isLoading = false;
          _loadError = error.message;
        });
      } else {
        setState(() => _isLoading = false);
        _showSnackBar(error.message);
      }
    } catch (_) {
      if (!mounted || requestId != _loadSequence) return;
      const message = 'Không thể tải danh sách tin của bạn. Vui lòng thử lại.';
      if (_myListings.isEmpty) {
        setState(() {
          _isLoading = false;
          _loadError = message;
        });
      } else {
        setState(() => _isLoading = false);
        _showSnackBar(message);
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? ListingFormColors.error : null,
        ),
      );
  }

  Future<void> _openCreateForm() async {
    final repo = _repository;
    if (repo == null) return;

    final categories = await repo.getActiveCategories();
    if (!mounted) return;

    await Navigator.of(context).push<Listing>(
      MaterialPageRoute<Listing>(
        builder: (_) => ListingFormScreen(
          mode: ListingFormMode.create,
          repository: repo,
          categories: categories,
          galleryPicker: widget.galleryPicker,
          imageUploader: widget.imageUploader,
        ),
      ),
    );
  }

  Future<void> _openEditForm(Listing listing) async {
    final repo = _repository;
    if (repo == null) return;

    final categories = await repo.getActiveCategories();
    if (!mounted) return;

    await Navigator.of(context).push<Listing>(
      MaterialPageRoute<Listing>(
        builder: (_) => ListingFormScreen(
          mode: ListingFormMode.edit,
          existingListing: listing,
          repository: repo,
          categories: categories,
          galleryPicker: widget.galleryPicker,
          imageUploader: widget.imageUploader,
        ),
      ),
    );
  }

  Future<void> _changeSaleStatus(
    Listing listing,
    ListingSaleStatus nextStatus,
  ) async {
    final repo = _repository;
    if (repo == null) return;
    if (listing.saleStatus == nextStatus) return;
    if (_updatingStatusIds.contains(listing.id) ||
        _removingIds.contains(listing.id)) {
      return;
    }

    setState(() => _updatingStatusIds.add(listing.id));

    try {
      final updated = await repo.updateSaleStatus(
        listingId: listing.id,
        saleStatus: nextStatus,
      );
      if (!mounted) return;

      setState(() {
        _myListings = [
          for (final item in _myListings)
            if (item.id == updated.id)
              updated.copyWith(
                viewCount: updated.viewCount > 0
                    ? updated.viewCount
                    : item.viewCount,
              )
            else
              item,
        ];
      });
      _showSnackBar(
        'Đã chuyển "${updated.title}" sang ${updated.saleStatus.label}.',
      );
    } on ListingException catch (error) {
      if (!mounted) return;
      _showSnackBar(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showSnackBar(
        'Không thể cập nhật trạng thái bán. Vui lòng thử lại.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _updatingStatusIds.remove(listing.id));
      }
    }
  }

  Future<void> _confirmAndRemoveListing(Listing listing) async {
    final repo = _repository;
    if (repo == null) return;
    if (_updatingStatusIds.contains(listing.id) ||
        _removingIds.contains(listing.id)) {
      return;
    }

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

    setState(() => _removingIds.add(listing.id));
    try {
      await repo.removeListing(listing.id);
      if (!mounted) return;
      setState(() {
        _myListings = _myListings
            .where((item) => item.id != listing.id)
            .toList();
      });
      _showSnackBar('Đã gỡ tin "${listing.title}".');
    } on ListingException catch (error) {
      if (!mounted) return;
      _showSnackBar(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showSnackBar('Không thể gỡ bài đăng. Vui lòng thử lại.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _removingIds.remove(listing.id));
      }
    }
  }

  List<Listing> get _filteredListings {
    final filter = _selectedFilter;
    if (filter == null) return _myListings;
    return _myListings.where((item) => item.saleStatus == filter).toList();
  }

  int _countByStatus(ListingSaleStatus status) {
    return _myListings.where((item) => item.saleStatus == status).length;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _myListings.isEmpty) {
      return _MyListingsErrorState(
        message: _loadError!,
        onRetry: () => _loadMyListings(showLoader: true),
      );
    }

    if (_myListings.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadMyListings(showLoader: false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 32),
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
                ),
              ),
            );
          },
        ),
      );
    }

    final visibleListings = _filteredListings;
    final repo = _repository!;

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
        _StatusFilterBar(
          totalCount: _myListings.length,
          selectedFilter: _selectedFilter,
          countForStatus: _countByStatus,
          onSelected: (status) => setState(() => _selectedFilter = status),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _loadMyListings(showLoader: false),
            child: visibleListings.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 48,
                    ),
                    children: [
                      const Icon(
                        Icons.inventory_2_outlined,
                        size: 40,
                        color: ListingFormColors.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Chưa có tin ở trạng thái "${_selectedFilter?.label ?? ''}".',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ListingFormColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _selectedFilter = null),
                          child: const Text('Xem tất cả tin'),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: visibleListings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final listing = visibleListings[index];
                      return _MyListingCard(
                        key: ValueKey('listing_card_${listing.id}'),
                        listing: listing,
                        repository: repo,
                        categories: _categories,
                        isUpdatingStatus: _updatingStatusIds.contains(
                          listing.id,
                        ),
                        isRemoving: _removingIds.contains(listing.id),
                        onChangeStatus: (status) =>
                            _changeSaleStatus(listing, status),
                        onEdit: () => _openEditForm(listing),
                        onRemove: () => _confirmAndRemoveListing(listing),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _StatusFilterBar extends StatelessWidget {
  const _StatusFilterBar({
    required this.totalCount,
    required this.selectedFilter,
    required this.countForStatus,
    required this.onSelected,
  });

  final int totalCount;
  final ListingSaleStatus? selectedFilter;
  final int Function(ListingSaleStatus status) countForStatus;
  final ValueChanged<ListingSaleStatus?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Row(
        children: [
          _FilterPill(
            key: const Key('my_listings_filter_all'),
            label: 'Tất cả ($totalCount)',
            selected: selectedFilter == null,
            onTap: () => onSelected(null),
          ),
          for (final status in kSelectableSaleStatuses) ...[
            const SizedBox(width: 8),
            _FilterPill(
              key: Key('my_listings_filter_${status.code}'),
              label: '${status.label} (${countForStatus(status)})',
              selected: selectedFilter == status,
              onTap: () => onSelected(status),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? ListingFormColors.primary : ListingFormColors.fieldFill,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? ListingFormColors.primary
                  : ListingFormColors.fieldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : ListingFormColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MyListingCard extends StatelessWidget {
  const _MyListingCard({
    super.key,
    required this.listing,
    required this.repository,
    required this.categories,
    required this.isUpdatingStatus,
    required this.isRemoving,
    required this.onChangeStatus,
    required this.onEdit,
    required this.onRemove,
  });

  final Listing listing;
  final ListingRepository repository;
  final List<ListingCategoryOption> categories;
  final bool isUpdatingStatus;
  final bool isRemoving;
  final ValueChanged<ListingSaleStatus> onChangeStatus;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isBusy = isUpdatingStatus || isRemoving;
    final formattedPrice = ListingFormValidator.formatListingPrice(
      listing.price,
      postType: listing.postType,
    );
    final categoryLabel = listingCategoryLabel(
      listing.categoryId,
      categories: categories,
    );
    final statusStyle = _saleStatusStyle(listing.saleStatus);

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
              _CardThumbnail(
                imageUrl: listing.coverImageUrl,
                repository: repository,
              ),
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
                          key: ValueKey('listing_status_badge_${listing.id}'),
                          label: listing.saleStatus.label,
                          backgroundColor: statusStyle.badgeFill,
                          textColor: statusStyle.badgeText,
                        ),
                        _StatusBadge(
                          label: listing.postType.label,
                          backgroundColor: const Color(0xFFF3F4F6),
                          textColor: ListingFormColors.textSecondary,
                        ),
                        if (listing.isFree)
                          _StatusBadge(
                            key: ValueKey('listing_free_badge_${listing.id}'),
                            label: 'Miễn phí',
                            backgroundColor: const Color(0xFFDCF9F1),
                            textColor: ListingFormColors.primary,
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
                    const SizedBox(height: 4),
                    Row(
                      key: ValueKey('listing_views_${listing.id}'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.visibility_outlined,
                          size: 14,
                          color: ListingFormColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${listing.viewCount} lượt xem',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: ListingFormColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (listing.isHiddenByAdmin) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.visibility_off_outlined,
                    size: 16,
                    color: ListingFormColors.error,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tin đang bị quản trị viên ẩn. Đổi trạng thái bán không làm tin hiện lại công khai.',
                      style: TextStyle(
                        fontSize: 12,
                        color: ListingFormColors.error,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Text(
                'Trạng thái bán',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: ListingFormColors.textSecondary,
                ),
              ),
              if (isUpdatingStatus) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ListingFormColors.primary,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Đang lưu...',
                  style: TextStyle(
                    fontSize: 12,
                    color: ListingFormColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _SaleStatusSelectorRow(
            listingId: listing.id,
            currentStatus: listing.saleStatus,
            enabled: !isBusy,
            onSelected: onChangeStatus,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: ValueKey('listing_edit_${listing.id}'),
                  onPressed: isBusy ? null : onEdit,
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
                  key: ValueKey('listing_remove_${listing.id}'),
                  onPressed: isBusy ? null : onRemove,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ListingFormColors.error,
                    side: const BorderSide(color: ListingFormColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: isRemoving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ListingFormColors.error,
                          ),
                        )
                      : const Icon(Icons.delete_outline, size: 18),
                  label: Text(isRemoving ? 'Đang gỡ...' : 'Gỡ tin'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SaleStatusSelectorRow extends StatelessWidget {
  const _SaleStatusSelectorRow({
    required this.listingId,
    required this.currentStatus,
    required this.enabled,
    required this.onSelected,
  });

  final String listingId;
  final ListingSaleStatus currentStatus;
  final bool enabled;
  final ValueChanged<ListingSaleStatus> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < kSelectableSaleStatuses.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _SaleStatusOptionButton(
              key: ValueKey(
                'listing_status_${listingId}_${kSelectableSaleStatuses[i].code}',
              ),
              status: kSelectableSaleStatuses[i],
              selected: currentStatus == kSelectableSaleStatuses[i],
              enabled: enabled,
              onTap: () => onSelected(kSelectableSaleStatuses[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _SaleStatusOptionButton extends StatelessWidget {
  const _SaleStatusOptionButton({
    super.key,
    required this.status,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final ListingSaleStatus status;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _saleStatusStyle(status);
    final fillColor = selected ? style.selectedFill : const Color(0xFFF8FAFC);
    final borderColor = selected
        ? style.selectedBorder
        : const Color(0xFFD5E2DE);
    final textColor = selected
        ? style.selectedText
        : ListingFormColors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: status.label,
      child: Material(
        color: fillColor,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 14, color: textColor),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    status.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: enabled
                          ? textColor
                          : textColor.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SaleStatusVisualStyle {
  const _SaleStatusVisualStyle({
    required this.badgeFill,
    required this.badgeText,
    required this.selectedFill,
    required this.selectedBorder,
    required this.selectedText,
  });

  final Color badgeFill;
  final Color badgeText;
  final Color selectedFill;
  final Color selectedBorder;
  final Color selectedText;
}

_SaleStatusVisualStyle _saleStatusStyle(ListingSaleStatus status) {
  return switch (status) {
    ListingSaleStatus.active => const _SaleStatusVisualStyle(
      badgeFill: ListingFormColors.fieldFill,
      badgeText: ListingFormColors.primary,
      selectedFill: Color(0xFFD9F5EC),
      selectedBorder: ListingFormColors.primary,
      selectedText: ListingFormColors.primary,
    ),
    ListingSaleStatus.reserved => const _SaleStatusVisualStyle(
      badgeFill: Color(0xFFFEF3C7),
      badgeText: Color(0xFFB45309),
      selectedFill: Color(0xFFFEF3C7),
      selectedBorder: Color(0xFFD97706),
      selectedText: Color(0xFFB45309),
    ),
    ListingSaleStatus.sold => const _SaleStatusVisualStyle(
      badgeFill: Color(0xFFE5E7EB),
      badgeText: Color(0xFF374151),
      selectedFill: Color(0xFFE5E7EB),
      selectedBorder: Color(0xFF4B5563),
      selectedText: Color(0xFF1F2937),
    ),
    ListingSaleStatus.removed => const _SaleStatusVisualStyle(
      badgeFill: Color(0xFFFEE2E2),
      badgeText: ListingFormColors.error,
      selectedFill: Color(0xFFFEE2E2),
      selectedBorder: ListingFormColors.error,
      selectedText: ListingFormColors.error,
    ),
  };
}

class _CardThumbnail extends StatefulWidget {
  const _CardThumbnail({required this.repository, this.imageUrl});

  final ListingRepository repository;
  final String? imageUrl;

  @override
  State<_CardThumbnail> createState() => _CardThumbnailState();
}

class _CardThumbnailState extends State<_CardThumbnail> {
  Future<Uint8List?>? _imageFuture;

  @override
  void initState() {
    super.initState();
    _initImageFuture();
  }

  @override
  void didUpdateWidget(covariant _CardThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.repository != widget.repository) {
      _initImageFuture();
    }
  }

  void _initImageFuture() {
    final url = widget.imageUrl;
    if (url == null ||
        url.isEmpty ||
        url.startsWith('http://') ||
        url.startsWith('https://')) {
      _imageFuture = null;
      return;
    }
    final cached = ListingLocalImageCache.get(url);
    if (cached != null && cached.isNotEmpty) {
      _imageFuture = null;
      return;
    }
    _imageFuture = widget.repository.loadListingImage(url);
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.imageUrl;
    final localBytes = ListingLocalImageCache.get(imageUrl);
    final isHttpUrl =
        imageUrl != null &&
        (imageUrl.startsWith('http://') || imageUrl.startsWith('https://'));

    Widget imageWidget;
    if (localBytes != null && localBytes.isNotEmpty) {
      imageWidget = Image.memory(
        localBytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else if (isHttpUrl) {
      imageWidget = Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else if (_imageFuture != null) {
      imageWidget = FutureBuilder<Uint8List?>(
        future: _imageFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null || bytes.isEmpty) {
            return _fallback();
          }
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(),
          );
        },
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
    super.key,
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

class _MyListingsErrorState extends StatelessWidget {
  const _MyListingsErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 36,
                backgroundColor: Color(0xFFFEE2E2),
                child: Icon(
                  Icons.cloud_off_outlined,
                  size: 32,
                  color: ListingFormColors.error,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Không thể tải tin của bạn',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: ListingFormColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: ListingFormColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('my_listings_retry_button'),
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: ListingFormColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
