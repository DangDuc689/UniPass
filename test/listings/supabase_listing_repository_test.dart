import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/listings/listings.dart';

void main() {
  const ownerId = '11111111-1111-4111-8111-111111111111';
  const listingId = '22222222-2222-4222-8222-222222222222';

  Map<String, dynamic> sampleRow({
    String id = listingId,
    String owner = ownerId,
    String title = 'Giáo trình Giải tích 1',
    int price = 85000,
    String saleStatus = 'active',
    bool isHiddenByAdmin = false,
    List<String>? imagePaths,
  }) {
    return {
      'id': id,
      'owner_id': owner,
      'title': title,
      'category_id': 'textbooks',
      'post_type': 'sell',
      'price': price,
      'condition': 'like_new',
      'description': 'Sách còn mới, giao dịch trực tiếp tại thư viện.',
      'image_paths': imagePaths ?? ['$owner/$id/cover.jpg'],
      'sale_status': saleStatus,
      'is_hidden_by_admin': isHiddenByAdmin,
      'created_at': '2026-12-27T10:00:00.000Z',
      'updated_at': '2026-12-27T10:05:00.000Z',
    };
  }

  test('getListingsByOwner, updateSaleStatus và removeListing gửi đúng truy vấn và bảo toàn cờ ẩn', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final requests =
        <
          ({
            String method,
            String path,
            Map<String, String> query,
            Object? body,
          })
        >[];
    var hiddenFlagOnServer = true;

    server.listen((request) async {
      final rawBody = await utf8.decoder.bind(request).join();
      final decodedBody = rawBody.isEmpty ? null : jsonDecode(rawBody);
      requests.add((
        method: request.method,
        path: request.uri.path,
        query: request.uri.queryParameters,
        body: decodedBody,
      ));

      Object? responsePayload;
      if (request.method == 'GET' && request.uri.path.endsWith('/listings')) {
        responsePayload = [
          sampleRow(saleStatus: 'active', isHiddenByAdmin: hiddenFlagOnServer),
        ];
      } else if (request.method == 'POST' &&
          request.uri.path.endsWith('/rpc/listing_view_counts')) {
        responsePayload = [
          {'listing_id': listingId, 'view_count': 4},
        ];
      } else if (request.method == 'PATCH' &&
          request.uri.path.endsWith('/listings')) {
        final patch = decodedBody as Map<String, dynamic>;
        responsePayload = sampleRow(
          saleStatus: patch['sale_status'] as String? ?? 'active',
          isHiddenByAdmin: hiddenFlagOnServer,
        );
      }

      if (responsePayload == null) {
        request.response.statusCode = HttpStatus.noContent;
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(responsePayload));
      }
      await request.response.close();
    });

    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test',
    );
    addTearDown(client.dispose);

    final repo = SupabaseListingRepository(client, ownerId: ownerId);

    // 1. Đọc danh sách tin của chủ tin kèm lượt xem.
    final owned = await repo.getListingsByOwner(ownerId);
    expect(owned, hasLength(1));
    expect(owned.single.ownerId, ownerId);
    expect(owned.single.isHiddenByAdmin, isTrue);
    expect(owned.single.viewCount, 4);
    final listingsGet = requests.firstWhere(
      (r) => r.method == 'GET' && r.path.endsWith('/listings'),
    );
    expect(listingsGet.query['owner_id'], 'eq.$ownerId');
    expect(listingsGet.query['sale_status'], 'neq.removed');

    // 2. Đổi trạng thái bán chỉ gửi cột sale_status, giữ nguyên is_hidden_by_admin và viewCount.
    final reserved = await repo.updateSaleStatus(
      listingId: listingId,
      saleStatus: ListingSaleStatus.reserved,
    );
    expect(reserved.saleStatus, ListingSaleStatus.reserved);
    expect(reserved.isHiddenByAdmin, isTrue);
    expect(reserved.isPubliclyActive, isFalse);
    expect(reserved.viewCount, 4);
    expect(requests.last.method, 'PATCH');
    expect(requests.last.body, {'sale_status': 'reserved'});

    // Chặn truyền removed vào updateSaleStatus.
    await expectLater(
      () => repo.updateSaleStatus(
        listingId: listingId,
        saleStatus: ListingSaleStatus.removed,
      ),
      throwsA(isA<ListingException>()),
    );

    // 3. Gỡ tin chỉ gửi PATCH sale_status='removed', không gửi DELETE.
    final removed = await repo.removeListing(listingId);
    expect(removed.saleStatus, ListingSaleStatus.removed);
    expect(requests.last.method, 'PATCH');
    expect(requests.last.body, {'sale_status': 'removed'});
    expect(requests.any((r) => r.method == 'DELETE'), isFalse);
  });

  test('createListing chèn dòng DB với image_paths hợp lệ trước rồi mới tải ảnh lên Storage', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final callOrder = <String>[];
    Map<String, dynamic>? insertedPayload;
    String? uploadedStoragePath;

    server.listen((request) async {
      final path = request.uri.path;
      if (request.method == 'POST' && path.endsWith('/listings')) {
        callOrder.add('INSERT_LISTING');
        final raw = await utf8.decoder.bind(request).join();
        insertedPayload = jsonDecode(raw) as Map<String, dynamic>;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(
            sampleRow(
              id: insertedPayload!['id'] as String,
              title: insertedPayload!['title'] as String,
              price: insertedPayload!['price'] as int,
              imagePaths: (insertedPayload!['image_paths'] as List)
                  .cast<String>(),
            ),
          ),
        );
      } else if (path.contains('/object/$kListingsStorageBucket/')) {
        callOrder.add('UPLOAD_PHOTO');
        await request.drain<void>();
        uploadedStoragePath = path
            .split('/object/$kListingsStorageBucket/')
            .last;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({'Key': '$kListingsStorageBucket/$uploadedStoragePath'}),
        );
      } else {
        request.response.statusCode = HttpStatus.noContent;
      }
      await request.response.close();
    });

    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test',
    );
    addTearDown(client.dispose);

    final repo = SupabaseListingRepository(
      client,
      ownerId: ownerId,
      idGenerator: () => listingId,
    );

    final stagedKey = await DeferredListingImageUploader().uploadImage(
      sourceName: 'Anh giao trinh (1).JPG',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
    );

    final created = await repo.createListing(
      CreateListingInput(
        postType: ListingPostType.sell,
        title: 'Giáo trình mới',
        categoryId: 'textbooks',
        price: 90000,
        condition: ListingCondition.likeNew,
        description: 'Sách sạch đẹp, xem tại thư viện trường.',
        imageUrls: [stagedKey],
      ),
    );

    expect(callOrder, ['INSERT_LISTING', 'UPLOAD_PHOTO']);
    expect(insertedPayload!['id'], listingId);
    expect(insertedPayload!['owner_id'], ownerId);

    final paths = (insertedPayload!['image_paths'] as List).cast<String>();
    expect(paths, hasLength(1));
    expect(
      isValidListingStoragePath(
        paths.single,
        ownerId: ownerId,
        listingId: listingId,
      ),
      isTrue,
    );
    expect(uploadedStoragePath, paths.single);
    expect(created.imageUrls, paths);
    expect(ListingLocalImageCache.get(paths.single), isNotNull);
  });

  test(
    'createListing gỡ mềm bản ghi nếu bước tải ảnh Storage thất bại',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final callOrder = <String>[];
      Map<String, dynamic>? rollbackPatch;

      server.listen((request) async {
        final path = request.uri.path;
        if (request.method == 'POST' && path.endsWith('/listings')) {
          callOrder.add('INSERT_LISTING');
          final raw = await utf8.decoder.bind(request).join();
          final payload = jsonDecode(raw) as Map<String, dynamic>;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode(
              sampleRow(
                id: payload['id'] as String,
                imagePaths: (payload['image_paths'] as List).cast<String>(),
              ),
            ),
          );
        } else if (path.contains('/object/$kListingsStorageBucket/')) {
          callOrder.add('UPLOAD_PHOTO_FAIL');
          await request.drain<void>();
          request.response.statusCode = HttpStatus.internalServerError;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({'statusCode': '500', 'message': 'Storage error'}),
          );
        } else if (request.method == 'PATCH' && path.endsWith('/listings')) {
          callOrder.add('ROLLBACK_SOFT_REMOVE');
          final raw = await utf8.decoder.bind(request).join();
          rollbackPatch = jsonDecode(raw) as Map<String, dynamic>;
          request.response.statusCode = HttpStatus.noContent;
        } else {
          request.response.statusCode = HttpStatus.noContent;
        }
        await request.response.close();
      });

      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'local-test',
      );
      addTearDown(client.dispose);

      final repo = SupabaseListingRepository(
        client,
        ownerId: ownerId,
        idGenerator: () => listingId,
      );

      final stagedKey = await DeferredListingImageUploader().uploadImage(
        sourceName: 'cover.png',
        bytes: Uint8List.fromList([9, 8, 7]),
      );

      await expectLater(
        () => repo.createListing(
          CreateListingInput(
            postType: ListingPostType.sell,
            title: 'Tin lỗi ảnh',
            categoryId: 'textbooks',
            price: 50000,
            condition: ListingCondition.good,
            description: 'Mô tả hợp lệ đủ dài cho bài kiểm tra.',
            imageUrls: [stagedKey],
          ),
        ),
        throwsA(isA<ListingException>()),
      );

      expect(callOrder, [
        'INSERT_LISTING',
        'UPLOAD_PHOTO_FAIL',
        'ROLLBACK_SOFT_REMOVE',
      ]);
      expect(rollbackPatch, {'sale_status': 'removed'});
    },
  );

  test(
    'loadListingImage tải ảnh từ bucket private và lưu vào bộ nhớ đệm',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      const storagePath = '$ownerId/$listingId/private_photo.jpg';
      final expectedBytes = Uint8List.fromList([11, 22, 33, 44]);
      var downloadCount = 0;

      server.listen((request) async {
        if (request.method == 'GET' &&
            request.uri.path.endsWith(
              '/object/$kListingsStorageBucket/$storagePath',
            )) {
          downloadCount++;
          request.response.headers.contentType = ContentType('image', 'jpeg');
          request.response.add(expectedBytes);
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });

      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'local-test',
      );
      addTearDown(client.dispose);

      final repo = SupabaseListingRepository(client, ownerId: ownerId);

      final first = await repo.loadListingImage(storagePath);
      final second = await repo.loadListingImage(storagePath);

      expect(first, expectedBytes);
      expect(second, expectedBytes);
      expect(downloadCount, 1);
    },
  );

  test('generateListingUuidV4 sinh UUID v4 hợp lệ', () {
    final uuid = generateListingUuidV4();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(uuid),
      isTrue,
    );
  });

  test('forClient chia sẻ instance theo (client, ownerId) để không bị dispose khi mở thư viện ảnh', () {
    final client = SupabaseClient('http://127.0.0.1:9999', 'local-test');
    addTearDown(client.dispose);

    final first = SupabaseListingRepository.forClient(client, ownerId: ownerId);
    final second = SupabaseListingRepository.forClient(
      client,
      ownerId: ownerId,
    );
    final otherUser = SupabaseListingRepository.forClient(
      client,
      ownerId: '33333333-3333-4333-8333-333333333333',
    );

    expect(identical(first, second), isTrue);
    expect(identical(first, otherUser), isFalse);
  });

  test('recordListingView và owner_total_listing_views gọi đúng RPC Supabase', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final rpcCalls = <({String path, Object? body})>[];

    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      final decoded = raw.isEmpty ? null : jsonDecode(raw);
      rpcCalls.add((path: request.uri.path, body: decoded));

      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/rpc/record_listing_view')) {
        request.response.write(jsonEncode(3));
      } else if (request.uri.path.endsWith('/rpc/owner_total_listing_views')) {
        request.response.write(jsonEncode(12));
      } else if (request.uri.path.endsWith('/listings')) {
        final accept = request.headers.value('accept') ?? '';
        if (accept.contains('vnd.pgrst.object+json')) {
          request.response.write(jsonEncode(sampleRow(price: 0)));
        } else {
          request.response.write(jsonEncode([sampleRow(price: 0)]));
        }
      } else if (request.uri.path.endsWith('/rpc/listing_view_counts')) {
        request.response.write(
          jsonEncode([
            {'listing_id': listingId, 'view_count': 3},
          ]),
        );
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });

    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test',
    );
    addTearDown(client.dispose);

    final repo = SupabaseListingRepository(client, ownerId: ownerId);

    final viewsAfterRecord = await repo.recordListingView(listingId);
    expect(viewsAfterRecord, 3);
    expect(rpcCalls.last.path, endsWith('/rpc/record_listing_view'));
    expect(rpcCalls.last.body, {'target_listing_id': listingId});

    final totalViews = await repo.getOwnerTotalViews(ownerId);
    expect(totalViews, 12);
    expect(rpcCalls.last.path, endsWith('/rpc/owner_total_listing_views'));
    expect(rpcCalls.last.body, {'target_owner_id': ownerId});

    final publicList = await repo.getPublicListings();
    expect(publicList, hasLength(1));
    expect(publicList.single.viewCount, 3);

    final detail = await repo.getListingById(listingId);
    expect(detail?.isFree, isTrue);
    expect(detail?.viewCount, 3);
  });
}
