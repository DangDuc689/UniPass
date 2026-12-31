import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/student_shell.dart';
import 'package:unipass/features/chat/conversation_screen.dart';
import 'package:unipass/features/chat/data/in_memory_chat_repository.dart';
import 'package:unipass/features/chat/inbox_screen.dart';
import 'package:unipass/features/chat/models/chat_models.dart';
import 'package:unipass/features/chat/widgets/chat_photo.dart';
import 'package:unipass/features/chat/widgets/message_image.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 28, 14, 30);

  InMemoryChatStore createStore() {
    var tick = 0;
    return InMemoryChatStore(
      clock: () => fixedNow.add(Duration(seconds: tick++)),
      users: const {
        'seller_1': InMemoryChatUser(
          id: 'seller_1',
          displayName: 'Minh Anh',
          school: 'ĐH Bách khoa',
        ),
        'buyer_1': InMemoryChatUser(
          id: 'buyer_1',
          displayName: 'Hoàng Nam',
          school: 'ĐH Kinh tế',
        ),
        'outsider_1': InMemoryChatUser(
          id: 'outsider_1',
          displayName: 'Người ngoài',
          school: 'ĐH KHTN',
        ),
      },
      listings: const {
        'listing_1': InMemoryChatListing(
          id: 'listing_1',
          title: 'Giáo trình Giải tích 1',
          price: 85000,
          ownerId: 'seller_1',
          coverPath: 'assets/explore/calculus.jpg',
        ),
        'listing_2': InMemoryChatListing(
          id: 'listing_2',
          title: 'Đèn bàn học',
          price: 120000,
          ownerId: 'seller_1',
          coverPath: 'assets/explore/desk_lamp.jpg',
        ),
      },
    );
  }

  test(
    'Mở lại cùng tin không tạo trùng, khác tin mở hội thoại riêng',
    () async {
      final store = createStore();
      addTearDown(store.dispose);
      final buyerRepo = InMemoryChatRepository(
        store: store,
        currentUserId: 'buyer_1',
      );

      final first = await buyerRepo.openOrCreateConversation(
        const ChatStartRequest(
          listingId: 'listing_1',
          sellerId: 'seller_1',
          listingTitle: 'Giáo trình Giải tích 1',
          listingPrice: 85000,
          sellerName: 'Minh Anh',
        ),
      );
      final reopen = await buyerRepo.openOrCreateConversation(
        const ChatStartRequest(
          listingId: 'listing_1',
          sellerId: 'seller_1',
          listingTitle: 'Giáo trình Giải tích 1',
          listingPrice: 85000,
          sellerName: 'Minh Anh',
        ),
      );
      final otherListing = await buyerRepo.openOrCreateConversation(
        const ChatStartRequest(
          listingId: 'listing_2',
          sellerId: 'seller_1',
          listingTitle: 'Đèn bàn học',
          listingPrice: 120000,
          sellerName: 'Minh Anh',
        ),
      );

      expect(reopen.id, first.id);
      expect(otherListing.id, isNot(first.id));
      final list = await buyerRepo.getConversations();
      expect(list.length, 2);
    },
  );

  test(
    'Tài khoản ngoài cuộc không thấy hội thoại và bị chặn đọc/gửi',
    () async {
      final store = createStore();
      addTearDown(store.dispose);
      final buyerRepo = InMemoryChatRepository(
        store: store,
        currentUserId: 'buyer_1',
      );
      final outsiderRepo = InMemoryChatRepository(
        store: store,
        currentUserId: 'outsider_1',
      );

      final conv = await buyerRepo.openOrCreateConversation(
        const ChatStartRequest(
          listingId: 'listing_1',
          sellerId: 'seller_1',
          listingTitle: 'Giáo trình Giải tích 1',
          listingPrice: 85000,
          sellerName: 'Minh Anh',
        ),
      );
      await buyerRepo.sendMessage(
        conversationId: conv.id,
        body: 'Sách còn không?',
      );

      expect(await outsiderRepo.getConversations(), isEmpty);
      expect(await outsiderRepo.getConversationById(conv.id), isNull);
      await expectLater(
        outsiderRepo.getMessages(conv.id),
        throwsA(isA<ChatPermissionException>()),
      );
      await expectLater(
        outsiderRepo.sendMessage(
          conversationId: conv.id,
          body: 'Tin trái phép',
        ),
        throwsA(isA<ChatPermissionException>()),
      );
    },
  );

  group('Ảnh trong chat', () {
    late InMemoryChatStore store;
    late InMemoryChatRepository buyer;
    late InMemoryChatRepository seller;
    late String id;
    final photo = ChatImage(
      File('assets/explore/calculus.jpg').readAsBytesSync(),
    );

    setUp(() {
      store = createStore();
      addTearDown(store.dispose);
      buyer = InMemoryChatRepository(store: store, currentUserId: 'buyer_1');
      seller = InMemoryChatRepository(store: store, currentUserId: 'seller_1');
      id = store.seedConversation(
        listingId: 'listing_1',
        buyerId: 'buyer_1',
        sellerId: 'seller_1',
      );
    });

    test('Đọc image_path từ Realtime, vẫn nhận đúng tin chữ cũ', () {
      const data = {'body': '[Hình ảnh] Góc bìa'};
      expect(ChatMessage.fromMap(data).caption, data['body']);
      final msg = ChatMessage.fromMap({...data, 'image_path': 'c/u/1.jpg'});
      expect(msg.caption, 'Góc bìa');
      expect(msg.imagePath, 'c/u/1.jpg');
      expect(photo.contentType, 'image/jpeg');
      expect(() => ChatImage(Uint8List(12)), throwsA(isA<ChatException>()));
      expect(
        () => ChatImage(Uint8List(ChatImage.maxBytes + 1)),
        throwsA(isA<ChatException>()),
      );
    });

    test(
      'Gửi ảnh không cần chữ, chỉ hai người tham gia được tải ảnh',
      () async {
        final outsider = InMemoryChatRepository(
          store: store,
          currentUserId: 'outsider_1',
        );
        final sent = await buyer.sendMessage(
          conversationId: id,
          body: '',
          image: photo,
        );
        final path = sent.imagePath!;
        expect(sent.caption, isEmpty);
        expect(await seller.downloadChatImage(path), photo.bytes);
        expect(await buyer.downloadChatImage(path), photo.bytes);
        final inbox = (await seller.getConversations()).single;
        expect(inbox.lastMessageBody, '[Hình ảnh]');
        expect(inbox.unreadCount, 1);
        await expectLater(
          outsider.downloadChatImage(path),
          throwsA(isA<ChatPermissionException>()),
        );
        await expectLater(
          outsider.sendMessage(conversationId: id, body: '', image: photo),
          throwsA(isA<ChatPermissionException>()),
        );
      },
    );

    testWidgets(
      'Hủy chọn, bỏ ảnh, giữ ảnh và chú thích khi lỗi, gửi lại và xem toàn màn hình',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        ChatImage? selection;
        await tester.pumpWidget(
          MaterialApp(
            home: ConversationScreen(
              conversation: (await buyer.getConversationById(id))!,
              repository: buyer,
              pickImage: () async => selection,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final choose = find.byKey(const Key('chat_pick_image'));
        final preview = find.byKey(const Key('chat_image_preview'));
        final send = find.byKey(const Key('chat_send_button'));
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(preview, findsNothing);
        selection = photo;
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(preview, findsOneWidget);
        expect(tester.widget<InkWell>(send).onTap, isNotNull);
        await tester.tap(find.byTooltip('Bỏ ảnh'));
        await tester.pumpAndSettle();
        expect(preview, findsNothing);
        expect(tester.widget<InkWell>(send).onTap, isNull);
        await tester.tap(choose);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('chat_message_input')),
          'Góc bìa',
        );
        buyer.failNextSend = true;
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(preview, findsOneWidget);
        expect(await seller.getMessages(id), isEmpty);
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(
          (await seller.getMessages(id)).single.body,
          '[Hình ảnh] Góc bìa',
        );
        expect(preview, findsNothing);
        expect(find.text('Góc bìa'), findsOneWidget);
        expect(find.byType(MessageImage), findsOneWidget);
        await tester.tap(find.byType(MessageImage));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        await seller.sendMessage(conversationId: id, body: '', image: photo);
        await tester.pumpAndSettle();
        expect(find.byType(MessageImage), findsNWidgets(2));
      },
    );
  });

  testWidgets('Hai phiên nhận tin mới thời gian thực đúng thứ tự', (
    tester,
  ) async {
    final store = createStore();
    addTearDown(store.dispose);
    final buyerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'buyer_1',
    );
    final sellerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'seller_1',
    );

    final convForBuyer = await buyerRepo.openOrCreateConversation(
      const ChatStartRequest(
        listingId: 'listing_1',
        sellerId: 'seller_1',
        listingTitle: 'Giáo trình Giải tích 1',
        listingPrice: 85000,
        sellerName: 'Minh Anh',
      ),
    );
    final convForSeller = (await sellerRepo.getConversationById(
      convForBuyer.id,
    ))!;

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          conversation: convForBuyer,
          repository: buyerRepo,
          nowProvider: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Người mua gửi tin nhắn từ giao diện.
    await tester.enterText(
      find.byKey(const Key('chat_message_input')),
      'Còn không?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    expect(find.text('Còn không?'), findsOneWidget);

    // Người bán trả lời từ phiên thứ hai -> người mua thấy ngay không cần tải lại.
    await sellerRepo.sendMessage(
      conversationId: convForSeller.id,
      body: 'Còn nha!',
    );
    await tester.pumpAndSettle();
    expect(find.text('Còn nha!'), findsOneWidget);

    // Kiểm tra thứ tự: tin mua ở trên tin bán; tin gửi căn phải, tin nhận căn trái.
    final buyerRect = tester.getRect(find.text('Còn không?'));
    final sellerRect = tester.getRect(find.text('Còn nha!'));
    expect(buyerRect.top, lessThan(sellerRect.top));
    expect(buyerRect.right, greaterThan(sellerRect.right));
    expect(sellerRect.left, lessThan(buyerRect.left));
  });

  testWidgets('Chặn gửi nội dung trống và báo lỗi giữ nguyên chữ khi gửi lỗi', (
    tester,
  ) async {
    final store = createStore();
    addTearDown(store.dispose);
    final buyerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'buyer_1',
    );
    final conv = await buyerRepo.openOrCreateConversation(
      const ChatStartRequest(
        listingId: 'listing_1',
        sellerId: 'seller_1',
        listingTitle: 'Giáo trình Giải tích 1',
        listingPrice: 85000,
        sellerName: 'Minh Anh',
      ),
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          conversation: conv,
          repository: buyerRepo,
          nowProvider: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Toàn khoảng trắng -> nút gửi vô hiệu hóa, không tạo tin.
    await tester.enterText(find.byKey(const Key('chat_message_input')), '   ');
    await tester.pump();
    final sendInk = tester.widget<InkWell>(
      find.byKey(const Key('chat_send_button')),
    );
    expect(sendInk.onTap, isNull);
    expect(await buyerRepo.getMessages(conv.id), isEmpty);

    // Mô phỏng gửi lỗi -> báo lỗi và giữ nguyên nội dung trong ô nhập để thử lại.
    buyerRepo.failNextSend = true;
    await tester.enterText(
      find.byKey(const Key('chat_message_input')),
      'Mình xem sách lúc 15h nhé',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể gửi tin nhắn. Vui lòng thử lại.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chat_message_input')))
          .controller!
          .text,
      'Mình xem sách lúc 15h nhé',
    );
    expect(await buyerRepo.getMessages(conv.id), isEmpty);

    // Thử gửi lại -> thành công.
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();
    expect(find.text('Mình xem sách lúc 15h nhé'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chat_message_input')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('Giữ nguyên lịch sử và hiện nhãn Đã bán sau khi món đồ đã bán', (
    tester,
  ) async {
    final store = createStore();
    addTearDown(store.dispose);
    final convId = store.seedConversation(
      listingId: 'listing_1',
      buyerId: 'buyer_1',
      sellerId: 'seller_1',
      createdAt: fixedNow.subtract(const Duration(minutes: 10)),
    );
    store.seedMessage(
      conversationId: convId,
      senderId: 'buyer_1',
      body: 'Sách còn không bạn?',
      createdAt: fixedNow.subtract(const Duration(minutes: 5)),
    );
    store.seedMessage(
      conversationId: convId,
      senderId: 'seller_1',
      body: 'Mình để lại cho bạn nhé!',
      createdAt: fixedNow.subtract(const Duration(minutes: 2)),
    );
    store.updateListingSaleStatus('listing_1', ChatSaleStatus.sold);

    final buyerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'buyer_1',
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InboxScreen(repository: buyerRepo, nowProvider: () => fixedNow),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Minh Anh'), findsOneWidget);
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.text('Đã bán'), findsOneWidget);
    expect(find.text('Mình để lại cho bạn nhé!'), findsOneWidget);

    await tester.tap(find.byKey(Key('inbox_conversation_$convId')));
    await tester.pumpAndSettle();

    expect(find.text('Sách còn không bạn?'), findsOneWidget);
    expect(find.text('Mình để lại cho bạn nhé!'), findsOneWidget);
    expect(find.text('Đã bán'), findsOneWidget);
    expect(
      find.text('Minh Anh đã đánh dấu tin này là đã bán.'),
      findsOneWidget,
    );
  });

  testWidgets('Nút Nhắn tin mở đúng hội thoại và chặn chủ tin tự nhắn', (
    tester,
  ) async {
    final store = createStore();
    addTearDown(store.dispose);
    final listing = ExploreListing(
      id: 'listing_1',
      title: 'Giáo trình Giải tích 1',
      categoryId: 'textbooks',
      price: 85000,
      condition: ExploreListingCondition.likeNew,
      description: 'Sách sạch đẹp.',
      imageUrls: const ['assets/explore/calculus.jpg'],
      sellerId: 'seller_1',
      sellerName: 'Minh Anh',
      sellerSchool: 'ĐH Bách khoa',
      createdAt: fixedNow,
    );
    final exploreRepo = InMemoryExploreRepository(initialListings: [listing]);
    final buyerChatRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'buyer_1',
    );
    final sellerChatRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'seller_1',
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Người mua bấm Nhắn tin -> mở đúng màn Trò chuyện.
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('buyer_detail_app'),
        home: ListingDetailScreen(
          listingId: listing.id,
          repository: exploreRepo,
          chatRepository: buyerChatRepo,
          currentUserId: 'buyer_1',
          nowProvider: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detail_message_button')));
    await tester.pumpAndSettle();

    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.text('Minh Anh'), findsOneWidget);
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);

    // Chủ tin xem tin của mình -> ẩn nút Nhắn tin và hiện thông báo tin của bạn.
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('seller_detail_app'),
        home: ListingDetailScreen(
          listingId: listing.id,
          repository: exploreRepo,
          chatRepository: sellerChatRepo,
          currentUserId: 'seller_1',
          nowProvider: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail_message_button')), findsNothing);
    expect(find.byKey(const Key('detail_own_listing_notice')), findsOneWidget);
    expect(find.text('Đây là tin do bạn đăng'), findsOneWidget);
  });

  testWidgets('Badge số tin chưa đọc tăng theo thời gian thực và tắt khi đọc', (
    tester,
  ) async {
    final store = createStore();
    addTearDown(store.dispose);
    final convId = store.seedConversation(
      listingId: 'listing_1',
      buyerId: 'buyer_1',
      sellerId: 'seller_1',
      createdAt: fixedNow.subtract(const Duration(minutes: 10)),
    );
    final buyerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'buyer_1',
    );
    final sellerRepo = InMemoryChatRepository(
      store: store,
      currentUserId: 'seller_1',
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(home: StudentShell(chatRepository: buyerRepo)),
    );
    await tester.pumpAndSettle();

    // Chưa có tin mới -> badge đang ẩn.
    final navBar = find.byType(NavigationBar);
    expect(find.descendant(of: navBar, matching: find.text('1')), findsNothing);

    // Người bán gửi tin thứ nhất -> badge hiện số 1.
    await sellerRepo.sendMessage(conversationId: convId, body: 'Chào bạn');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: navBar, matching: find.text('1')),
      findsOneWidget,
    );

    // Người bán gửi thêm tin thứ hai -> badge tăng lên 2.
    await sellerRepo.sendMessage(conversationId: convId, body: 'Sách vẫn còn');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: navBar, matching: find.text('2')),
      findsOneWidget,
    );

    // Chuyển sang tab Tin nhắn -> không còn chấm tin chưa đọc trên avatar,
    // pill đỏ số 2 nằm ở cột phải ngay dưới mốc thời gian và trên dòng tin cuối.
    await tester.tap(find.text('Tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('inbox_unread_dot_$convId')), findsNothing);
    final badgeFinder = find.byKey(Key('inbox_unread_badge_$convId'));
    expect(badgeFinder, findsOneWidget);
    final badgeBox = tester.widget<Container>(badgeFinder);
    expect((badgeBox.decoration! as BoxDecoration).color, chatUnreadRed);
    expect(
      find.descendant(of: badgeFinder, matching: find.text('2')),
      findsOneWidget,
    );
    final badgeRect = tester.getRect(badgeFinder);
    final titleRect = tester.getRect(find.text('Giáo trình Giải tích 1'));
    final previewRect = tester.getRect(find.text('Sách vẫn còn'));
    expect(badgeRect.bottom, lessThanOrEqualTo(previewRect.top + 4));
    expect(badgeRect.left, greaterThan(titleRect.right));

    // Mở hội thoại -> tự đánh dấu đã đọc -> quay lại badge biến mất.
    await tester.tap(find.byKey(Key('inbox_conversation_$convId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('inbox_unread_badge_$convId')), findsNothing);
    expect(find.descendant(of: navBar, matching: find.text('2')), findsNothing);
  });

  testWidgets(
    'Chấm trạng thái hoạt động đổi xanh lá khi online và xám khi offline',
    (tester) async {
      final store = createStore();
      addTearDown(store.dispose);
      final convId = store.seedConversation(
        listingId: 'listing_1',
        buyerId: 'buyer_1',
        sellerId: 'seller_1',
        createdAt: fixedNow.subtract(const Duration(minutes: 5)),
      );
      final buyerRepo = InMemoryChatRepository(
        store: store,
        currentUserId: 'buyer_1',
      );

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxScreen(
              repository: buyerRepo,
              nowProvider: () => fixedNow,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dotFinder = find.byKey(Key('inbox_presence_dot_$convId'));
      expect(dotFinder, findsOneWidget);
      final avatarRect = tester.getRect(find.byType(ChatAvatar));
      final dotRect = tester.getRect(dotFinder);
      expect(dotRect.bottom, greaterThan(avatarRect.center.dy));
      expect(dotRect.right, greaterThan(avatarRect.center.dx));
      expect(
        (tester.widget<Container>(dotFinder).decoration! as BoxDecoration)
            .color,
        chatOfflineGray,
      );

      // Đối phương online -> chấm chuyển xanh lá ở Inbox.
      store.setUserOnline('seller_1', true);
      await tester.pumpAndSettle();
      expect(
        (tester.widget<Container>(dotFinder).decoration! as BoxDecoration)
            .color,
        chatOnlineGreen,
      );

      // Mở hội thoại -> chấm trên AppBar cũng xanh lá.
      await tester.tap(find.byKey(Key('inbox_conversation_$convId')));
      await tester.pumpAndSettle();
      final chatDotFinder = find.byKey(const Key('chat_presence_dot'));
      expect(chatDotFinder, findsOneWidget);
      expect(
        (tester.widget<Container>(chatDotFinder).decoration! as BoxDecoration)
            .color,
        chatOnlineGreen,
      );

      // Đối phương offline -> chấm chuyển lại màu xám.
      store.setUserOnline('seller_1', false);
      await tester.pumpAndSettle();
      expect(
        (tester.widget<Container>(chatDotFinder).decoration! as BoxDecoration)
            .color,
        chatOfflineGray,
      );
    },
  );
}
