import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/app/listing_link_listener.dart';
import 'package:unipass/app/student_shell.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/auth/auth_screen.dart';
import 'package:unipass/features/auth/auth_service.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/logic/listing_link.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

import '../tool/admin_demo.dart';

const _idA = 'aaaaaaaa-1111-4111-8111-111111111111';
const _idB = 'bbbbbbbb-2222-4222-8222-222222222222';
const _unknownId = 'cccccccc-3333-4333-8333-333333333333';

class _FakeAuth implements AuthService {
  final _events = StreamController<AuthState>.broadcast();
  String role = 'student';

  @override
  Session? session;

  @override
  Stream<AuthState> get changes => _events.stream;

  @override
  Future<Map<String, dynamic>?> readAccess(String userId) async => {
    'role': role,
    'is_locked': false,
  };

  @override
  Future<void> signIn(String email, String password) async {
    session = Session(
      accessToken: 'test',
      tokenType: 'bearer',
      user: const User(
        id: 'viewer',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '',
      ),
    );
    _events.add(AuthState(AuthChangeEvent.signedIn, session));
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async => true;
}

class _OfflineOnceRepository extends InMemoryExploreRepository {
  _OfflineOnceRepository({super.initialListings});
  bool offline = true;

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    if (offline) throw const SocketException('offline');
    return super.getListingById(listingId);
  }
}

