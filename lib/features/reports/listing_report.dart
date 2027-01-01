import 'package:supabase_flutter/supabase_flutter.dart';

enum ReportReason {
  fraud('fraud', 'Lừa đảo'),
  prohibited('prohibited', 'Hàng cấm'),
  wrongCategory('wrong_category', 'Sai danh mục'),
  spam('spam', 'Spam'),
  inappropriate('inappropriate', 'Nội dung không phù hợp'),
  other('other', 'Khác');

  const ReportReason(this.code, this.label);
  final String code;
  final String label;

  static ReportReason fromCode(String code) =>
      values.firstWhere((value) => value.code == code);
}

typedef SubmitReport = Future<void> Function(
  String listingId,
  ReportReason reason,
  String? note,
);

class ReportException implements Exception {
  const ReportException(this.message);
  final String message;
}

class SupabaseReportRepository {
  const SupabaseReportRepository(this.client);
  final SupabaseClient client;

  Future<void> submit(
    String listingId,
    ReportReason reason,
    String? note,
  ) async {
    try {
      await client
          .rpc(
            'submit_listing_report',
            params: {
              'target_id': listingId,
              'report_reason': reason.code,
              'report_note': note,
            },
          )
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (error) {
      throw ReportException(switch (error.code) {
        '23505' => 'Bạn đã báo cáo tin này và đang chờ xử lý.',
        '42501' =>
          'Bạn không thể báo cáo tin này. Hãy kiểm tra lại tin và tài khoản.',
        _ => 'Không gửi được báo cáo. Vui lòng thử lại.',
      });
    }
  }
}
