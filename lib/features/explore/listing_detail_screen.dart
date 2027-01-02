import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/auth_gate.dart';
import '../chat/conversation_screen.dart';
import '../chat/data/chat_repository.dart';
import '../chat/data/supabase_chat_repository.dart';
import '../chat/models/chat_models.dart';
import '../profile/favorite_button.dart';
import '../profile/saved_controller.dart';
import '../reports/listing_report.dart';
import '../reports/report_button.dart';
import 'data/explore_repository.dart';
import 'logic/explore_formatters.dart';
import 'models/explore_models.dart';
import 'widgets/explore_image.dart';
import 'widgets/listing_detail_top_bar.dart';

/// Callback bàn giao mã tin và mã người bán sang màn Trò chuyện (Issue #6).
typedef ExploreChatLauncher = void Function(
  BuildContext context,
  ExploreChatTarget target,
);

const _brandPrimary = Color(0xFF006B58);
const _mintBadgeFill = Color(0xFFDCF9F1);

/// Màn hình Chi tiết tin bán theo thiết kế màn 04.
///
/// Tự kiểm tra lại trạng thái mới nhất của tin qua [repository.getListingById]
/// để báo phù hợp nếu tin đã bán, đang giữ chỗ, đã gỡ hoặc bị ẩn do kiểm duyệt.
class ListingDetailScreen extends StatefulWidget {
  const ListingDetailScreen({
    super.key,
    required this.listingId,
    required this.repository,
    this.saved,
    this.initialListing,
    this.categories = const [],
    this.currentUserId,
    this.onOpenChat,
    this.chatRepository,
    this.onSubmitReport,
    this.nowProvider,
  });

  final String listingId;
  final ExploreRepository repository;
  final SavedController? saved;
  final ExploreListing? initialListing;
  final List<ExploreCategory> categories;
  final String? currentUserId;
  final ExploreChatLauncher? onOpenChat;
  final ChatRepository? chatRepository;
  final SubmitReport? onSubmitReport;
  final DateTime Function()? nowProvider;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  final _pageController = PageController();

  ExploreListing? _listing;
  List<ExploreCategory> _categories = const [];
  String? _inheritedUserId;
  int _viewCount = 0;
  String? _recordedViewForListingId;
  bool _hasStartedInitialLoad = false;
  bool _isLoading = false;
  bool _isOpeningChat = false;
  bool _isListingConfirmed = false;
  bool _hasResolvedOnce = false;
  String? _errorMessage;
  int _currentImageIndex = 0;
  int _requestSequence = 0;

  @override
  void initState() {
    super.initState();
    _listing = widget.initialListing;
    _viewCount = widget.initialListing?.viewCount ?? 0;
    _categories = widget.categories;
    _hasResolvedOnce = widget.initialListing != null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inheritedUserId = CurrentUser.idOf(context);
    if (!_hasStartedInitialLoad) {
      _hasStartedInitialLoad = true;
      _loadLatestDetail();
    }
  }

