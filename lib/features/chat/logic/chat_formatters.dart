import '../../explore/logic/explore_formatters.dart';
import '../models/chat_models.dart';

/// Định dạng giá tiền Việt dùng lại từ màn Khám phá; tin bán giá 0 hiện "Miễn phí".
String formatChatPrice(
  int amount, {
  ChatPostType postType = ChatPostType.sell,
}) {
  if (postType == ChatPostType.sell && amount == 0) {
    return 'Miễn phí';
  }
  return formatVnd(amount);
}

/// Kiểm tra hai thời điểm có nằm trong cùng một ngày theo giờ địa phương.
bool isSameCalendarDay(DateTime a, DateTime b) {
  final la = a.toLocal();
  final lb = b.toLocal();
  return la.year == lb.year && la.month == lb.month && la.day == lb.day;
}

/// Định dạng giờ ngắn dạng `14:32`.
String formatMessageClock(DateTime dateTime) {
  final local = dateTime.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Định dạng thời gian hiển thị bên phải mỗi dòng hội thoại trong tab Tin nhắn.
String formatConversationTime(DateTime dateTime, {DateTime? now}) {
  final local = dateTime.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final today = DateTime(current.year, current.month, current.day);
  final targetDay = DateTime(local.year, local.month, local.day);
  final dayDiff = today.difference(targetDay).inDays;

  if (dayDiff == 0) {
    return formatMessageClock(local);
  }
  if (dayDiff == 1) {
    return 'Hôm qua';
  }
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  if (local.year != current.year) {
    return '$day/$month/${local.year}';
  }
  return '$day/$month';
}

/// Định dạng nhãn mốc thời gian phân nhóm trong màn Trò chuyện (`Hôm nay, 14:25`).
String formatMessageDayHeader(DateTime dateTime, {DateTime? now}) {
  final local = dateTime.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final today = DateTime(current.year, current.month, current.day);
  final targetDay = DateTime(local.year, local.month, local.day);
  final dayDiff = today.difference(targetDay).inDays;
  final clock = formatMessageClock(local);

  if (dayDiff == 0) {
    return 'Hôm nay, $clock';
  }
  if (dayDiff == 1) {
    return 'Hôm qua, $clock';
  }
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  if (local.year != current.year) {
    return '$day/$month/${local.year}, $clock';
  }
  return '$day/$month, $clock';
}
