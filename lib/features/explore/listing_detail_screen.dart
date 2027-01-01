import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/auth_gate.dart';
import '../chat/conversation_screen.dart';
import '../chat/data/chat_repository.dart';
import '../chat/data/supabase_chat_repository.dart';
import '../chat/models/chat_models.dart';
import 'data/explore_repository.dart';
import 'logic/explore_formatters.dart';
import 'logic/listing_share_text.dart';
import 'logic/similar_listings.dart';
import 'models/explore_models.dart';
import 'widgets/explore_image.dart';
import 'widgets/listing_detail_top_bar.dart';
import 'widgets/listing_share_sheet.dart';
import 'widgets/similar_listings_section.dart';

/// Callback bàn giao mã tin và mã người bán sang màn Trò chuyện (Issue #6).
typedef ExploreChatLauncher = void Function(
  BuildContext context,
  ExploreChatTarget target,
);

/// Mở bảng chia sẻ với [text]. [origin] là vùng nút bấm, cần cho iPad.
typedef ListingShareLauncher = Future<void> Function(String text, Rect? origin);

Future<void> _openSystemShareSheet(String text, Rect? origin) async {
  await SharePlus.instance.share(
    ShareParams(text: text, sharePositionOrigin: origin),
  );
}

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
    this.initialListing,
    this.categories = const [],
    this.currentUserId,
    this.onOpenChat,
    this.chatRepository,
    this.onShare = _openSystemShareSheet,
    this.nowProvider,
  });

  final String listingId;
  final ExploreRepository repository;
  final ExploreListing? initialListing;
  final List<ExploreCategory> categories;
  final String? currentUserId;
  final ExploreChatLauncher? onOpenChat;
  final ChatRepository? chatRepository;

  /// Lệnh mở bảng chia sẻ, thay được trong kiểm thử.
  final ListingShareLauncher onShare;
  final DateTime Function()? nowProvider;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  final _pageController = PageController();

  ExploreListing? _listing;
  List<ExploreCategory> _categories = const [];

  /// `null` khi đang tải, danh sách rỗng khi không có gợi ý.
  List<ExploreListing>? _similarListings;
  bool _similarFailed = false;

  /// Tin đã dùng để tải gợi ý, giúp không gọi lại khi dữ liệu không đổi.
  ExploreListing? _similarSource;
  bool _isLoading = false;
  bool _isOpeningChat = false;
  bool _isSharing = false;

  /// `true` khi máy chủ đã xác nhận [_listing], không phải dữ liệu truyền sẵn.
  bool _isListingConfirmed = false;
  bool _hasResolvedOnce = false;
  String? _errorMessage;
  int _currentImageIndex = 0;
  int _requestSequence = 0;

  @override
  void initState() {
    super.initState();
    _listing = widget.initialListing;
    _categories = widget.categories;
    _hasResolvedOnce = widget.initialListing != null;
    _loadEverything();
  }

  @override
  void didUpdateWidget(covariant ListingDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId ||
        oldWidget.repository != widget.repository) {
      _listing = widget.initialListing;
      _categories = widget.categories;
      _similarListings = null;
      _similarFailed = false;
      _similarSource = null;
      _isListingConfirmed = false;
      _hasResolvedOnce = widget.initialListing != null;
      _errorMessage = null;
      _currentImageIndex = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      _loadEverything();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Tải chi tiết và gợi ý song song. Tin truyền sẵn đã có danh mục và loại tin
  /// nên gợi ý không phải chờ chi tiết. Mở từ link thì chưa có, phải chờ.
  ///
  /// Gợi ý gửi trước để dùng lại kết nối đang mở, vì phần này cần hai lượt gọi
  /// còn chi tiết đã có sẵn dữ liệu để hiện.
  void _loadEverything() {
    final initial = widget.initialListing;
    if (initial != null && initial.isPubliclyActive) {
      _loadSimilarListings(initial);
    }
    _loadLatestDetail();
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
      final (latestListing, latestCategories) = await (
        widget.repository.getListingById(widget.listingId),
        _categories.isEmpty
            ? widget.repository.getActiveCategories()
            : Future.value(_categories),
      ).wait;
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _listing = latestListing;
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
      if (latestListing != null &&
          latestListing.isPubliclyActive &&
          !_hasSameSuggestions(_similarSource, latestListing)) {
        unawaited(_loadSimilarListings(latestListing));
      }
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Không thể tải thông tin bài đăng. Vui lòng thử lại.';
      });
    }
  }

  /// Gợi ý chỉ phụ thuộc vào ba trường này của tin đang xem.
  bool _hasSameSuggestions(ExploreListing? a, ExploreListing b) =>
      a != null &&
      a.categoryId == b.categoryId &&
      a.postType == b.postType &&
      a.title == b.title;

  /// Tải gợi ý tách khỏi phần chi tiết. Lỗi ở đây chỉ ảnh hưởng mục Tin tương
  /// tự. Bỏ kết quả nếu [_similarSource] đã đổi, tức là có lần tải mới hơn.
  Future<void> _loadSimilarListings(ExploreListing listing) async {
    setState(() {
      _similarSource = listing;
      _similarListings = null;
      _similarFailed = false;
    });
    try {
      final candidates = await widget.repository.getPublicListings(
        filter: ExploreFilter(
          categoryId: listing.categoryId,
          postType: listing.postType,
        ),
      );
      if (!mounted || !identical(listing, _similarSource)) return;
      setState(
        () => _similarListings = rankSimilarListings(listing, candidates),
      );
    } catch (_) {
      if (!mounted || !identical(listing, _similarSource)) return;
      setState(() => _similarFailed = true);
    }
  }

  void _openSimilarListing(ExploreListing listing) {
    final currentUserId = _resolveCurrentUserId(context);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ListingDetailScreen(
          listingId: listing.id,
          repository: widget.repository,
          initialListing: listing,
          categories: _categories,
          currentUserId: currentUserId,
          onOpenChat: widget.onOpenChat,
          chatRepository: widget.chatRepository,
          onShare: widget.onShare,
          nowProvider: widget.nowProvider,
        ),
      ),
    );
  }

  Future<void> _handleShare(ExploreListing listing, Rect? origin) async {
    if (_isSharing) return;
    _isSharing = true;
    try {
      final action = await showListingShareSheet(context, listing.title.trim());
      if (!mounted || action == null || widget.listingId != listing.id) return;
      final link = buildListingShareText(listing);
      if (action == ListingShareAction.copy) {
        await Clipboard.setData(ClipboardData(text: link));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Đã sao chép liên kết')));
      } else {
        await widget.onShare(link, origin);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Không thể chia sẻ liên kết. Vui lòng thử lại.'),
          ),
        );
    } finally {
      _isSharing = false;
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
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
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
                  formatVnd(listing.price),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _brandPrimary,
                  ),
                ),
                // Điểm gắn lượt xem (Issue #20): giữa giá và các nhãn.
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
          if (_similarFailed || (_similarListings?.isNotEmpty ?? true))
            SliverPadding(
              padding: const EdgeInsets.only(top: 20),
              sliver: SliverToBoxAdapter(
                child: SimilarListingsSection(
                  listings: _similarListings,
                  hasError: _similarFailed,
                  now: now,
                  onSelected: _openSimilarListing,
                  onRetry: () => _loadSimilarListings(listing),
                ),
              ),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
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
            // Điểm gắn nút Tim (Issue #23) và Báo cáo (Issue #22): truyền
            // favoriteAction và reportAction.
            child: ListingDetailTopBar(
              isOwnListing: _isOwnListing(context, listing),
              onBack: () => Navigator.of(context).maybePop(),
              onShare: _isListingConfirmed
                  ? (origin) => _handleShare(listing, origin)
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
