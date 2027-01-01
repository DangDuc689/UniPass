import '../models/chat_models.dart';

/// Câu gợi ý theo vai trò và loại tin (Issue #24).
///
/// `sellerId` luôn là chủ tin, kể cả với tin tìm mua. Trả về danh sách rỗng khi
/// [userId] không thuộc hội thoại.
List<String> chatSuggestionsFor(ChatConversation conversation, String? userId) {
  if (userId == null || userId.isEmpty) return const [];
  final isOwner = userId == conversation.sellerId;
  if (!isOwner && userId != conversation.buyerId) return const [];

  // Xét tin tìm mua trước vì ngân sách 0 không có nghĩa là cho tặng.
  if (conversation.listingPostType == ChatPostType.buy) {
    return isOwner
        ? const [
            'Mình vẫn cần bạn nhé',
            'Bạn để lại giá bao nhiêu?',
            'Bạn gửi mình xem ảnh được không?',
          ]
        : const ['Mình có món bạn cần', 'Bạn cần gấp không?'];
  }

  final isFree = conversation.listingPrice == 0;
  if (isOwner) {
    return [
      'Còn bạn nhé',
      isFree ? 'Bạn qua lấy lúc nào được?' : 'Giá cố định bạn ơi',
      'Hẹn ở cổng trường được không?',
    ];
  }
  return [
    'Món này còn không bạn?',
    isFree ? 'Mình qua lấy lúc nào được?' : 'Giá có bớt được không?',
    'Tình trạng thực tế thế nào?',
    'Mình xem trực tiếp ở đâu được?',
  ];
}

/// Nối [suggestion] vào cuối [draft], giữ nguyên toàn bộ chữ đã gõ.
String appendChatSuggestion(String draft, String suggestion) {
  final needsSpace = draft.isNotEmpty && draft.trimRight() == draft;
  return '$draft${needsSpace ? ' ' : ''}$suggestion';
}
