// Chạy độc lập bằng flutter run -t tool/admin_demo.dart, không cần tài khoản.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/admin/data/admin_repository.dart';
import 'package:unipass/features/categories/data/category_repository.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    home: AdminScreen(
      repository: DemoAdminRepository(),
      onSignOut: SystemNavigator.pop,
    ),
  ),
);

class DemoAdminRepository implements AdminRepository {
  @override
  final categories = InMemoryCategoryRepository();

  final _listings = <AdminListing>[
    const AdminListing(
      id: 'ticket',
      title: 'Vé sự kiện',
      ownerName: 'Tuấn Kiệt',
      saleStatus: 'active',
      isHidden: false,
    ),
    const AdminListing(
      id: 'book',
      coverPath: 'assets/explore/calculus.jpg',
      title: 'Giáo trình Giải tích 1',
      ownerName: 'Minh Anh',
      saleStatus: 'sold',
      isHidden: false,
    ),
    const AdminListing(
      id: 'lamp',
      coverPath: 'assets/explore/desk_lamp.jpg',
      title: 'Đèn bàn học',
      ownerName: 'Hoàng Nam',
      saleStatus: 'reserved',
      isHidden: false,
    ),
    const AdminListing(
      id: 'bag',
      coverPath: 'assets/explore/backpack.jpg',
      title: 'Balo vải canvas',
      ownerName: 'Thu Hà',
      saleStatus: 'active',
      isHidden: true,
    ),
    const AdminListing(
      id: 'headphones',
      coverPath: 'assets/explore/headphones.jpg',
      title: 'Tai nghe Sony',
      ownerName: 'Gia Huy',
      saleStatus: 'active',
      isHidden: false,
    ),
  ];
  final _accounts = <AdminAccount>[
    const AdminAccount(
      id: 'ma',
      displayName: 'Minh Anh',
      email: 'minhanh@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'hn',
      displayName: 'Hoàng Nam',
      email: 'hoangnam@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'tk',
      displayName: 'Tuấn Kiệt',
      email: 'tuankiet@example.com',
      isLocked: true,
    ),
    const AdminAccount(
      id: 'th',
      displayName: 'Thu Hà',
      email: 'thuha@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'gh',
      displayName: 'Gia Huy',
      email: 'giahuy@example.com',
      isLocked: false,
    ),
  ];

  @override
  Future<List<AdminListing>> getListings() async =>
      List.unmodifiable(_listings);
  @override
  Future<List<AdminAccount>> getAccounts() async =>
      List.unmodifiable(_accounts);
  @override
  Future<void> setHidden(String listingId, bool hidden) async {
    final index = _listings.indexWhere((item) => item.id == listingId);
    final row = _listings[index];
    _listings[index] = AdminListing(
      id: row.id,
      title: row.name,
      ownerName: row.ownerName,
      saleStatus: row.saleStatus,
      isHidden: hidden,
      coverPath: row.photoPath,
    );
  }

  @override
  Future<void> setLocked(String userId, bool locked) async {
    final index = _accounts.indexWhere((item) => item.id == userId);
    final row = _accounts[index];
    _accounts[index] = AdminAccount(
      id: row.id,
      displayName: row.name,
      email: row.email,
      isLocked: locked,
    );
  }

  @override
  Future<Uint8List> downloadPhoto(AdminEntry entry) async =>
      (await rootBundle.load(entry.photoPath!)).buffer.asUint8List();
}
