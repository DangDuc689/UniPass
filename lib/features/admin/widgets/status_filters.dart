import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';

class StatusFilters<T> extends StatelessWidget {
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
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          for (final option in options.entries)
            ChoiceChip(
              label: Text(option.value),
              selected: selected == option.key,
              showCheckmark: false,
              selectedColor: mint,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: selected == option.key ? mint : const Color(0xffdbe6e2),
              ),
              shape: const StadiumBorder(),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              labelStyle: TextStyle(
                color: selected == option.key ? evergreen : muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => onSelected(option.key),
            ),
        ],
      ),
    ),
  );
}
