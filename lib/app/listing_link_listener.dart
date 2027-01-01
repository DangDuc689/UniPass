import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/explore/data/explore_repository.dart';
import '../features/explore/data/listing_explore_repository.dart';
import '../features/explore/listing_detail_screen.dart';
import '../features/explore/logic/listing_link.dart';
import '../features/listings/data/supabase_listing_repository.dart';
import 'auth_gate.dart';

/// Giữ đường dẫn bài đăng vừa nhận cho tới khi có màn hình xử lý được.
///
/// Đối tượng này sống suốt đời ứng dụng nên đường dẫn không mất khi người dùng
/// phải đăng nhập trước. Nhận nhiều đường dẫn thì chỉ giữ cái mới nhất.
class ListingLinkInbox extends ValueNotifier<Uri?> {
  ListingLinkInbox(Stream<Uri> links) : super(null) {
    _subscription = links
        .where((link) => link.host == kListingShareHost)
        .listen((link) => value = link, onError: (Object _) {});
  }

  late final StreamSubscription<Uri> _subscription;

  /// Lấy đường dẫn ra và xóa khỏi hộp chờ để không mở hai lần.
  Uri? take() {
    final link = value;
    value = null;
    return link;
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

/// Mở Chi tiết tin khi có đường dẫn trong [inbox].
///
/// Chỉ được dựng sau khi đã đăng nhập và kiểm tra quyền. Màn chi tiết nằm trên
/// các tab nên nút Quay lại đưa người dùng về Khám phá hoặc màn đang xem dở.
class ListingLinkListener extends StatefulWidget {
  const ListingLinkListener({
    super.key,
    required this.inbox,
    required this.child,
    this.canOpenListing = true,
    this.repository,
  });

  final ListingLinkInbox? inbox;

  /// `false` với quản trị viên vì vai trò này không có màn xem tin.
  final bool canOpenListing;

  /// Nguồn dữ liệu thay thế trong kiểm thử. Mặc định đọc từ Supabase.
  final ExploreRepository? repository;
  final Widget child;

  @override
  State<ListingLinkListener> createState() => _ListingLinkListenerState();
}

class _ListingLinkListenerState extends State<ListingLinkListener> {
  String? _openedListingId;
  Route<void>? _openedRoute;

  @override
  void initState() {
    super.initState();
    widget.inbox?.addListener(_handleLink);
    // Đường dẫn có thể đã đến trước khi đăng nhập xong.
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleLink());
  }

  @override
  void dispose() {
    widget.inbox?.removeListener(_handleLink);
    super.dispose();
  }

  void _handleLink() {
    if (!mounted || widget.inbox?.value == null) return;
    final listingId = parseListingLink(widget.inbox!.take()!);

    if (listingId == null) {
      _showMessage('Đường dẫn bài đăng không hợp lệ.');
    } else if (!widget.canOpenListing) {
      _showMessage('Hãy dùng tài khoản sinh viên để xem bài đăng này.');
    } else {
      _openListing(listingId);
    }
  }

  void _openListing(String listingId) {
    // Bấm lại đúng đường dẫn của tin đang xem thì giữ nguyên màn hình.
    if (_openedListingId == listingId && (_openedRoute?.isCurrent ?? false)) {
      return;
    }
    final userId = CurrentUser.idOf(context);
    final repository = widget.repository ?? _supabaseRepository(userId!);
    final route = MaterialPageRoute<void>(
      builder: (_) => ListingDetailScreen(
        listingId: listingId,
        repository: repository,
        currentUserId: userId,
      ),
    );
    _openedListingId = listingId;
    _openedRoute = route;
    Navigator.of(context).push(route);
  }

  ExploreRepository _supabaseRepository(String userId) {
    final client = Supabase.instance.client;
    return ListingExploreRepository(
      SupabaseListingRepository.forClient(client, ownerId: userId),
      client: client,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
