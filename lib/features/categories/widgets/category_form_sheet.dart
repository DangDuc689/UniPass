import 'package:material_ui/material_ui.dart';

import '../data/category_repository.dart';
import '../models/category.dart';
import 'category_theme.dart';

/// Màn 22 và 27 trên Stitch dùng chung biểu mẫu.
class CategoryFormSheet extends StatefulWidget {
  const CategoryFormSheet({super.key, required this.repository, this.category});

  final CategoryRepository repository;
  final Category? category;

  @override
  State<CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<CategoryFormSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.label);
  late final _code = TextEditingController(text: widget.category?.id);
  late bool _visible = !(widget.category?.isHidden ?? false);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final current = widget.category;
      if (current == null) {
        await widget.repository.addCategory(
          Category(
            id: _code.text.trim(),
            label: _name.text.trim(),
            isHidden: !_visible,
          ),
        );
      } else {
        await widget.repository.updateCategory(
          id: current.id,
          label: _name.text.trim(),
          isHidden: !_visible,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is CategoryException
            ? e.message
            : 'Lưu thất bại. Hãy thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.category != null;
    const labelStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCCD8D4),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  editing ? 'Sửa danh mục' : 'Thêm danh mục',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 22),
                const Text('Tên danh mục', style: labelStyle),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _name,
                  enabled: !_saving,
                  validator: Category.validateLabel,
                  textInputAction: editing
                      ? TextInputAction.done
                      : TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'Ví dụ: Thể thao',
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Mã danh mục', style: labelStyle),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _code,
                  enabled: !_saving,
                  readOnly: editing,
                  autocorrect: false,
                  validator: Category.validateId,
                  style: TextStyle(color: editing ? muted : ink),
                  decoration: InputDecoration(
                    suffixIcon: editing
                        ? const Icon(Icons.lock_outline_rounded, size: 20)
                        : null,
                    hintText: 'Ví dụ: thethao',
                    errorMaxLines: 3,
                    helperMaxLines: 2,
                    helperText: editing
                        ? null
                        : 'Mã không thể thay đổi sau khi tạo.',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Hiển thị danh mục', style: labelStyle),
                    ),
                    Switch(
                      value: _visible,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _visible = value),
                    ),
                  ],
                ),
                if (editing || !_visible)
                  const Text(
                    'Khi ẩn, danh mục sẽ không xuất hiện trong bộ lọc và khi đăng tin mới.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Hủy'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                        ),
                        onPressed: _saving ? null : _submit,
                        child: _saving
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                editing ? 'Lưu thay đổi' : 'Thêm danh mục',
                                textAlign: TextAlign.center,
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
