/// Ngoại lệ chung cho các thao tác trò chuyện.
class ChatException implements Exception {
  const ChatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Ngoại lệ khi người dùng không có quyền đọc hoặc gửi trong hội thoại.
class ChatPermissionException extends ChatException {
  const ChatPermissionException([
    super.message = 'Bạn không có quyền truy cập cuộc trò chuyện này.',
  ]);
}

/// Trạng thái bán của bài đăng gắn với hội thoại.
enum ChatSaleStatus {
  active('active', 'Đang bán'),
  reserved('reserved', 'Đã giữ chỗ'),
  sold('sold', 'Đã bán'),
  removed('removed', 'Đã gỡ');

  const ChatSaleStatus(this.code, this.label);

  final String code;
  final String label;

  static ChatSaleStatus fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ChatSaleStatus.active;
  }
}

/// Loại tin gắn với hội thoại (đăng bán hoặc tìm mua).
enum ChatPostType {
  sell('sell', 'Đăng bán'),
  buy('buy', 'Tìm mua');

  const ChatPostType(this.code, this.label);

  final String code;
  final String label;

  static ChatPostType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ChatPostType.sell;
  }
}

/// Thông tin một cuộc trò chuyện kèm siêu dữ liệu món đồ, đối phương và tin cuối.
class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.sellerId,
    required this.createdAt,
    required this.listingTitle,
    required this.listingPrice,
    this.listingPostType = ChatPostType.sell,
    this.listingSaleStatus = ChatSaleStatus.active,
    this.listingIsHidden = false,
    this.listingCoverPath,
    required this.partnerId,
    required this.partnerName,
    this.partnerSchool,
    this.partnerAvatarPath,
    this.lastMessageBody,
    this.lastMessageSenderId,
    this.lastMessageAt,
    this.unreadCount = 0,
  });

  final String id;
  final String listingId;
  final String buyerId;
  final String sellerId;
  final DateTime createdAt;

  final String listingTitle;
  final int listingPrice;
  final ChatPostType listingPostType;
  final ChatSaleStatus listingSaleStatus;
  final bool listingIsHidden;
  final String? listingCoverPath;

  final String partnerId;
  final String partnerName;
  final String? partnerSchool;
  final String? partnerAvatarPath;

  final String? lastMessageBody;
  final String? lastMessageSenderId;
  final DateTime? lastMessageAt;
  final int unreadCount;

  bool get hasUnread => unreadCount > 0;
  bool get isSold => listingSaleStatus == ChatSaleStatus.sold;
  bool get isReserved => listingSaleStatus == ChatSaleStatus.reserved;
  bool get isRemoved => listingSaleStatus == ChatSaleStatus.removed;

  /// Thời điểm hoạt động mới nhất dùng để sắp xếp danh sách hội thoại.
  DateTime get activityAt => lastMessageAt ?? createdAt;

  /// Tên người bán để hiển thị trong dòng thông báo hệ thống khi tin đã bán.
  String sellerDisplayNameFor(String? currentUserId) {
    if (currentUserId != null && sellerId == currentUserId) {
      return 'Bạn';
    }
    final name = partnerName.trim();
    return name.isEmpty ? 'Người bán' : name;
  }

  bool hasParticipant(String userId) => buyerId == userId || sellerId == userId;

  ChatConversation copyWith({
    String? id,
    String? listingId,
    String? buyerId,
    String? sellerId,
    DateTime? createdAt,
    String? listingTitle,
    int? listingPrice,
    ChatPostType? listingPostType,
    ChatSaleStatus? listingSaleStatus,
    bool? listingIsHidden,
    String? listingCoverPath,
    String? partnerId,
    String? partnerName,
    String? partnerSchool,
    String? partnerAvatarPath,
    String? lastMessageBody,
    String? lastMessageSenderId,
    DateTime? lastMessageAt,
    int? unreadCount,
  }) {
    return ChatConversation(
      id: id ?? this.id,
      listingId: listingId ?? this.listingId,
      buyerId: buyerId ?? this.buyerId,
      sellerId: sellerId ?? this.sellerId,
      createdAt: createdAt ?? this.createdAt,
      listingTitle: listingTitle ?? this.listingTitle,
      listingPrice: listingPrice ?? this.listingPrice,
      listingPostType: listingPostType ?? this.listingPostType,
      listingSaleStatus: listingSaleStatus ?? this.listingSaleStatus,
      listingIsHidden: listingIsHidden ?? this.listingIsHidden,
      listingCoverPath: listingCoverPath ?? this.listingCoverPath,
      partnerId: partnerId ?? this.partnerId,
      partnerName: partnerName ?? this.partnerName,
      partnerSchool: partnerSchool ?? this.partnerSchool,
      partnerAvatarPath: partnerAvatarPath ?? this.partnerAvatarPath,
      lastMessageBody: lastMessageBody ?? this.lastMessageBody,
      lastMessageSenderId: lastMessageSenderId ?? this.lastMessageSenderId,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  factory ChatConversation.fromMap(Map<String, dynamic> map) {
    final rawPrice = map['listing_price'];
    final parsedPrice = switch (rawPrice) {
      num value => value.toInt(),
      String text => int.tryParse(text) ?? 0,
      _ => 0,
    };

    final rawLastAt = map['last_message_at']?.toString();
    final rawUnread = map['unread_count'];
    final parsedUnread = switch (rawUnread) {
      num value => value.toInt(),
      String text => int.tryParse(text) ?? 0,
      _ => 0,
    };
    return ChatConversation(
      id: (map['id'] ?? '').toString(),
      listingId: (map['listing_id'] ?? '').toString(),
      buyerId: (map['buyer_id'] ?? '').toString(),
      sellerId: (map['seller_id'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((map['created_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      listingTitle: (map['listing_title'] ?? '').toString(),
      listingPrice: parsedPrice,
      listingPostType: ChatPostType.fromCode(
        map['listing_post_type']?.toString(),
      ),
      listingSaleStatus: ChatSaleStatus.fromCode(
        map['listing_sale_status']?.toString(),
      ),
      listingIsHidden: map['listing_is_hidden'] == true,
      listingCoverPath: map['listing_cover_path']?.toString(),
      partnerId: (map['partner_id'] ?? '').toString(),
      partnerName: (map['partner_name'] ?? 'Sinh viên').toString(),
      partnerSchool: map['partner_school']?.toString(),
      partnerAvatarPath: map['partner_avatar_path']?.toString(),
      lastMessageBody: map['last_message_body']?.toString(),
      lastMessageSenderId: map['last_message_sender_id']?.toString(),
      lastMessageAt: rawLastAt == null || rawLastAt.isEmpty
          ? null
          : DateTime.tryParse(rawLastAt)?.toLocal(),
      unreadCount: parsedUnread < 0 ? 0 : parsedUnread,
    );
  }
}

/// Một tin nhắn văn bản trong cuộc trò chuyện 1-1.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: (map['id'] ?? '').toString(),
      conversationId: (map['conversation_id'] ?? '').toString(),
      senderId: (map['sender_id'] ?? '').toString(),
      body: (map['body'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((map['created_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ChatMessage &&
        other.id == id &&
        other.conversationId == conversationId &&
        other.senderId == senderId &&
        other.body == body &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, conversationId, senderId, body, createdAt);
}

/// Dữ liệu đầu vào khi mở hoặc tìm lại hội thoại từ trang Chi tiết tin.
class ChatStartRequest {
  const ChatStartRequest({
    required this.listingId,
    required this.sellerId,
    required this.listingTitle,
    required this.listingPrice,
    this.listingCoverPath,
    required this.sellerName,
    this.sellerSchool,
  });

  final String listingId;
  final String sellerId;
  final String listingTitle;
  final int listingPrice;
  final String? listingCoverPath;
  final String sellerName;
  final String? sellerSchool;
}
