import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../categories/widgets/category_theme.dart';
import 'listing_report.dart';

/// Nút ở hàng thao tác trên ảnh Chi tiết tin (Stitch 04, #19).
class ReportButton extends StatelessWidget {
  const ReportButton({super.key, required this.listingId, this.submit});
  final String listingId;
  final SubmitReport? submit;

  Future<void> _open(BuildContext context) async {
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Theme(
        data: categoryTheme(),
        child: _ReportDialog(listingId: listingId, submit: submit),
      ),
    );
    if (context.mounted && sent == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi báo cáo cho quản trị viên.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.92),
    shape: const CircleBorder(),
    elevation: 2,
    child: IconButton(
      tooltip: 'Báo cáo tin',
      onPressed: () => _open(context),
      icon: const Icon(Icons.flag_outlined, color: ink),
    ),
  );
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.listingId, required this.submit});
  final String listingId;
  final SubmitReport? submit;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();
  ReportReason? _reason;
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (_sending || reason == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final submit =
          widget.submit ??
          SupabaseReportRepository(Supabase.instance.client).submit;
      final note = _note.text.trim();
      await submit(widget.listingId, reason, note.isEmpty ? null : note);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error is ReportException
            ? error.message
            : 'Không gửi được báo cáo. Hãy kiểm tra kết nối và thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: AlertDialog(
      backgroundColor: Colors.white,
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text(
        'Báo cáo tin',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Chọn lý do báo cáo',
            style: TextStyle(color: muted, fontSize: 14),
          ),
          RadioGroup<ReportReason>(
            groupValue: _reason,
            onChanged: (reason) => setState(() => _reason = reason),
            child: Column(
              children: [
                for (final reason in ReportReason.values)
                  RadioListTile<ReportReason>(
                    value: reason,
                    enabled: !_sending,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      reason.label,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            enabled: !_sending,
            maxLength: 500,
            maxLines: 3,
            minLines: 2,
            decoration: const InputDecoration(hintText: 'Ghi chú (tùy chọn)'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _sending || _reason == null ? null : _send,
          child: Text(_sending ? 'Đang gửi…' : 'Gửi báo cáo'),
        ),
      ],
    ),
  );
}
