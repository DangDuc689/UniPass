import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../explore/data/explore_repository.dart';
import '../explore/listing_detail_screen.dart';
import '../profile/saved_controller.dart';
import 'app_notification.dart';
import 'notification_controller.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({
    super.key,
    required this.controller,
    required this.repository,
    required this.onMyListings,
    this.saved,
  });

  final NotificationController controller;
  final ExploreRepository repository;
  final VoidCallback onMyListings;
  final SavedController? saved;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  NotificationController get controller => widget.controller;
  bool _opening = false;

  bool get _active =>
      mounted &&
      !controller.isDisposed &&
      ModalRoute.isCurrentOf(context) == true;

  void _message(String text) {
    if (!_active) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(AppNotification item) async {
    if (_opening || controller.isMarking) return;
    _opening = true;
    try {
      if (!item.isRead && !await controller.markAsRead(item.id)) {
        _message('Không thể đánh dấu đã đọc. Vui lòng thử lại.');
        return;
      }
      if (!mounted || !_active) return;
      if (item.type == 'hidden' || item.type == 'restored') {
        widget.onMyListings();
        Navigator.pop(context);
        return;
      }

      // Trạng thái tin có thể thay đổi sau khi thông báo được tạo.
      final id = item.listingId;
      final listing = id == null
          ? null
          : await widget.repository.getListingById(id);
      if (!mounted || !_active) return;
      if (listing == null || !listing.isPubliclyActive) {
        _message('Tin này không còn công khai.');
        return;
      }
      await controller.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ListingDetailScreen(
            listingId: listing.id,
            initialListing: listing,
            saved: widget.saved,
            repository: widget.repository,
            currentUserId: controller.service.userId,
          ),
        ),
      );
    } catch (_) {
      _message('Không thể mở tin. Vui lòng thử lại.');
    } finally {
      _opening = false;
    }
  }

  String _time(DateTime createdAt) {
    final local = createdAt.toLocal();
    final age = DateTime.now().difference(local);
    if (age.inMinutes < 1) return 'Vừa xong';
    if (age.inHours < 1) return '${age.inMinutes} phút trước';
    if (age.inDays < 1) return '${age.inHours} giờ trước';
    return DateFormat('dd/MM/yyyy HH:mm').format(local);
  }

  Widget _row(AppNotification item) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey(item.id),
      tileColor: item.isRead
          ? null
          : colors.primaryContainer.withValues(alpha: 0.28),
      leading: Icon(switch (item.type) {
        'match' => Icons.compare_arrows,
        'price_drop' => Icons.trending_down,
        'sold' => Icons.sell_outlined,
        'hidden' => Icons.visibility_off_outlined,
        'restored' => Icons.visibility_outlined,
        _ => Icons.flag_outlined,
      }),
      title: Text(
        item.content,
        style: TextStyle(
          fontWeight: item.isRead ? FontWeight.normal : FontWeight.w600,
        ),
      ),
      subtitle: Text(_time(item.createdAt)),
      trailing: item.isRead
          ? null
          : Icon(
              Icons.circle,
              size: 10,
              color: colors.primary,
              semanticLabel: 'Chưa đọc',
            ),
      onTap: () => _open(item),
    );
  }

  Widget _footer() {
    if (controller.isLoadingMore ||
        (controller.isLoading && controller.items.isEmpty)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.error != null) {
      return Column(
        children: [
          Text(controller.error!, textAlign: TextAlign.center),
          TextButton(
            onPressed: controller.refresh,
            child: const Text('Thử lại'),
          ),
        ],
      );
    }
    if (controller.items.isEmpty) {
      return const Center(child: Text('Bạn chưa có thông báo nào.'));
    }
    if (controller.hasMore) {
      return TextButton(
        onPressed: controller.loadMore,
        child: const Text('Tải thêm'),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thông báo')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: controller,
        builder: (_, _) => Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: controller.unreadCount == 0 || controller.isMarking
                    ? null
                    : () async {
                        if (!await controller.markAllAsRead()) {
                          _message(
                            'Không thể đánh dấu tất cả. Vui lòng thử lại.',
                          );
                        }
                      },
                child: const Text('Đánh dấu tất cả đã đọc'),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: controller.refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: controller.items.length + 1,
                  itemBuilder: (_, index) => index < controller.items.length
                      ? _row(controller.items[index])
                      : Padding(
                          padding: const EdgeInsets.all(24),
                          child: _footer(),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
