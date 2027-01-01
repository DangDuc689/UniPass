import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/chat/data/in_memory_chat_repository.dart';
import 'package:unipass/features/chat/data/supabase_chat_repository.dart';
import 'package:unipass/features/chat/logic/chat_suggestions.dart';
import 'package:unipass/features/chat/models/chat_models.dart';

void main() {
  ChatConversation conversation(ChatPostType type, int price) =>
      ChatConversation(
        id: 'c',
        listingId: 'l',
        buyerId: 'asker',
        sellerId: 'owner',
        createdAt: DateTime(2026, 12, 28),
        listingTitle: 'Máy tính Casio',
        listingPrice: price,
        listingPostType: type,
        partnerId: 'owner',
        partnerName: 'Minh Anh',
      );

  group('Bộ câu theo vai trò và loại tin', () {
    final cases = <(String, ChatPostType, int, String, List<String>)>[
      (
        'người hỏi tin bán',
        ChatPostType.sell,
        85000,
        'asker',
        [
          'Món này còn không bạn?',
          'Giá có bớt được không?',
          'Tình trạng thực tế thế nào?',
          'Mình xem trực tiếp ở đâu được?',
        ],
      ),
      (
        'chủ tin bán',
        ChatPostType.sell,
        85000,
        'owner',
        ['Còn bạn nhé', 'Giá cố định bạn ơi', 'Hẹn ở cổng trường được không?'],
      ),
      (
        'người hỏi tin cho tặng',
        ChatPostType.sell,
        0,
        'asker',
        [
          'Món này còn không bạn?',
          'Mình qua lấy lúc nào được?',
          'Tình trạng thực tế thế nào?',
          'Mình xem trực tiếp ở đâu được?',
        ],
      ),
      (
        'chủ tin cho tặng',
        ChatPostType.sell,
        0,
        'owner',
        [
          'Còn bạn nhé',
          'Bạn qua lấy lúc nào được?',
          'Hẹn ở cổng trường được không?',
        ],
      ),
      for (final budget in [350000, 0]) ...[
        (
          'người hỏi tin tìm mua giá $budget',
          ChatPostType.buy,
          budget,
          'asker',
          ['Mình có món bạn cần', 'Bạn cần gấp không?'],
        ),
        (
          'chủ tin tìm mua giá $budget',
          ChatPostType.buy,
          budget,
          'owner',
          [
            'Mình vẫn cần bạn nhé',
            'Bạn để lại giá bao nhiêu?',
            'Bạn gửi mình xem ảnh được không?',
          ],
        ),
      ],
    ];
    for (final (name, type, price, user, expected) in cases) {
      test(name, () {
        expect(chatSuggestionsFor(conversation(type, price), user), expected);
      });
    }

    test('chưa đăng nhập, ID rỗng hoặc ngoài hội thoại thì không có câu', () {
      for (final user in [null, '', 'outsider']) {
        expect(
          chatSuggestionsFor(conversation(ChatPostType.sell, 1), user),
          isEmpty,
        );
      }
    });
  });

  test('Nối câu vào cuối bản nháp, chỉ thêm khoảng trắng khi cần', () {
    expect(appendChatSuggestion('', 'Còn không?'), 'Còn không?');
    expect(appendChatSuggestion('Chào!', 'Còn không?'), 'Chào! Còn không?');
    expect(appendChatSuggestion('Chào! ', 'Còn không?'), 'Chào! Còn không?');
    expect(appendChatSuggestion('Chào!\n', 'Còn không?'), 'Chào!\nCòn không?');
    expect(appendChatSuggestion(' ', 'Còn không?'), ' Còn không?');
  });

  const request = ChatStartRequest(
    listingId: 'l',
    sellerId: 'owner',
    listingTitle: 'Cần mua máy tính Casio',
    listingPrice: 0,
    listingPostType: ChatPostType.buy,
    sellerName: 'Minh Anh',
  );

  test('Tin mẫu tạo từ yêu cầu mở chat giữ đúng loại tìm mua', () async {
    final store = InMemoryChatStore();
    addTearDown(store.dispose);
    final opened = await InMemoryChatRepository(
      store: store,
      currentUserId: 'asker',
    ).openOrCreateConversation(request);
    expect(opened.listingPostType, ChatPostType.buy);
  });

  test(
    'Supabase ưu tiên loại tin từ RPC, thiếu thì dùng yêu cầu mở chat',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var rpcRows = <Map<String, dynamic>>[];
      server.listen((incoming) async {
        await incoming.drain<void>();
        final isRpc = incoming.uri.path.endsWith(
          '/rpc/chat_conversation_by_id',
        );
        incoming.response
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(
              isRpc
                  ? rpcRows
                  : [
                      {'id': 'c'},
                    ],
            ),
          );
        await incoming.response.close();
      });
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      final repo = SupabaseChatRepository(client, userId: 'asker');

      final fallback = await repo.openOrCreateConversation(request);
      expect(fallback.id, 'c');
      expect(fallback.listingPostType, ChatPostType.buy);

      rpcRows = [
        {'id': 'c', 'listing_post_type': 'sell', 'listing_price': 5000},
      ];
      final real = await repo.openOrCreateConversation(request);
      expect(real.listingPostType, ChatPostType.sell);
      expect(real.listingPrice, 5000);
    },
  );
}
