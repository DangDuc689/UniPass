/// Bài đăng tham chiếu [id]. Đổi tên hoặc ẩn danh mục không đổi mã này.
class Category {
  const Category({
    required this.id,
    required this.label,
    this.isHidden = false,
  });

  final String id;
  final String label;
  final bool isHidden;

  static String? validateId(String? value) {
    if (value == null ||
        !RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$').hasMatch(value.trim())) {
      return 'Bắt đầu bằng a–z hoặc 0–9. Tối đa 40 ký tự, có thể dùng _ và -.';
    }
    return null;
  }

  static String? validateLabel(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập tên danh mục.';
    }
    if (value.trim().length > 60) return 'Tên danh mục tối đa 60 ký tự.';
    return null;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'label': label,
    'isHidden': isHidden,
  };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    label: json['label'] as String,
    isHidden: json['isHidden'] as bool,
  );
}
