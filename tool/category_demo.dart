// Chạy thử riêng #7, không thay đổi main.dart hay điều hướng của A.
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/categories/category_admin_tab.dart';
import 'package:unipass/features/categories/data/category_repository.dart';
import 'package:unipass/features/categories/widgets/category_theme.dart';

void main() => runApp(CategoryDemo(repository: InMemoryCategoryRepository()));

class CategoryDemo extends StatelessWidget {
  const CategoryDemo({super.key, required this.repository});
  final CategoryRepository repository;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: categoryTheme(),
    home: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Stack(
                            children: [
                              Icon(
                                Icons.import_contacts_rounded,
                                color: evergreen,
                                size: 32,
                              ),
                              Positioned(
                                right: 3,
                                top: 1,
                                child: Icon(
                                  Icons.bookmark,
                                  color: Color(0xFFF6C945),
                                  size: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'UniPass',
                            style: TextStyle(
                              color: evergreen,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: mint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 8,
                              ),
                              child: Text(
                                'Quản trị',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: evergreen,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Icon(Icons.logout_rounded, color: muted),
                ],
              ),
            ),
            // Khung xem trước của Stitch 21. Các tab còn lại thuộc #8.
            const DefaultTabController(
              length: 3,
              initialIndex: 2,
              child: IgnorePointer(
                child: TabBar(
                  labelColor: evergreen,
                  unselectedLabelColor: muted,
                  labelStyle: TextStyle(
                    fontFamily: 'Be Vietnam Pro',
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  tabs: [
                    Tab(text: 'Tin đăng'),
                    Tab(text: 'Tài khoản'),
                    Tab(text: 'Danh mục'),
                  ],
                ),
              ),
            ),
            Expanded(child: CategoryAdminTab(repository: repository)),
          ],
        ),
      ),
    ),
  );
}
