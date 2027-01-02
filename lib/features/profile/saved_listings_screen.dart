import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../explore/data/explore_repository.dart';
import '../explore/listing_detail_screen.dart';
import '../explore/logic/explore_formatters.dart';
import 'favorite_button.dart';
import 'saved_controller.dart';
import 'saved_service.dart';

class SavedListingsScreen extends StatelessWidget {
  const SavedListingsScreen({
    super.key,
    required this.controller,
    required this.repository,
  });
  final SavedController controller;
  final ExploreRepository repository;

  Future<void> _open(BuildContext context, SavedListing item) async {
    try {
      if (!await controller.canOpen(item.id)) return;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể kiểm tra tin. Vui lòng thử lại.'),
          ),
        );
      }
      return;
    }
    if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
    await controller.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ListingDetailScreen(
          listingId: item.id,
          repository: repository,
          currentUserId: controller.service.userId,
          saved: controller,
        ),
      ),
    );
    if (context.mounted) await controller.refresh();
  }

  Widget _row(BuildContext context, SavedListing item) {
    final available = item.canOpen;
    final date = DateFormat('dd/MM/yyyy').format(item.createdAt);
    return ListTile(
      enabled: available,
      title: Text(
        item.title ?? item.unavailableTitle ?? 'Đã lưu ngày $date',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        !available
            ? 'Không còn bán'
            : item.isGift
            ? 'Miễn phí'
            : formatVnd(item.price!),
      ),
      onTap: available ? () => _open(context, item) : null,
      trailing: FavoriteButton(controller: controller, listingId: item.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tin đã lưu')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (controller.failed) {
            return Center(
              child: TextButton.icon(
                onPressed: controller.refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Không thể tải tin đã lưu. Thử lại'),
              ),
            );
          }
          final items = controller.items.toList();
          return RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.isEmpty ? 1 : items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) => items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('Bạn chưa lưu tin nào.')),
                    )
                  : _row(context, items[index]),
            ),
          );
        },
      ),
    );
  }
}
