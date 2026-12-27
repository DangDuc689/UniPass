import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';
import '../data/admin_repository.dart';
import 'entry_photo.dart';

/// Danh sách tin và tài khoản theo màn Stitch 19, 20.
class ModerationTab extends StatefulWidget {
  const ModerationTab({
    super.key,
    required this.repository,
    required this.accounts,
  });
  final AdminRepository repository;
  final bool accounts;

  @override
  State<ModerationTab> createState() => _ModerationTabState();
}

class _ModerationTabState extends State<ModerationTab> {
  final _search = TextEditingController();
  int _filter = 0;
  bool _saving = false;
  late Future<List<AdminEntry>> _items = _fetch();

  Future<List<AdminEntry>> _fetch() => widget.accounts
      ? widget.repository.getAccounts()
      : widget.repository.getListings();

  @override
  void didUpdateWidget(ModerationTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.accounts != widget.accounts) {
      _items = _fetch();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final next = _fetch();
    setState(() {
      _items = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder hiển thị lỗi và cho phép thử lại.
    }
  }

  bool _matches(AdminEntry item) {
    final query = _search.text.trim().toLowerCase();
    final flagged = switch (item) {
      AdminAccount() => item.isLocked,
      AdminListing() => item.isHidden,
    };
    if (_filter != 0 && flagged != (_filter == 2)) return false;
    return item.name.toLowerCase().contains(query) ||
        (item is AdminAccount && item.email.toLowerCase().contains(query));
  }

  Future<bool?> _confirm(AdminEntry item) {
    final hide = item is AdminListing;
    final danger = Theme.of(context).colorScheme.error;
    return showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        icon: Icon(
          hide ? Icons.visibility_off_outlined : Icons.lock_outline_rounded,
          color: danger,
        ),
        title: Text(
          hide ? 'Ẩn tin đăng?' : 'Khóa tài khoản?',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                EntryPhoto(entry: item, repository: widget.repository),
                const SizedBox(width: 12),
                Expanded(child: _identity(item)),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              hide
                  ? 'Sinh viên sẽ không còn thấy tin này trong Khám phá. Trạng thái bán vẫn được giữ nguyên.'
                  : 'Sinh viên này sẽ không thể đăng tin hoặc gửi tin nhắn cho đến khi được mở khóa.',
              style: const TextStyle(fontSize: 14, height: 1.5, color: muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: danger,
              minimumSize: const Size(92, 44),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(hide ? 'Ẩn tin' : 'Khóa'),
          ),
        ],
      ),
    );
  }

  Future<void> _change(AdminEntry item) async {
    if (_saving) return;
    final destructive = switch (item) {
      AdminListing() => !item.isHidden,
      AdminAccount() => !item.isLocked,
    };
    if (destructive && await _confirm(item) != true) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      switch (item) {
        case AdminListing():
          await widget.repository.setHidden(item.id, !item.isHidden);
        case AdminAccount():
          await widget.repository.setLocked(item.id, !item.isLocked);
      }
      if (mounted) await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cập nhật thất bại. Hãy kiểm tra kết nối và quyền quản trị.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _identity(AdminEntry item) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        item.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: ink,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        switch (item) {
          AdminListing() => item.ownerName,
          AdminAccount() => item.email,
        },
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: muted),
      ),
    ],
  );

  Widget _row(AdminEntry item) {
    final (action, icon, destructive) = switch (item) {
      AdminListing() =>
        item.isHidden
            ? ('Hiện lại', Icons.visibility_outlined, false)
            : ('Ẩn tin', Icons.visibility_off_outlined, true),
      AdminAccount() =>
        item.isLocked
            ? ('Mở khóa', Icons.lock_open_rounded, false)
            : ('Khóa', Icons.lock_outline_rounded, true),
    };
    final details = Row(
      children: [
        EntryPhoto(entry: item, repository: widget.repository),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _identity(item),
              const SizedBox(height: 5),
              if (item is AdminAccount)
                Text(
                  item.isLocked ? 'Đã khóa' : 'Đang hoạt động',
                  style: TextStyle(
                    color: item.isLocked ? muted : evergreen,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                )
              else if (item is AdminListing)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.saleLabel,
                      style: const TextStyle(fontSize: 12, color: ink),
                    ),
                    if (item.isHidden)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 7,
                        ),
                        decoration: BoxDecoration(
                          color: fieldColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Đã ẩn',
                          style: TextStyle(
                            fontSize: 11,
                            color: muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
    final button = OutlinedButton.icon(
      key: ValueKey('action-${item.id}'),
      onPressed: _saving ? null : () => _change(item),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: const BorderSide(color: Color(0xffc8d7d2)),
        foregroundColor: destructive
            ? Theme.of(context).colorScheme.error
            : evergreen,
      ),
      icon: Icon(icon, size: 17),
      label: Text(
        action,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    );
    return Padding(
      key: ValueKey(item.id),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth < 320 ||
              MediaQuery.textScalerOf(context).scale(14) > 17) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [details, const SizedBox(height: 8), button],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 8),
              button,
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.accounts
        ? ['Tất cả', 'Đang hoạt động', 'Đã khóa']
        : ['Tất cả', 'Đang hiện', 'Đã ẩn'];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: widget.accounts
                  ? 'Tìm tên hoặc email'
                  : 'Tìm theo tiêu đề',
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xóa tìm kiếm',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              spacing: 8,
              children: [
                for (var i = 0; i < labels.length; i++)
                  ChoiceChip(
                    label: Text(labels[i]),
                    selected: _filter == i,
                    showCheckmark: false,
                    selectedColor: mint,
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: _filter == i ? mint : const Color(0xffdbe6e2),
                    ),
                    shape: const StadiumBorder(),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    labelStyle: TextStyle(
                      color: _filter == i ? evergreen : muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _filter = i),
                  ),
              ],
            ),
          ),
        ),
        if (_saving) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: FutureBuilder<List<AdminEntry>>(
            future: _items,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.accounts
                            ? 'Không tải được tài khoản.'
                            : 'Không tải được tin đăng.',
                      ),
                      TextButton(
                        onPressed: _reload,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                );
              }
              final entries = snapshot.requireData.where(_matches).toList();
              return RefreshIndicator(
                onRefresh: _reload,
                child: ListView.separated(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: entries.isEmpty ? 1 : entries.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xffe4ece9)),
                  itemBuilder: (context, i) => entries.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 56),
                          child: Center(
                            child: Text('Không có kết quả phù hợp.'),
                          ),
                        )
                      : _row(entries[i]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
