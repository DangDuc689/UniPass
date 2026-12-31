import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const maxAvatarBytes = 2 * 1024 * 1024;

// Dùng cùng kết quả để đặt đuôi tệp và MIME, không dựa vào tên ảnh trên máy.
String avatarExtension(Uint8List bytes) {
  if (bytes.length > maxAvatarBytes) {
    throw const FormatException('Ảnh tối đa 2 MiB.');
  }
  if (bytes.length >= 8) {
    final header = ByteData.sublistView(bytes);
    if (header.getUint32(0) == 0x89504e47 &&
        header.getUint32(4) == 0x0d0a1a0a) {
      return 'png';
    }
    if (header.getUint16(0) == 0xffd8 && bytes[2] == 0xff) return 'jpg';
  }
  throw const FormatException('Hãy chọn ảnh JPEG hoặc PNG.');
}

class StudentProfile {
  const StudentProfile(
    this.name,
    this.school,
    this.email,
    this.path,
    this.photo,
  );
  final String name;
  final String school;
  final String email;
  final String? path;
  final Uint8List? photo;
}

class ProfileService {
  ProfileService(this.userId);

  final String userId;
  static const _timeout = Duration(seconds: 15);
  SupabaseClient get _client => Supabase.instance.client;
  StorageFileApi get _bucket => _client.storage.from('unipass-avatars');

  String _email() {
    final user = _client.auth.currentUser;
    if (user == null || user.id != userId) throw StateError('Phiên đã đổi');
    return user.email ?? '';
  }

  Future<StudentProfile> read() async {
    final email = _email();
    final row = await _client
        .from('profiles')
        .select('display_name, school, avatar_url')
        .eq('id', userId)
        .single()
        .timeout(_timeout);
    final path = row['avatar_url'] as String?;
    Uint8List? photo;
    if (path != null && path.startsWith('$userId/')) {
      try {
        photo = await _bucket.download(path).timeout(_timeout);
      } catch (_) {
        // Mất ảnh không ngăn sinh viên xem và sửa thông tin chữ.
      }
    }
    return StudentProfile(
      row['display_name'] as String,
      row['school'] ?? '',
      email,
      path,
      photo,
    );
  }

  Future<void> _removePhoto(String? path) async {
    if (path == null || !path.startsWith('$userId/')) return;
    try {
      await _bucket.remove([path]).timeout(_timeout);
    } catch (_) {
      // Dọn tệp là bước phụ, không thay đổi kết quả ghi hồ sơ.
    }
  }

  Future<StudentProfile> save(
    StudentProfile old,
    String name,
    String school,
    Uint8List? photo,
  ) async {
    final email = _email();
    final trimmedSchool = school.trim();
    String? path = old.path;
    if (photo != null) {
      final extension = avatarExtension(photo);
      // Tên mới tránh ghi đè ảnh đang dùng nếu cập nhật hồ sơ thất bại.
      path = '$userId/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await _bucket
          .uploadBinary(
            path,
            photo,
            fileOptions: FileOptions(
              contentType: extension == 'png' ? 'image/png' : 'image/jpeg',
            ),
          )
          .timeout(_timeout);
    }
    _email();
    final Map<String, dynamic> row;
    try {
      row = await _client
          .from('profiles')
          .update({
            'display_name': name,
            'school': trimmedSchool.isEmpty ? null : trimmedSchool,
            if (photo != null) 'avatar_url': path,
          })
          .eq('id', userId)
          .select('display_name,school,avatar_url')
          .single()
          .timeout(_timeout);
    } on PostgrestException {
      // Database từ chối cập nhật. Không xóa ảnh mới nếu chỉ bị timeout
      // vì có thể máy chủ đã ghi thành công nhưng phản hồi chưa tới.
      if (photo != null) await _removePhoto(path);
      rethrow;
    }
    if (photo != null && old.path != path) await _removePhoto(old.path);
    if (row['avatar_url'] != path) return read();
    return StudentProfile(
      row['display_name'],
      row['school'] ?? '',
      email,
      path,
      photo ?? old.photo,
    );
  }
}

Future<Uint8List?> pickAvatar() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1024,
    maxHeight: 1024,
    imageQuality: 88,
    requestFullMetadata: false,
  );
  if (file == null) return null;
  if (await file.length() > maxAvatarBytes) {
    throw const FormatException('Ảnh tối đa 2 MiB.');
  }
  final bytes = await file.readAsBytes();
  avatarExtension(bytes);
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
  try {
    final frame = await codec.getNextFrame();
    frame.image.dispose();
  } finally {
    codec.dispose();
  }
  return bytes;
}
