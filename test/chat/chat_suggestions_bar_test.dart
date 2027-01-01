import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/chat/conversation_screen.dart';
import 'package:unipass/features/chat/data/chat_repository.dart';
import 'package:unipass/features/chat/data/in_memory_chat_repository.dart';
import 'package:unipass/features/chat/inbox_screen.dart';
import 'package:unipass/features/chat/models/chat_models.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

/// Phiên có thể giữ hoặc làm lỗi từng bước để kiểm tra trạng thái trung gian.
class _ControlledRepository extends InMemoryChatRepository {
  _ControlledRepository({required super.store, required super.currentUserId});

  Completer<void>? sendGate;
  ChatException? sendError;
  Stream<List<ChatMessage>>? messages;
  Stream<List<ChatConversation>>? conversations;

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) =>
      messages ?? super.watchMessages(conversationId);

  @override
  Stream<List<ChatConversation>> watchConversations() =>
      conversations ?? super.watchConversations();

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String body,
    ChatImage? image,
  }) async {
    await sendGate?.future;
    if (sendError case final error?) throw error;
    return super.sendMessage(
      conversationId: conversationId,
      body: body,
      image: image,
    );
  }
}

void main() {
  final now = DateTime(2026, 12, 28, 14, 30);
  final photo = ChatImage(
    File('assets/explore/calculus.jpg').readAsBytesSync(),
  );
  const askSell = 'Món này còn không bạn?';
  const askLast = 'Mình xem trực tiếp ở đâu được?';

  late InMemoryChatStore store;
  late _ControlledRepository buyer;
  late _ControlledRepository seller;

  // Phông thật để đo bố cục, phông mặc định của test rộng gần gấp đôi.
  setUpAll(() async {
    final loader = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/BeVietnamPro-$weight.ttf'));
    }
    await loader.load();
  });

  setUp(() {
    var tick = 0;
    store = InMemoryChatStore(
      clock: () => now.add(Duration(seconds: tick++)),
      users: const {
        'seller': InMemoryChatUser(id: 'seller', displayName: 'Minh Anh'),
        'buyer': InMemoryChatUser(id: 'buyer', displayName: 'Hoàng Nam'),
        'outsider': InMemoryChatUser(id: 'outsider', displayName: 'Người lạ'),
      },
      listings: const {
        'sell': InMemoryChatListing(
          id: 'sell',
          title: 'Giáo trình',
          price: 85000,
          ownerId: 'seller',
        ),
        'free': InMemoryChatListing(
          id: 'free',
          title: 'Kệ sách',
          price: 0,
          ownerId: 'seller',
        ),
        'buy': InMemoryChatListing(
          id: 'buy',
          title: 'Cần máy tính Casio',
          price: 0,
          ownerId: 'seller',
          postType: ChatPostType.buy,
        ),
      },
    );
    addTearDown(store.dispose);
    buyer = _ControlledRepository(store: store, currentUserId: 'buyer');
    seller = _ControlledRepository(store: store, currentUserId: 'seller');
  });

  String seed(String listingId) => store.seedConversation(
    listingId: listingId,
    buyerId: 'buyer',
    sellerId: 'seller',
  );

  Finder chip(String text) => find.byKey(ValueKey('chat_suggestion_$text'));
  final list = find.byKey(const Key('chat_suggestions_list'));
  final toggle = find.byKey(const Key('chat_suggestions_toggle'));
  final input = find.byKey(const Key('chat_message_input'));
  final send = find.byKey(const Key('chat_send_button'));

  TextEditingController controller(WidgetTester tester) =>
      tester.widget<TextField>(input).controller!;

  void expectHidden() {
    expect(list, findsNothing);
    expect(toggle, findsNothing);
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Future<void> open(
    WidgetTester tester,
    String id, {
    ChatRepository? as,
    ChatConversation? conversation,
    Future<ChatImage?> Function()? pickImage,
    double textScale = 1,
    bool settle = true,
  }) async {
    final repo = as ?? buyer;
    final target = conversation ?? (await repo.getConversationById(id))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'BeVietnamPro'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ConversationScreen(
          conversation: target,
          repository: repo,
          nowProvider: () => now,
          pickImage: pickImage,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  group('Mở từ Hộp thư và Chi tiết tin', () {
    const first = {
      'sell': (askSell, 'Giá cố định bạn ơi'),
      'free': ('Mình qua lấy lúc nào được?', 'Bạn qua lấy lúc nào được?'),
      'buy': ('Mình có món bạn cần', 'Mình vẫn cần bạn nhé'),
    };
    for (final MapEntry(key: listingId, value: (asker, owner))
        in first.entries) {
      testWidgets('Hộp thư, tin $listingId', (tester) async {
        setSize(tester, const Size(390, 844));
        final id = seed(listingId);
        for (final (repo, mine, other) in [
          (buyer, asker, owner),
          (seller, owner, asker),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(repo.currentUserId),
              home: Scaffold(
                body: InboxScreen(repository: repo, nowProvider: () => now),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(Key('inbox_conversation_$id')));
          await tester.pumpAndSettle();
          expect(chip(mine), findsOneWidget);
          expect(chip(other), findsNothing);
          if (listingId != 'sell') {
            expect(chip('Giá có bớt được không?'), findsNothing);
            expect(chip('Giá cố định bạn ơi'), findsNothing);
          }
        }
      });
    }

    testWidgets('Chi tiết tin tìm mua chưa có trong kho chat', (tester) async {
      setSize(tester, const Size(390, 844));
      final listing = ExploreListing(
        id: 'new_buy',
        postType: ExplorePostType.buy,
        title: 'Cần mua đèn bàn',
        categoryId: 'household',
        price: 0,
        condition: ExploreListingCondition.likeNew,
        description: 'Còn sáng tốt.',
        imageUrls: const ['assets/explore/desk_lamp.jpg'],
        sellerId: 'seller',
        sellerName: 'Minh Anh',
        sellerSchool: 'ĐH Bách khoa',
        createdAt: now,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ListingDetailScreen(
            listingId: listing.id,
            repository: InMemoryExploreRepository(initialListings: [listing]),
            chatRepository: buyer,
            currentUserId: 'buyer',
            nowProvider: () => now,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('detail_message_button')));
      await tester.pumpAndSettle();
      expect(chip('Mình có món bạn cần'), findsOneWidget);
      expect(chip('Bạn cần gấp không?'), findsOneWidget);
      expect(chip(askSell), findsNothing);
    });
  });

  testWidgets('Chạm câu chỉ điền bản nháp, sửa rồi gửi đúng một tin', (
    tester,
  ) async {
    final id = seed('sell');
    await open(tester, id);

    await tester.tap(chip(askSell));
    await tester.pump();
    expect(controller(tester).text, askSell);

    // Con trỏ ở giữa vẫn nối vào cuối và giữ nguyên chữ cũ.
    controller(tester).value = const TextEditingValue(
      text: 'Chào bạn!',
      selection: TextSelection.collapsed(offset: 4),
    );
    await tester.tap(chip(askSell));
    await tester.pump();
    const joined = 'Chào bạn! $askSell';
    expect(controller(tester).text, joined);
    expect(
      controller(tester).selection,
      const TextSelection.collapsed(offset: joined.length),
    );
    expect(await seller.getMessages(id), isEmpty);
    expect((await seller.getConversationById(id))!.unreadCount, 0);

    final received = <List<ChatMessage>>[];
    final sub = seller.watchMessages(id).listen(received.add);
    addTearDown(sub.cancel);
    await tester.enterText(input, '$joined Mình ở KTX.');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(received.last.single.body, '$joined Mình ở KTX.');
    expect(controller(tester).text, isEmpty);
  });

  testWidgets('Bản nháp dài vẫn thấy câu vừa nối', (tester) async {
    await open(tester, seed('sell'));
    await tester.enterText(input, List.filled(12, 'dòng').join('\n'));
    await tester.pumpAndSettle();
    await tester.tap(chip(askSell));
    await tester.pumpAndSettle();
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    final position = field.renderEditable.offset as ScrollPosition;
    expect(position.pixels, position.maxScrollExtent);
  });

  group('Thu gọn và mở lại', () {
    testWidgets('không hiện trong lúc tải lịch sử hoặc khi tải lỗi', (
      tester,
    ) async {
      final id = seed('sell');
      final history = StreamController<List<ChatMessage>>();
      addTearDown(history.close);
      buyer.messages = history.stream;
      await open(tester, id, settle: false);
      await tester.pump();
      expectHidden();
      history.addError(const ChatException('Mất mạng'));
      await tester.pump();
      expectHidden();
      history.add(const []);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      expect(toggle, findsNothing);
    });

    testWidgets('nhận tin ảnh đầu tiên thì thu, sau đó giữ lựa chọn', (
      tester,
    ) async {
      final id = seed('sell');
      await open(tester, id);
      expect(list, findsOneWidget);

      await seller.sendMessage(conversationId: id, body: '', image: photo);
      await tester.pumpAndSettle();
      expect(list, findsNothing);
      expect(find.text('Gợi ý'), findsOneWidget);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      await seller.sendMessage(conversationId: id, body: 'Chào bạn');
      await tester.enterText(input, 'Mình hỏi');
      store.setUserOnline('seller', true);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);

      await tester.tap(find.text('Thu gọn'));
      await tester.pumpAndSettle();
      expect(list, findsNothing);
      await seller.sendMessage(conversationId: id, body: 'Còn nhé');
      await tester.pumpAndSettle();
      expect(list, findsNothing);
    });

    testWidgets('gửi lỗi mạng vẫn mở, gửi được tin đầu thì thu', (
      tester,
    ) async {
      final id = seed('sell');
      await open(tester, id);
      buyer.failNextSend = true;
      await tester.tap(chip(askSell));
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      expect(controller(tester).text, askSell);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect((await seller.getMessages(id)).single.body, askSell);
      expect(list, findsNothing);
      expect(toggle, findsOneWidget);
    });

    testWidgets('mở rộng khi đang ở cuối vẫn thấy tin mới nhất', (
      tester,
    ) async {
      setSize(tester, const Size(360, 640));
      final id = seed('sell');
      for (var i = 0; i < 20; i++) {
        store.seedMessage(
          conversationId: id,
          senderId: 'seller',
          body: 'Tin $i',
        );
      }
      await open(tester, id);
      expect(list, findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Tin 19')).bottom,
        lessThan(tester.getRect(list).top),
      );
    });
  });

  testWidgets('Ảnh và chú thích còn nguyên sau lỗi, thử lại chỉ gửi một tin', (
    tester,
  ) async {
    final id = seed('sell');
    final picking = Completer<ChatImage?>();
    await open(tester, id, pickImage: () => picking.future);

    // Đang chọn ảnh thì chạm câu không có tác dụng.
    await tester.tap(find.byKey(const Key('chat_pick_image')));
    await tester.pump();
    await tester.tap(chip(askSell));
    await tester.pump();
    expect(controller(tester).text, isEmpty);
    picking.complete(photo);
    await tester.pumpAndSettle();

    await tester.tap(chip(askSell));
    await tester.pump();
    final gate = buyer.sendGate = Completer<void>();
    buyer.failNextSend = true;
    await tester.tap(send);
    await tester.pump();
    await tester.tap(chip(askSell));
    await tester.pump();
    expect(controller(tester).text, askSell);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat_image_preview')), findsOneWidget);
    expect(controller(tester).text, askSell);
    expect(await seller.getMessages(id), isEmpty);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    final sent = (await seller.getMessages(id)).single;
    expect(sent.caption, askSell);
    expect(sent.imagePath, isNotNull);
  });

  testWidgets('Đổi hội thoại hoặc tài khoản không mang trạng thái cũ sang', (
    tester,
  ) async {
    setSize(tester, const Size(360, 640));
    final sellId = seed('sell');
    final freeId = seed('free');
    store.seedMessage(conversationId: sellId, senderId: 'seller', body: 'Chào');
    await open(tester, sellId);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(chip(askSell));
    await tester.drag(list, const Offset(-300, 0));
    await tester.pumpAndSettle();

    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    expect(offset(), greaterThan(0));

    await open(tester, freeId);
    expect(chip('Mình qua lấy lúc nào được?'), findsOneWidget);
    expect(chip('Giá có bớt được không?'), findsNothing);
    expect(controller(tester).text, isEmpty);
    expect(offset(), 0);

    await tester.drag(list, const Offset(-300, 0));
    await tester.pumpAndSettle();
    await open(tester, freeId, as: seller);
    expect(chip('Còn bạn nhé'), findsOneWidget);
    expect(chip(askSell), findsNothing);
    expect(offset(), 0);

    await open(tester, sellId);
    expect(list, findsNothing);
    expect(toggle, findsOneWidget);
  });

  group('Trạng thái tin và quyền', () {
    testWidgets('đã bán, ẩn, gỡ thì ẩn hết, giữ chỗ vẫn có gợi ý', (
      tester,
    ) async {
      final id = seed('sell');
      store.seedMessage(conversationId: id, senderId: 'buyer', body: 'Chào');
      for (final repo in [buyer, seller]) {
        store.updateListingSaleStatus('sell', ChatSaleStatus.reserved);
        await open(tester, id, as: repo);
        expect(toggle, findsOneWidget);
        await tester.tap(toggle);
        await tester.enterText(input, 'Bản nháp');
        await tester.pumpAndSettle();
        expect(list, findsOneWidget);

        store.setListingHidden('sell', true);
        await tester.pumpAndSettle();
        expectHidden();
        store.setListingHidden('sell', false);
        await tester.pumpAndSettle();
        expect(list, findsOneWidget);

        store.updateListingSaleStatus('sell', ChatSaleStatus.sold);
        await tester.pumpAndSettle();
        expectHidden();
        expect(find.text('Chào'), findsOneWidget);
        expect(find.byKey(const Key('chat_sold_notice')), findsOneWidget);
        expect(controller(tester).text, 'Bản nháp');

        store.updateListingSaleStatus('sell', ChatSaleStatus.removed);
        await tester.pumpAndSettle();
        expectHidden();
      }
    });

    testWidgets('tin đã bán, chat trống cũng không hiện câu', (tester) async {
      final id = seed('sell');
      store.updateListingSaleStatus('sell', ChatSaleStatus.sold);
      await open(tester, id);
      expectHidden();
    });

    testWidgets('người ngoài và tài khoản bị khóa', (tester) async {
      final id = seed('sell');
      final conversation = (await buyer.getConversationById(id))!;
      await open(
        tester,
        id,
        as: InMemoryChatRepository(store: store, currentUserId: 'outsider'),
        conversation: conversation,
      );
      expectHidden();

      await open(tester, id);
      expect(list, findsOneWidget);
      const active = InMemoryChatUser(id: 'buyer', displayName: 'Hoàng Nam');
      store.upsertUser(
        const InMemoryChatUser(
          id: 'buyer',
          displayName: 'Hoàng Nam',
          isLocked: true,
        ),
      );
      await tester.pumpAndSettle();
      expectHidden();
      store.upsertUser(active);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
    });

    testWidgets('lỗi quyền chỉ ở luồng hội thoại cũng ẩn gợi ý', (
      tester,
    ) async {
      // Supabase trả lịch sử rỗng cho tài khoản bị khóa, chỉ RPC báo lỗi quyền.
      final id = seed('sell');
      final metadata = StreamController<List<ChatConversation>>();
      addTearDown(metadata.close);
      buyer.conversations = metadata.stream;
      await open(tester, id);
      metadata.addError(const ChatException('Mất mạng'));
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      metadata.addError(const ChatPermissionException());
      await tester.pumpAndSettle();
      expectHidden();
    });

    testWidgets('lỗi quyền khi gửi thì ẩn gợi ý, giữ bản nháp', (tester) async {
      final id = seed('sell');
      await open(tester, id);
      buyer.sendError = const ChatPermissionException();
      await tester.tap(chip(askSell));
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expectHidden();
      expect(controller(tester).text, askSell);
    });
  });

  for (final (size, keyboard, scale) in const [
    (Size(360, 640), 260.0, 1.0),
    (Size(360, 720), 280.0, 1.6),
    (Size(390, 844), 336.0, 2.0),
  ]) {
    for (final hasHistory in [false, true]) {
      testWidgets('Máy ${size.width}x${size.height}, chữ x$scale, mở bàn phím, '
          'có ảnh, lịch sử: $hasHistory', (tester) async {
        setSize(tester, size);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        final id = seed('sell');
        if (hasHistory) {
          store.seedMessage(
            conversationId: id,
            senderId: 'seller',
            body: 'Chào',
          );
        }
        await open(tester, id, textScale: scale, pickImage: () async => photo);
        if (hasHistory) {
          await tester.tap(toggle);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('chat_pick_image')));
        await tester.pumpAndSettle();
        // Nháp dài nhiều dòng là lúc ô nhập chiếm nhiều chỗ nhất.
        final draft = List.filled(6, 'Chào bạn').join('\n');
        await tester.enterText(input, draft);
        await tester.pumpAndSettle();

        await tester.drag(list, const Offset(-2000, 0));
        await tester.pumpAndSettle();
        final last = tester.getRect(chip(askLast));
        expect(last.right, lessThanOrEqualTo(size.width));
        await tester.tap(chip(askLast));
        await tester.pumpAndSettle();
        expect(controller(tester).text, '$draft $askLast');

        final top = size.height - keyboard;
        expect(tester.getRect(input).bottom, lessThanOrEqualTo(top));
        expect(tester.getRect(send).bottom, lessThanOrEqualTo(top));
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect((await seller.getMessages(id)).last.caption, '$draft $askLast');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
