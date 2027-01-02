import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/auth_gate.dart';
import '../../shared/widgets/empty_state.dart';
import '../listings/data/listing_repository.dart';
import '../listings/data/supabase_listing_repository.dart';
import '../profile/saved_controller.dart';
import 'data/explore_repository.dart';
import 'data/listing_explore_repository.dart';
import 'logic/explore_formatters.dart';
import 'logic/explore_query_engine.dart';
import 'listing_card.dart';
import 'listing_detail_screen.dart';
import 'models/explore_models.dart';
import 'widgets/explore_filter_sheet.dart';

const _brandPrimary = Color(0xFF006B58);
const _mintFill = Color(0xFFDCF9F1);

enum _ExploreTab {
  sell('sell', 'Đang bán'),
  buy('buy', 'Tìm mua'),
  free('free', 'Miễn phí');

  const _ExploreTab(this.code, this.label);

  final String code;
  final String label;
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    this.repository,
    this.saved,
    this.onOpenChat,
    this.nowProvider,
  });

  /// Nguồn dữ liệu tin bán & danh mục. Khi không truyền sẽ dùng dữ liệu mẫu
  /// [InMemoryExploreRepository] để chạy độc lập trước khi ghép Issue #3 và #7.
  final ExploreRepository? repository;
  final SavedController? saved;

  /// Điểm nối sang màn Trò chuyện (Issue #6) khi người dùng bấm Nhắn tin.
  final ExploreChatLauncher? onOpenChat;

  /// Cho phép cố định thời gian hiện tại trong kiểm thử.
  final DateTime Function()? nowProvider;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _searchController = TextEditingController();

  ExploreRepository? _repository;
  ListingRepository? _listenedListingRepo;
  String? _activeUserId;
  List<ExploreCategory> _categories = const [];
  List<ExploreListing> _allPublicListings = const [];
  List<ExploreListing> _visibleListings = const [];
  ExploreFilter _filter = const ExploreFilter(postType: ExplorePostType.sell);

  bool _isLoading = false;
  String? _errorMessage;
  int _requestSequence = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRepository();
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _syncRepository(forceReload: true);
    }
  }

  @override
  void dispose() {
    _detachListingListener();
    _searchController.dispose();
    super.dispose();
  }

  SupabaseClient? _tryGetSupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void _detachListingListener() {
    _listenedListingRepo?.removeListener(_onListingsChanged);
    _listenedListingRepo = null;
  }

  void _onListingsChanged() {
    if (!mounted) return;
    _loadData(silent: true);
  }

  void _syncRepository({bool forceReload = false}) {
    final userId = CurrentUser.idOf(context);
    final ExploreRepository nextRepo;

    if (widget.repository != null) {
      nextRepo = widget.repository!;
    } else if (userId != null) {
      final client = _tryGetSupabaseClient();
      if (client != null) {
        final listingRepo = SupabaseListingRepository.forClient(
          client,
          ownerId: userId,
        );
        if (_repository is ListingExploreRepository &&
            identical(
              (_repository as ListingExploreRepository).listingRepository,
              listingRepo,
            )) {
          nextRepo = _repository!;
        } else {
          nextRepo = ListingExploreRepository(listingRepo, client: client);
        }
      } else {
        nextRepo = _repository ?? InMemoryExploreRepository();
      }
    } else {
      nextRepo = _repository ?? InMemoryExploreRepository();
    }

    final repoChanged = !identical(nextRepo, _repository);
    final userChanged = userId != _activeUserId;
    if (!repoChanged && !userChanged && !forceReload && _repository != null) {
      return;
    }

    _detachListingListener();
    _repository = nextRepo;
    _activeUserId = userId;

    if (nextRepo is ListingExploreRepository) {
      _listenedListingRepo = nextRepo.listingRepository;
      _listenedListingRepo!.addListener(_onListingsChanged);
    }

    if (nextRepo is InMemoryExploreRepository) {
      _categories = nextRepo.getActiveCategoriesSync();
      _allPublicListings = nextRepo.getPublicListingsSync();
      _visibleListings = filterAndSortListings(_allPublicListings, _filter);
      _isLoading = false;
      _errorMessage = null;
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    _loadData(silent: true);
  }

  Future<void> _loadData({bool silent = false}) async {
    final repo = _repository;
    if (repo == null) return;
    final requestId = ++_requestSequence;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final categories = await repo.getActiveCategories();
      final allPublic = await repo.getPublicListings();
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _categories = categories;
        _allPublicListings = allPublic;
        _visibleListings = filterAndSortListings(allPublic, _filter);
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      if (silent && _allPublicListings.isNotEmpty) {
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = 'Không thể tải danh sách tin bán. Vui lòng thử lại.';
      });
    }
  }

  void _applyFilterState(ExploreFilter nextFilter) {
    setState(() {
      _filter = nextFilter;
      _visibleListings = filterAndSortListings(_allPublicListings, _filter);
    });
  }

  _ExploreTab get _activeTab {
    if (_filter.onlyFree) return _ExploreTab.free;
    if (_filter.postType == ExplorePostType.buy) return _ExploreTab.buy;
    return _ExploreTab.sell;
  }

  void _selectTab(_ExploreTab tab) {
    if (_activeTab == tab) return;
    switch (tab) {
      case _ExploreTab.sell:
        _applyFilterState(
          _filter.copyWith(postType: ExplorePostType.sell, onlyFree: false),
        );
      case _ExploreTab.buy:
        _applyFilterState(
          _filter.copyWith(postType: ExplorePostType.buy, onlyFree: false),
        );
      case _ExploreTab.free:
        _applyFilterState(
          _filter.copyWith(
            postType: ExplorePostType.sell,
            onlyFree: true,
            clearMinPrice: true,
            clearMaxPrice: true,
            sortOrder: ExploreSortOrder.newest,
          ),
        );
    }
  }

  void _updateSearch(String text) {
    _applyFilterState(_filter.copyWith(query: text));
  }

  void _toggleQuickCategory(String categoryId) {
    final isSame = _filter.categoryId == categoryId;
    _applyFilterState(
      isSame
          ? _filter.copyWith(clearCategory: true)
          : _filter.copyWith(categoryId: categoryId),
    );
  }

  void _clearCategoryFilter() {
    _applyFilterState(_filter.copyWith(clearCategory: true));
  }

  void _clearPriceFilter() {
    _applyFilterState(
      _filter.copyWith(clearMinPrice: true, clearMaxPrice: true),
    );
  }

  void _clearAllFilters({bool alsoClearQuery = false}) {
    if (alsoClearQuery) {
      _searchController.clear();
    }
    _applyFilterState(
      alsoClearQuery
          ? ExploreFilter(
              postType: _filter.postType,
              onlyFree: _filter.onlyFree,
              sortOrder: _filter.onlyFree
                  ? ExploreSortOrder.newest
                  : _filter.sortOrder,
            )
          : _filter.clearFilters(),
    );
  }

  Future<void> _openFilterSheet() async {
    FocusScope.of(context).unfocus();
    final updated = await showExploreFilterSheet(
      context: context,
      initialFilter: _filter,
      categories: _categories,
      availableListings: _allPublicListings,
    );
    if (updated == null || !mounted) return;
    _applyFilterState(updated);
  }

  Future<void> _openSortSheet() async {
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<ExploreSortOrder>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD0D8D6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Sắp xếp theo',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final option in ExploreSortOrder.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      option.label,
                      style: TextStyle(
                        fontWeight: _filter.sortOrder == option
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: _filter.sortOrder == option
                            ? _brandPrimary
                            : null,
                      ),
                    ),
                    trailing: _filter.sortOrder == option
                        ? const Icon(Icons.check, color: _brandPrimary)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(option),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    _applyFilterState(_filter.copyWith(sortOrder: selected));
  }

  Future<void> _openListingDetail(ExploreListing listing) async {
    final repo = _repository;
    if (repo == null) return;
    final currentUserId = CurrentUser.idOf(context);
    FocusScope.of(context).unfocus();
    final saved = widget.saved;
    final route = MaterialPageRoute<void>(
      builder: (context) => ListingDetailScreen(
        listingId: listing.id,
        saved: saved,
        repository: repo,
        initialListing: listing,
        categories: _categories,
        currentUserId: currentUserId,
        onOpenChat: widget.onOpenChat,
        nowProvider: widget.nowProvider,
      ),
    );
    if (saved == null) {
      await Navigator.of(context).push(route);
    } else {
      await saved.push(context, route);
    }
    if (!mounted) return;
    // Giữ nguyên từ khóa, bộ lọc và sắp xếp nhưng đồng bộ lại trạng thái tin công khai.
    await _loadData(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingSkeleton();
    }

    if (_errorMessage != null) {
      return _buildErrorState(context);
    }

    final activeTab = _activeTab;
    final hasAnyInCurrentTab = switch (activeTab) {
      _ExploreTab.free => _allPublicListings.any((item) => item.isFree),
      _ExploreTab.buy => _allPublicListings.any(
        (item) => item.postType == ExplorePostType.buy,
      ),
      _ExploreTab.sell => _allPublicListings.any(
        (item) => item.postType == ExplorePostType.sell,
      ),
    };

    if (_allPublicListings.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadData(silent: true),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _buildPostTypeTabs(activeTab),
                    ),
                    _buildEmptyTabState(activeTab),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    final hasHiddenCategoryFilter =
        _filter.categoryId != null &&
        !_categories.any((c) => c.id == _filter.categoryId);
    final showSecondaryFilterBar =
        _filter.hasPriceFilter || hasHiddenCategoryFilter;

    return RefreshIndicator(
      onRefresh: () => _loadData(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _buildPostTypeTabs(activeTab),
          const SizedBox(height: 12),
          if (!hasAnyInCurrentTab)
            _buildEmptyTabState(activeTab)
          else ...[
            _buildSearchAndFilterRow(),
            if (_categories.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildQuickCategories(),
            ],
            if (showSecondaryFilterBar) ...[
              const SizedBox(height: 12),
              _buildActiveFilterChips(
                includeCategoryChip: hasHiddenCategoryFilter,
              ),
            ],
            const SizedBox(height: 16),
            if (_visibleListings.isEmpty)
              _buildNoMatchState()
            else ...[
              _buildResultsHeader(context),
              const SizedBox(height: 16),
              _buildListingsGrid(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildPostTypeTabs(_ExploreTab selectedTab) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _mintFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final tab in _ExploreTab.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: selectedTab == tab,
                label: tab.label,
                child: GestureDetector(
                  key: Key('explore_tab_${tab.code}'),
                  onTap: () => _selectTab(tab),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selectedTab == tab
                          ? _brandPrimary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selectedTab == tab
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selectedTab == tab
                            ? Colors.white
                            : const Color(0xFF28463F),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyTabState(_ExploreTab tab) {
    switch (tab) {
      case _ExploreTab.free:
        return const EmptyState(
          icon: Icons.volunteer_activism_outlined,
          title: 'Chưa có đồ miễn phí',
          description:
              'Các món đồ sinh viên cho tặng miễn phí sẽ xuất hiện ở đây.',
        );
      case _ExploreTab.buy:
        return const EmptyState(
          icon: Icons.manage_search_outlined,
          title: 'Chưa có tin tìm mua',
          description:
              'Các bài đăng tìm mua giáo trình và đồ dùng của sinh viên sẽ xuất hiện ở đây.',
        );
      case _ExploreTab.sell:
        return const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'Chưa có tin bán',
          description:
              'Giáo trình, đồ dùng và các món đồ sinh viên đăng bán sẽ xuất hiện ở đây.',
        );
    }
  }

  Widget _buildSearchAndFilterRow() {
    final hasFilters = _filter.hasActiveFilters;
    return Row(
      children: [
        Expanded(
          child: TextField(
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
              fillColor: _mintFill,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: hasFilters ? 'Bộ lọc (đang áp dụng)' : 'Bộ lọc',
          child: Material(
            color: _mintFill,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const Key('explore_filter_button'),
              borderRadius: BorderRadius.circular(14),
              onTap: _openFilterSheet,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: hasFilters
                      ? Border.all(color: _brandPrimary, width: 1.5)
                      : null,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Tooltip(
                      message: 'Bộ lọc',
                      child: Icon(Icons.tune, color: Color(0xFF1F2A28)),
                    ),
                    if (hasFilters)
                      Positioned(
                        top: 9,
                        right: 9,
                        child: Container(
                          key: const Key('explore_filter_active_dot'),
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: _brandPrimary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickCategories() {
    // Giữ cố định hàng danh mục kèm mục "Tất cả" để chuyển đổi mượt không nhảy bố cục.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuickCategoryTile(
            key: const Key('explore_category_all'),
            label: 'Tất cả',
            icon: Icons.grid_view_rounded,
            background: const Color(0xFFE8F3F0),
            selected: _filter.categoryId == null,
            onTap: _clearCategoryFilter,
          ),
          for (final category in _categories) ...[
            const SizedBox(width: 12),
            _QuickCategoryTile.fromCategory(
              key: ValueKey('explore_category_${category.id}'),
              category: category,
              selected: _filter.categoryId == category.id,
              onTap: () => _toggleQuickCategory(category.id),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveFilterChips({bool includeCategoryChip = false}) {
    final priceLabel = _filter.onlyFree
        ? null
        : formatPriceRangeChipLabel(
            minPrice: _filter.minPrice,
            maxPrice: _filter.maxPrice,
          );
    final categoryLabel = includeCategoryChip && _filter.categoryId != null
        ? resolveCategoryLabel(_filter.categoryId!, _categories)
        : null;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (categoryLabel != null)
          _ActiveFilterPill(
            label: categoryLabel,
            removeTooltip: 'Xóa lọc danh mục',
            onRemove: _clearCategoryFilter,
          ),
        if (priceLabel != null)
          _ActiveFilterPill(
            label: priceLabel,
            removeTooltip: 'Xóa lọc khoảng giá',
            onRemove: _clearPriceFilter,
          ),
        TextButton(
          key: const Key('explore_clear_filters_button'),
          onPressed: _clearAllFilters,
          style: TextButton.styleFrom(
            foregroundColor: _brandPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 36),
          ),
          child: const Text(
            'Xóa bộ lọc',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildResultsHeader(BuildContext context) {
    final theme = Theme.of(context);
    final headerTitle = _filter.hasQueryOrFilters
        ? '${_visibleListings.length} kết quả'
        : '${_visibleListings.length} tin';
    final sortLabel =
        _filter.hasQueryOrFilters ||
            _filter.sortOrder != ExploreSortOrder.newest
        ? _filter.sortOrder.label
        : 'Sắp xếp';

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text(
          headerTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            color: _filter.hasQueryOrFilters
                ? const Color(0xFF1F2A28)
                : theme.colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (!_filter.onlyFree)
          InkWell(
            key: const Key('explore_sort_button'),
            borderRadius: BorderRadius.circular(10),
            onTap: _openSortSheet,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.swap_vert, size: 18, color: _brandPrimary),
                  const SizedBox(width: 4),
                  Text(
                    sortLabel,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _brandPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildListingsGrid() {
    final now = widget.nowProvider?.call();
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth;
        final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
        final cardWidth = width < 280 || largeText ? width : (width - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: 16,
          children: [
            for (final listing in _visibleListings)
              SizedBox(
                width: cardWidth,
                child: ListingCard(
                  listing: listing,
                  saved: widget.saved,
                  now: now,
                  onTap: () => _openListingDetail(listing),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildNoMatchState() {
    final hasFilters = _filter.hasActiveFilters;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EmptyState(
          icon: Icons.search_off,
          title: 'Không tìm thấy tin',
          description: hasFilters
              ? 'Không có tin nào khớp với từ khóa và bộ lọc hiện tại.'
              : 'Hãy thử từ khóa khác.',
        ),
        if (hasFilters)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OutlinedButton(
              onPressed: () => _clearAllFilters(alsoClearQuery: true),
              style: OutlinedButton.styleFrom(
                foregroundColor: _brandPrimary,
                side: const BorderSide(color: _brandPrimary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Xóa tìm kiếm và bộ lọc'),
            ),
          ),
      ],
    );
  }

  Widget _buildLoadingSkeleton() {
    return Semantics(
      label: 'Đang tải danh sách tin bán',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFE9F2EF),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              final width = constraints.maxWidth;
              final cardWidth = width < 280 ? width : (width - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: 16,
                children: [
                  for (var i = 0; i < 4; i++)
                    SizedBox(
                      width: cardWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFE9F2EF),
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 14,
                            width: cardWidth * 0.8,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE9F2EF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 14,
                            width: cardWidth * 0.45,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE9F2EF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: colors.errorContainer,
                child: Icon(
                  Icons.cloud_off_outlined,
                  size: 36,
                  color: colors.onErrorContainer,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Không thể tải danh sách tin',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('explore_retry_button'),
                onPressed: _loadData,
                style: FilledButton.styleFrom(
                  backgroundColor: _brandPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(140, 46),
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

class _QuickCategoryTile extends StatelessWidget {
  const _QuickCategoryTile({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.selected,
    required this.onTap,
  });

  factory _QuickCategoryTile.fromCategory({
    Key? key,
    required ExploreCategory category,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final style = _categoryVisual(category.id);
    return _QuickCategoryTile(
      key: key,
      label: category.label,
      icon: style.icon,
      background: style.background,
      selected: selected,
      onTap: onTap,
    );
  }

  final String label;
  final IconData icon;
  final Color background;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          width: largeText ? 104 : 78,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: selected ? _brandPrimary : background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  color: selected ? Colors.white : _brandPrimary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? _brandPrimary : const Color(0xFF1F2A28),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static ({IconData icon, Color background}) _categoryVisual(
    String categoryId,
  ) {
    return switch (categoryId) {
      'textbooks' => (
        icon: Icons.menu_book_rounded,
        background: const Color(0xFFDCF9F1),
      ),
      'electronics' => (
        icon: Icons.headphones_rounded,
        background: const Color(0xFFFFE49E),
      ),
      'household' => (
        icon: Icons.light_outlined,
        background: const Color(0xFFE3ECEA),
      ),
      'study_supplies' => (
        icon: Icons.calculate_outlined,
        background: const Color(0xFFE2F1FA),
      ),
      'vehicles' => (
        icon: Icons.pedal_bike_outlined,
        background: const Color(0xFFFBE9DF),
      ),
      _ => (icon: Icons.backpack_outlined, background: const Color(0xFFDDF4EE)),
    };
  }
}

class _ActiveFilterPill extends StatelessWidget {
  const _ActiveFilterPill({
    required this.label,
    required this.removeTooltip,
    required this.onRemove,
  });

  final String label;
  final String removeTooltip;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _mintFill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF8CD3C2)),
      ),
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              label,
              style: const TextStyle(
                color: _brandPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: removeTooltip,
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 16, color: _brandPrimary),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
