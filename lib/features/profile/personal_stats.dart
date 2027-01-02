import 'package:material_ui/material_ui.dart';

import 'profile_avatar.dart';

class PersonalStats extends StatelessWidget {
  const PersonalStats({
    super.key,
    required this.request,
    required this.onRetry,
  });
  final Future<Map<String, dynamic>?> request;
  final VoidCallback onRetry;

  static const _metrics = [
    ('active_count', 'Đang bán', Icons.inventory_2_outlined),
    ('reserved_count', 'Đã giữ chỗ', Icons.schedule_outlined),
    ('sold_count', 'Đã bán', Icons.shopping_cart_outlined),
    ('gifted_count', 'Đã cho tặng', Icons.card_giftcard),
    ('total_views', 'Lượt xem', Icons.visibility_outlined),
    ('saved_count', 'Lượt lưu', Icons.bookmark_outline),
  ];
  static const _line = BorderSide(color: Color(0xffdce8e5));

  Widget _metric(Map<String, dynamic> data, int index) {
    final (key, label, icon) = _metrics[index];
    final value = data[key]?.toString() ?? '—';
    final cell = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Column(
        children: [
          Icon(icon, size: 22, color: teal),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: ink,
              ),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xff46534f)),
          ),
        ],
      ),
    );
    return key == 'saved_count'
        ? Tooltip(message: 'Lượt người khác lưu tin của bạn', child: cell)
        : cell;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
    child: FutureBuilder<Map<String, dynamic>?>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Không thể tải thống kê. Thử lại'),
          );
        }
        return Column(
          children: [
            Table(
              border: const TableBorder(
                verticalInside: _line,
                horizontalInside: _line,
                bottom: _line,
              ),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                for (final start in [0, 3])
                  TableRow(
                    children: [
                      for (int i = start; i < start + 3; i++) _metric(data, i),
                    ],
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_outline, size: 20, color: teal),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Hội thoại',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    data['conversation_count']?.toString() ?? '—',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
