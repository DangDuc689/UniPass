import 'package:material_ui/material_ui.dart';

class PersonalStats extends StatelessWidget {
  const PersonalStats({
    super.key,
    required this.request,
    required this.onRetry,
  });
  final Future<Map<String, dynamic>?> request;
  final VoidCallback onRetry;
  static const _labels = {
    'active_count': 'Đang bán',
    'reserved_count': 'Đã giữ chỗ',
    'sold_count': 'Đã bán',
    'gifted_count': 'Đã cho tặng',
    'total_views': 'Tổng lượt xem',
    'saved_count': 'Lượt người khác lưu tin',
    'conversation_count': 'Hội thoại',
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Thống kê cá nhân',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        FutureBuilder<Map<String, dynamic>?>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done &&
                !snapshot.hasData) {
              return const LinearProgressIndicator();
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
                for (final entry in _labels.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(child: Text(entry.value)),
                        Text(
                          data[entry.key]?.toString() ?? '—',
                          style: const TextStyle(
                            color: Color(0xff005142),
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
      ],
    ),
  );
}
