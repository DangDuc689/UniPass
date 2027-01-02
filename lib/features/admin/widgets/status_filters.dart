import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';

class StatusFilters<T> extends StatefulWidget {
  const StatusFilters({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  State<StatusFilters<T>> createState() => _StatusFiltersState<T>();
}

class _StatusFiltersState<T> extends State<StatusFilters<T>> {
  final _active = GlobalKey();

  // Khi mở từ Tổng quan, đưa bộ lọc đã chọn vào vùng nhìn thấy trên màn hẹp.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _active.currentContext;
      if (chip == null) return;
      Scrollable.of(chip).position
          .ensureVisible(chip.findRenderObject()!, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          for (final option in widget.options.entries)
            ChoiceChip(
              key: widget.selected == option.key ? _active : null,
              label: Text(option.value),
              selected: widget.selected == option.key,
              showCheckmark: false,
              selectedColor: mint,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: widget.selected == option.key
                    ? mint
                    : const Color(0xffdbe6e2),
              ),
              shape: const StadiumBorder(),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              labelStyle: TextStyle(
                color: widget.selected == option.key ? evergreen : muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => widget.onSelected(option.key),
            ),
        ],
      ),
    ),
  );
}
