import 'package:material_ui/material_ui.dart';

import 'saved_service.dart';

class PersonalStats extends StatefulWidget {
  const PersonalStats({super.key, required this.service});
  final SavedService service;

  @override
  State<PersonalStats> createState() => _PersonalStatsState();
}

class _PersonalStatsState extends State<PersonalStats> {
  late Future<Map<String, dynamic>> _request = widget.service.stats();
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
        FutureBuilder<Map<String, dynamic>>(
          future: _request,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: () =>
                    setState(() => _request = widget.service.stats()),
                icon: const Icon(Icons.refresh),
                label: const Text('Không thể tải thống kê. Thử lại'),
              );
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final data = snapshot.requireData;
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
