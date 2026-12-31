import 'dart:typed_data';

import '../models/chat_models.dart';

/// Hợp đồng đọc/ghi hội thoại và tin nhắn thời gian thực (Issue #6).
abstract interface class ChatRepository {
  /// ID người dùng đang đăng nhập của repository này.
  String? get currentUserId;

  /// Danh sách hội thoại mà người dùng hiện tại tham gia, sắp theo tin mới nhất.
  Future<List<ChatConversation>> getConversations();

  /// Siêu dữ liệu một hội thoại cụ thể; trả `null` nếu không tồn tại hoặc không có quyền.
  Future<ChatConversation?> getConversationById(String conversationId);

  /// Mở lại hội thoại đã có theo cặp `(listingId, buyerId)` hoặc tạo mới nếu chưa tồn tại.
  Future<ChatConversation> openOrCreateConversation(ChatStartRequest request);

  /// Theo dõi danh sách hội thoại theo thời gian thực.
  Stream<List<ChatConversation>> watchConversations();

  /// Lấy toàn bộ tin nhắn theo đúng thứ tự thời gian tăng dần.
  Future<List<ChatMessage>> getMessages(String conversationId);

  /// Theo dõi tin nhắn của một hội thoại theo thời gian thực.
  Stream<List<ChatMessage>> watchMessages(String conversationId);

  /// Một tin nhắn có chữ, ảnh hoặc cả hai.
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String body,
    ChatImage? image,
  });

  Future<Uint8List> downloadChatImage(String path);

  /// Đánh dấu hội thoại đã đọc cho người dùng hiện tại để cập nhật badge.
  Future<void> markConversationRead(String conversationId);

  /// Theo dõi tập ID người dùng đang hoạt động (online) theo thời gian thực.
  Stream<Set<String>> watchOnlineUserIds();

  /// Cập nhật trạng thái hoạt động của chính người dùng hiện tại.
  Future<void> setPresenceOnline(bool online);

  /// Tải ảnh bìa món đồ từ bucket riêng `unipass-listings`.
  Future<Uint8List?> downloadListingCover(String path);

  /// Tải ảnh đại diện của đối phương từ bucket riêng `unipass-avatars`.
  Future<Uint8List?> downloadPartnerAvatar(String path);
}