void main() {
  group('Đường dẫn bài đăng', () {
    test('Tạo rồi đọc lại đúng ID', () {
      final link = buildListingLink(_idA);
      expect('$link', 'https://unipass-share.pages.dev/listing/$_idA');
      expect(parseListingLink(link), _idA);
    });

    test('Chấp nhận dấu / cuối, chữ hoa và mã theo dõi gắn thêm', () {
      for (final suffix in ['/', '?fbclid=abc', '#chua-mo-duoc']) {
        expect(
          parseListingLink(Uri.parse('${buildListingLink(_idA)}$suffix')),
          _idA,
        );
      }
      expect(parseListingLink(buildListingLink(_idA.toUpperCase())), _idA);
    });

    test('Từ chối sai tên miền, giao thức, đường dẫn hoặc ID', () {
      for (final link in [
        'http://$kListingShareHost/listing/$_idA',
        'https://example.com/listing/$_idA',
        'https://$kListingShareHost.example.com/listing/$_idA',
        'https://$kListingShareHost/',
        'https://$kListingShareHost/listing/',
        'https://$kListingShareHost/listing/123',
        'https://$kListingShareHost/listing/$_idA/edit',
        'https://$kListingShareHost/user/$_idA',
        'unipass://listing/$_idA',
      ]) {
        expect(parseListingLink(Uri.parse(link)), isNull, reason: link);
      }
    });

    test('AndroidManifest khai báo đúng tên miền trong code', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:host="$kListingShareHost"'));
      expect(manifest, contains('android:autoVerify="true"'));
    });
  });

  group('Mở ứng dụng từ đường dẫn', () {
    late _FakeAuth auth;
    late StreamController<Uri> links;
    late ListingLinkInbox inbox;
    late InMemoryExploreRepository repository;

    setUp(() {
      final samples = createSampleExploreListings();
      auth = _FakeAuth();
      links = StreamController<Uri>();
      inbox = ListingLinkInbox(links.stream);
      repository = InMemoryExploreRepository(
        initialListings: [
          samples[0].copyWith(id: _idA),
          samples[1].copyWith(id: _idB),
        ],
      );
    });
    tearDown(() {
      inbox.dispose();
      links.close();
    });

    Future<void> openApp(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            auth: auth,
            adminRepository: DemoAdminRepository(),
            linkInbox: inbox,
            linkRepository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> receive(WidgetTester tester, String id) async {
      links.add(buildListingLink(id));
      await tester.pumpAndSettle();
    }

    final detail = find.byType(ListingDetailScreen);
    final allDetails = find.byType(ListingDetailScreen, skipOffstage: false);
    String shownId(WidgetTester tester) =>
        tester.widget<ListingDetailScreen>(detail).listingId;

    testWidgets('App đang tắt: link đến trước khi dựng giao diện vẫn mở đúng', (
      tester,
    ) async {
      await auth.signIn('', '');
      links.add(buildListingLink(_idA));
      await openApp(tester);
      expect(shownId(tester), _idA);

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(detail, findsNothing);
      expect(find.byType(StudentShell), findsOneWidget);
      expect(find.text('Tìm đồ bạn cần'), findsOneWidget);
    });

    testWidgets('Chưa đăng nhập: giữ link mới nhất và mở sau khi đăng nhập', (
      tester,
    ) async {
      await openApp(tester);
      await receive(tester, _idA);
      await receive(tester, _idB);
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(detail, findsNothing);

      await auth.signIn('', '');
      await tester.pumpAndSettle();
      expect(allDetails, findsOneWidget);
      expect(shownId(tester), _idB);
      expect(inbox.value, isNull);
    });

    testWidgets('App đang mở: bỏ sự kiện trùng, link khác mở lên trên', (
      tester,
    ) async {
      await auth.signIn('', '');
      await openApp(tester);
      await receive(tester, _idA);
      await receive(tester, _idA);
      expect(allDetails, findsOneWidget);

      await receive(tester, _idB);
      expect(shownId(tester), _idB);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(shownId(tester), _idA);

      // Đã thoát ra thì bấm lại link cũ vẫn mở được.
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      await receive(tester, _idA);
      expect(shownId(tester), _idA);
    });

    testWidgets('Link sai báo lỗi, tên miền khác bị bỏ qua', (tester) async {
      await auth.signIn('', '');
      await openApp(tester);
      links.add(Uri.parse('https://example.com/listing/$_idA'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      links.add(Uri.parse('https://$kListingShareHost/listing/123'));
      await tester.pumpAndSettle();
      expect(detail, findsNothing);
      expect(find.text('Đường dẫn bài đăng không hợp lệ.'), findsOneWidget);
    });

    testWidgets('Tin không tồn tại, đã ẩn hoặc đã bán báo đúng và thoát được', (
      tester,
    ) async {
      repository
        ..setAdminHidden(_idA, true)
        ..updateSaleStatus(_idB, ExploreSaleStatus.sold);
      await auth.signIn('', '');
      await openApp(tester);
      for (final (id, message) in [
        (_unknownId, 'Tin này không còn hiển thị'),
        (_idA, 'Tin đã bị ẩn do kiểm duyệt'),
        (_idB, 'Món đồ này đã được bán'),
      ]) {
        await receive(tester, id);
        expect(find.text(message), findsOneWidget);
        await tester.tap(find.text('Quay lại danh sách'));
        await tester.pumpAndSettle();
        expect(find.byType(StudentShell), findsOneWidget);
      }
    });

    testWidgets('Mất mạng hiện lỗi, thử lại mở được tin', (tester) async {
      final offlineRepository = _OfflineOnceRepository(
        initialListings: [createSampleExploreListings()[0].copyWith(id: _idA)],
      );
      repository = offlineRepository;
      await auth.signIn('', '');
      await openApp(tester);
      await receive(tester, _idA);
      expect(find.text('Không thể tải bài đăng'), findsOneWidget);

      offlineRepository.offline = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    });

    testWidgets('Quản trị viên nhận thông báo, không mở màn của sinh viên', (
      tester,
    ) async {
      auth.role = 'admin';
      await auth.signIn('', '');
      await openApp(tester);
      await receive(tester, _idA);
      expect(find.byType(AdminScreen), findsOneWidget);
      expect(detail, findsNothing);
      expect(
        find.text('Hãy dùng tài khoản sinh viên để xem bài đăng này.'),
        findsOneWidget,
      );
    });
  });
}
