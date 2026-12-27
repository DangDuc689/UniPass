import 'package:material_ui/material_ui.dart';

import 'data/category_repository.dart';
import 'models/category.dart';
import 'widgets/category_form_sheet.dart';
import 'widgets/category_theme.dart';

/// Nội dung tab Danh mục (Stitch 21), đặt trong khung quản trị của #8.
class CategoryAdminTab extends StatefulWidget {
  const CategoryAdminTab({super.key, required this.repository});
  final CategoryRepository repository;

  @override
  State<CategoryAdminTab> createState() => _CategoryAdminTabState();
}

class _CategoryAdminTabState extends State<CategoryAdminTab> {
  late Future<List<Category>> _categories = widget.repository
      .getAllCategories();
  bool _busy = false;

  void _reload() {
    final next = widget.repository.getAllCategories();
    setState(() {
      _categories = next;
    });
  }

  @override
  void didUpdateWidget(CategoryAdminTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _categories = widget.repository.getAllCategories();
    }
  }

  Future<void> _openForm([Category? category]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Theme(
        data: categoryTheme(),
        child: CategoryFormSheet(
          repository: widget.repository,
          category: category,
        ),
      ),
    );
    if (mounted && saved == true) _reload();
  }

  Future<void> _toggle(Category category) async {
    setState(() => _busy = true);
    try {
      await widget.repository.updateCategory(
        id: category.id,
        label: category.label,
        isHidden: !category.isHidden,
      );
      if (mounted) _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is CategoryException
                ? e.message
                : 'Không cập nhật được danh mục.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: categoryTheme(),
    child: Material(
      color: Colors.white,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Danh mục',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _busy ? null : () => _openForm(),
                  icon: const Icon(Icons.add_rounded, size: 21),
                  label: const Text('Thêm'),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Category>>(
              future: _categories,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Không tải được danh mục.'),
                        TextButton(
                          onPressed: _reload,
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  );
                }
                final items = snapshot.requireData;
                if (items.isEmpty) {
                  return const Center(child: Text('Chưa có danh mục'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFE4ECE9)),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _CategoryRow(
                      category: item,
                      onEdit: _busy ? null : () => _openForm(item),
                      onToggle: _busy ? null : () => _toggle(item),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.onEdit,
    required this.onToggle,
  });

  final Category category;
  final VoidCallback? onEdit;
  final VoidCallback? onToggle;

  static const _icons = {
    'textbooks': Icons.library_books_rounded,
    'electronics': Icons.headphones_rounded,
    'household': Icons.light_rounded,
    'study_supplies': Icons.draw_rounded,
    'fashion': Icons.checkroom_rounded,
    'vehicles': Icons.directions_bike_rounded,
    'other': Icons.backpack_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final hidden = category.isHidden;
    final accent = hidden ? muted : evergreen;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: hidden ? fieldColor : mint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              _icons[category.id] ?? Icons.category_rounded,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.label,
                  style: TextStyle(
                    color: hidden ? muted : ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      category.id,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: hidden ? fieldColor : mint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        hidden ? 'Đã ẩn' : 'Đang hiện',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sửa ${category.label}',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 22, color: muted),
          ),
          IconButton(
            tooltip: '${hidden ? 'Hiện' : 'Ẩn'} ${category.label}',
            onPressed: onToggle,
            icon: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 22,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