  @override
  void didUpdateWidget(covariant ListingDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId ||
        oldWidget.repository != widget.repository) {
      _listing = widget.initialListing;
      _viewCount = widget.initialListing?.viewCount ?? 0;
      _recordedViewForListingId = null;
      _categories = widget.categories;
      _isListingConfirmed = false;
      _hasResolvedOnce = widget.initialListing != null;
      _errorMessage = null;
      _currentImageIndex = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      _loadLatestDetail();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadLatestDetail() async {
    final requestId = ++_requestSequence;
    final showBlockingLoader = !_hasResolvedOnce;
    if (showBlockingLoader) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final shouldRecordView =
          _recordedViewForListingId != widget.listingId &&
          (widget.initialListing == null ||
              widget.initialListing!.isPubliclyActive);
      Future<int?>? recordViewFuture;
      if (shouldRecordView) {
        _recordedViewForListingId = widget.listingId;
        final viewerId =
            widget.currentUserId ??
            widget.chatRepository?.currentUserId ??
            _inheritedUserId;
        recordViewFuture = widget.repository
            .recordListingView(widget.listingId, viewerUserId: viewerId)
            .catchError((_) => null);
      }

      final latestListing = await widget.repository.getListingById(
        widget.listingId,
      );
      final recordedCount = recordViewFuture != null
          ? await recordViewFuture
          : null;

      var latestCategories = _categories;
      if (latestCategories.isEmpty) {
        latestCategories = await widget.repository.getActiveCategories();
      }
      if (!mounted || requestId != _requestSequence) return;

      final resolvedViewCount =
          latestListing != null &&
              latestListing.isPubliclyActive &&
              recordedCount != null
          ? recordedCount
          : (latestListing?.viewCount ?? _viewCount);

      setState(() {
        _listing = latestListing?.copyWith(viewCount: resolvedViewCount);
        _viewCount = resolvedViewCount;
        _categories = latestCategories;
        _isListingConfirmed = true;
        _isLoading = false;
        _hasResolvedOnce = true;
        _errorMessage = null;
        if (_listing != null &&
            _currentImageIndex >= _listing!.imageUrls.length) {
          _currentImageIndex = 0;
        }
      });
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Không thể tải thông tin bài đăng. Vui lòng thử lại.';
      });
    }
  }

  String? _resolveCurrentUserId(BuildContext context) {
    return widget.currentUserId ??
        widget.chatRepository?.currentUserId ??
        CurrentUser.idOf(context);
  }

  bool _isOwnListing(BuildContext context, ExploreListing listing) {
    final effectiveUserId = _resolveCurrentUserId(context);
    return effectiveUserId != null && effectiveUserId == listing.sellerId;
  }

  ChatRepository? _resolveChatRepository(BuildContext context) {
    if (widget.chatRepository != null) return widget.chatRepository;
    final userId = _resolveCurrentUserId(context);
    if (userId == null || userId.isEmpty) return null;
    try {
      return SupabaseChatRepository.forClient(
        Supabase.instance.client,
        userId: userId,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleOpenChat(
    BuildContext context,
    ExploreListing listing,
  ) async {
    if (_isOwnListing(context, listing)) {
      return;
    }
    final target = ExploreChatTarget(
      listingId: listing.id,
      sellerId: listing.sellerId,
      listingTitle: listing.title,
      listingPrice: listing.price,
      sellerName: listing.sellerName,
      sellerSchool: listing.sellerSchool,
    );

    if (widget.onOpenChat != null) {
      widget.onOpenChat!(context, target);
      return;
    }

    final currentUserId = _resolveCurrentUserId(context);
    if (currentUserId != null && currentUserId == listing.sellerId) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Bạn không thể nhắn tin cho tin đăng của chính mình.',
            ),
          ),
        );
      return;
    }

    final chatRepo = _resolveChatRepository(context);
    if (chatRepo == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Vui lòng đăng nhập để nhắn tin cho ${listing.sellerName} về "${listing.title}".',
            ),
          ),
        );
      return;
    }

    if (_isOpeningChat) return;
    setState(() => _isOpeningChat = true);
    try {
      final conversation = await chatRepo.openOrCreateConversation(
        ChatStartRequest(
          listingId: listing.id,
          sellerId: listing.sellerId,
          listingTitle: listing.title,
          listingPrice: listing.price,
          listingPostType: ChatPostType.fromCode(listing.postType.code),
          listingCoverPath: listing.coverImageUrl,
          sellerName: listing.sellerName,
          sellerSchool: listing.sellerSchool,
        ),
      );
      if (!context.mounted) return;
      setState(() => _isOpeningChat = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ConversationScreen(
            conversation: conversation,
            repository: chatRepo,
            nowProvider: widget.nowProvider,
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      setState(() => _isOpeningChat = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error is ChatException
                  ? error.message
                  : 'Không thể mở cuộc trò chuyện. Vui lòng thử lại.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _listing == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chi tiết tin')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null && _listing == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chi tiết tin')),
        body: _UnavailableListingState(
          icon: Icons.error_outline,
          title: 'Không thể tải bài đăng',
          description: _errorMessage!,
          primaryActionLabel: 'Thử lại',
          onPrimaryAction: _loadLatestDetail,
          secondaryActionLabel: 'Quay lại danh sách',
          onSecondaryAction: () => Navigator.of(context).maybePop(),
        ),
      );
    }

    final listing = _listing;
    if (listing == null || !listing.isPubliclyActive) {
      final info = _unavailableInfo(listing);
      return Scaffold(
        appBar: AppBar(title: const Text('Chi tiết tin')),
        body: _UnavailableListingState(
          icon: info.icon,
          title: info.title,
          description: info.description,
          primaryActionLabel: 'Quay lại danh sách',
          onPrimaryAction: () => Navigator.of(context).maybePop(),
        ),
      );
    }

    return _buildPublicDetail(context, listing);
  }

  Widget _buildPublicDetail(BuildContext context, ExploreListing listing) {
    final theme = Theme.of(context);
    final now = widget.nowProvider?.call();
    final images = listing.imageUrls.isEmpty
        ? const <String?>[null]
        : listing.imageUrls;
    final categoryName = resolveCategoryLabel(listing.categoryId, _categories);
    final relativeTime = formatRelativeTime(
      listing.createdAt,
      now: now,
      withSuffix: true,
    );
    final sellerInitial = listing.sellerName.trim().isEmpty
        ? 'U'
        : listing.sellerName.trim()[0].toUpperCase();

    final isOwnListing = _isOwnListing(context, listing);
    final statusBadgeLabel = listing.postType == ExplorePostType.buy
        ? ExplorePostType.buy.label
        : listing.saleStatus.label;

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _buildGalleryHeader(context, listing, images),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            sliver: SliverList.list(
              children: [
                Text(
                  listing.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF14201E),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatExploreListingPrice(listing),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _brandPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  key: const Key('detail_view_count'),
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatViewCount(_viewCount),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _mintBadgeFill,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusBadgeLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: _brandPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (listing.isFree)
                      Container(
                        key: const Key('detail_free_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _brandPrimary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Miễn phí',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFD5DFDC)),
                      ),
                      child: Text(
                        listing.condition.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: const Color(0xFF22302D),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Text(
                      '$categoryName • $relativeTime',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, color: Color(0xFFE7EEEC)),
                const SizedBox(height: 16),
                Text(
                  'Mô tả',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  listing.description.trim().isEmpty
                      ? 'Người bán chưa bổ sung mô tả chi tiết.'
                      : listing.description,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    height: 1.5,
                    color: const Color(0xFF33413E),
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, color: Color(0xFFE7EEEC)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: _mintBadgeFill,
                      child: Text(
                        sellerInitial,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: _brandPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            listing.sellerName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (listing.sellerSchool != null &&
                              listing.sellerSchool!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              listing.sellerSchool!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE7EEEC))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: isOwnListing
              ? Container(
                  key: const Key('detail_own_listing_notice'),
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F6F5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD5DFDC)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: 20,
                        color: Color(0xFF4F635E),
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Đây là tin do bạn đăng',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF4F635E),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : FilledButton.icon(
                  key: const Key('detail_message_button'),
                  onPressed: _isOpeningChat
                      ? null
                      : () => _handleOpenChat(context, listing),
                  icon: _isOpeningChat
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.chat_bubble_outline),
                  label: const Text(
                    'Nhắn tin',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildGalleryHeader(
    BuildContext context,
    ExploreListing listing,
    List<String?> images,
  ) {
    final saved = widget.saved;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final galleryHeight = (screenHeight * 0.38).clamp(220.0, 340.0);

    return SizedBox(
      height: galleryHeight,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: images.length,
            onPageChanged: (index) =>
                setState(() => _currentImageIndex = index),
            itemBuilder: (context, index) {
              return ExploreImage(imageUrl: images[index]);
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Dùng nguyên thanh công cụ của Issue #19 (c39a2cc).
            child: ListingDetailTopBar(
              isOwnListing: _isOwnListing(context, listing),
              onBack: () => Navigator.of(context).maybePop(),
              favoriteAction: saved == null || !_isListingConfirmed
                  ? null
                  : FavoriteButton(
                      controller: saved,
                      listingId: listing.id,
                      ownerId: listing.sellerId,
                    ),
              reportAction:
                  (_resolveCurrentUserId(context)?.isNotEmpty ?? false)
                  ? ReportButton(
                      listingId: listing.id,
                      submit: widget.onSubmitReport,
                    )
                  : null,
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '${_currentImageIndex + 1} / ${images.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({IconData icon, String title, String description}) _unavailableInfo(
    ExploreListing? listing,
  ) {
    if (listing == null || listing.saleStatus == ExploreSaleStatus.removed) {
      return (
        icon: Icons.remove_shopping_cart_outlined,
        title: 'Tin này không còn hiển thị',
        description:
            'Bài đăng đã bị người bán gỡ hoặc không còn tồn tại trên hệ thống.',
      );
    }

    // Ưu tiên kiểm tra cờ kiểm duyệt độc lập với trạng thái bán.
    if (listing.isHiddenByAdmin) {
      return (
        icon: Icons.visibility_off_outlined,
        title: 'Tin đã bị ẩn do kiểm duyệt',
        description:
            'Bài đăng này hiện không còn công khai vì đã bị quản trị viên ẩn.',
      );
    }

    if (listing.saleStatus == ExploreSaleStatus.sold) {
      return (
        icon: Icons.check_circle_outline,
        title: 'Món đồ này đã được bán',
        description: 'Người bán đã chuyển tin sang trạng thái Đã bán nên tin không còn hiển thị công khai.',
      );
    }

    return (
      icon: Icons.bookmark_border,
      title: 'Món đồ này đang được giữ chỗ',
      description: 'Người bán đã đánh dấu Đã giữ chỗ cho người mua khác nên tin tạm ẩn khỏi danh sách đang bán.',
    );
  }
}

class _UnavailableListingState extends StatelessWidget {
  const _UnavailableListingState({
    required this.icon,
    required this.title,
    required this.description,
    required this.primaryActionLabel,
    required this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String primaryActionLabel;
  final VoidCallback onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: colors.primaryContainer,
                child: Icon(icon, size: 36, color: colors.onPrimaryContainer),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onPrimaryAction,
                style: FilledButton.styleFrom(
                  backgroundColor: _brandPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(primaryActionLabel),
              ),
              if (secondaryActionLabel != null &&
                  onSecondaryAction != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: onSecondaryAction,
                  child: Text(secondaryActionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
