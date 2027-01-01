import 'package:material_ui/material_ui.dart';

import 'chat_photo.dart';

/// Hàng câu gợi ý cuộn ngang phía trên ô nhập, hoặc nút Gợi ý khi thu gọn.
class ChatSuggestionsBar extends StatelessWidget {
  const ChatSuggestionsBar({
    super.key,
    required this.suggestions,
    required this.expanded,
    required this.onSelected,
    this.onToggle,
  });

  final List<String> suggestions;
  final bool expanded;

  /// `null` khi đang chọn ảnh hoặc đang gửi, các câu tạm không chạm được.
  final ValueChanged<String>? onSelected;

  /// `null` khi hội thoại chưa có tin, lúc đó hàng luôn mở.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final toggle = onToggle == null
        ? null
        : TextButton.icon(
            key: const Key('chat_suggestions_toggle'),
            onPressed: onToggle,
            style: TextButton.styleFrom(
              foregroundColor: chatBrandPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: Icon(
              expanded ? Icons.expand_more : Icons.lightbulb_outline,
              size: 18,
            ),
            label: Text(
              expanded ? 'Thu gọn' : 'Gợi ý',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          );

    if (!expanded) {
      return Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: Padding(padding: const EdgeInsets.only(left: 8), child: toggle),
      );
    }

    return Row(
      children: [
        if (toggle != null)
          Padding(padding: const EdgeInsets.only(left: 8), child: toggle),
        Expanded(
          child: SingleChildScrollView(
            key: const Key('chat_suggestions_list'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(left: toggle == null ? 16 : 4, right: 16),
            child: Row(
              spacing: 8,
              children: [
                for (final text in suggestions)
                  ActionChip(
                    key: ValueKey('chat_suggestion_$text'),
                    label: Text(text),
                    labelStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: chatBrandPrimary,
                    ),
                    backgroundColor: chatMintFill,
                    disabledColor: chatMintFill,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onPressed: onSelected == null
                        ? null
                        : () => onSelected!(text),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
