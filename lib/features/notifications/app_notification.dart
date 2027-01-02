class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.content,
    this.listingId,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String content;
  final String? listingId;
  final bool isRead;
  final DateTime createdAt;

  AppNotification asRead() => AppNotification(
    id: id,
    type: type,
    content: content,
    listingId: listingId,
    isRead: true,
    createdAt: createdAt,
  );

  factory AppNotification.fromRow(Map<String, dynamic> row) => AppNotification(
    id: row['id'] as String,
    type: row['type'] as String,
    content: row['content'] as String,
    listingId: row['listing_id'] as String?,
    isRead: row['is_read'] as bool,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
  );
}
