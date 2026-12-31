import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/chat_repository.dart';
import '../models/chat_models.dart';

const chatBrandPrimary = Color(0xFF006B58);
const chatMintFill = Color(0xFFDCF9F1);
const chatTextPrimary = Color(0xFF14201E);
const chatTextMuted = Color(0xFF5A6B67);
const chatDivider = Color(0xFFE7EEEC);
const chatOnlineGreen = Color(0xFF22C55E);
const chatOfflineGray = Color(0xFF9CA3AF);
const chatUnreadRed = Color(0xFFD93025);

/// Ảnh đại diện đối phương hỗ trợ `assets/`, URL mạng và bucket riêng tư qua [ChatRepository].
class ChatAvatar extends StatefulWidget {
  const ChatAvatar({
    super.key,
    required this.name,
    this.avatarPath,
    this.repository,
    this.radius = 24,
    this.isOnline,
    this.statusDotKey,
  });

  final String name;
  final String? avatarPath;
  final ChatRepository? repository;
  final double radius;

  /// Khác `null` sẽ hiển thị chấm trạng thái hoạt động ở góc dưới phải avatar.
  final bool? isOnline;
  final Key? statusDotKey;

  @override
  State<ChatAvatar> createState() => _ChatAvatarState();
}

class _ChatAvatarState extends State<ChatAvatar> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _prepareFuture();
  }

  @override
  void didUpdateWidget(covariant ChatAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarPath != widget.avatarPath ||
        oldWidget.repository != widget.repository) {
      _prepareFuture();
    }
  }

  void _prepareFuture() {
    final path = widget.avatarPath?.trim();
    final repo = widget.repository;
    if (path == null ||
        path.isEmpty ||
        repo == null ||
        path.startsWith('http://') ||
        path.startsWith('https://') ||
        path.startsWith('assets/')) {
      _bytesFuture = null;
      return;
    }
    _bytesFuture = repo.downloadPartnerAvatar(path);
  }

  Widget _buildInitial() {
    final trimmed = widget.name.trim();
    final initial = trimmed.isEmpty
        ? 'U'
        : trimmed.characters.first.toUpperCase();
    return ColoredBox(
      color: chatMintFill,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: chatBrandPrimary,
            fontSize: widget.radius * 0.72,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.radius * 2;
    final path = widget.avatarPath?.trim();

    Widget content;
    if (path == null || path.isEmpty) {
      content = _buildInitial();
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      content = Image.network(
        path,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _buildInitial(),
      );
    } else if (path.startsWith('assets/')) {
      content = Image.asset(
        path,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _buildInitial(),
      );
    } else if (_bytesFuture != null) {
      content = FutureBuilder<Uint8List?>(
        future: _bytesFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              bytes == null ||
              bytes.isEmpty) {
            return _buildInitial();
          }
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _buildInitial(),
          );
        },
      );
    } else {
      content = _buildInitial();
    }

    final avatar = ClipOval(
      child: SizedBox.square(dimension: size, child: content),
    );
    final online = widget.isOnline;
    if (online == null) return avatar;

    final dotSize = widget.radius >= 24 ? 13.0 : 11.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Semantics(
            label: online ? 'Đang hoạt động' : 'Ngoại tuyến',
            child: Container(
              key: widget.statusDotKey,
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: online ? chatOnlineGreen : chatOfflineGray,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ảnh thu nhỏ món đồ hỗ trợ `assets/`, URL mạng và bucket riêng tư `unipass-listings`.
class ChatListingThumbnail extends StatefulWidget {
  const ChatListingThumbnail({
    super.key,
    this.coverPath,
    this.repository,
    this.size = 56,
    this.borderRadius = 12,
  });

  final String? coverPath;
  final ChatRepository? repository;
  final double size;
  final double borderRadius;

  @override
  State<ChatListingThumbnail> createState() => _ChatListingThumbnailState();
}

class _ChatListingThumbnailState extends State<ChatListingThumbnail> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _prepareFuture();
  }

  @override
  void didUpdateWidget(covariant ChatListingThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverPath != widget.coverPath ||
        oldWidget.repository != widget.repository) {
      _prepareFuture();
    }
  }

  void _prepareFuture() {
    final path = widget.coverPath?.trim();
    final repo = widget.repository;
    if (path == null ||
        path.isEmpty ||
        repo == null ||
        path.startsWith('http://') ||
        path.startsWith('https://') ||
        path.startsWith('assets/')) {
      _bytesFuture = null;
      return;
    }
    _bytesFuture = repo.downloadListingCover(path);
  }

  Widget _buildFallback() {
    return ColoredBox(
      color: const Color(0xFFEBF5F2),
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: widget.size * 0.44,
          color: chatBrandPrimary.withValues(alpha: 0.65),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.coverPath?.trim();

    Widget content;
    if (path == null || path.isEmpty) {
      content = _buildFallback();
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      content = Image.network(
        path,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _buildFallback(),
      );
    } else if (path.startsWith('assets/')) {
      content = Image.asset(
        path,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _buildFallback(),
      );
    } else if (_bytesFuture != null) {
      content = FutureBuilder<Uint8List?>(
        future: _bytesFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              bytes == null ||
              bytes.isEmpty) {
            return _buildFallback();
          }
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _buildFallback(),
          );
        },
      );
    } else {
      content = _buildFallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox.square(dimension: widget.size, child: content),
    );
  }
}

/// Nhãn trạng thái bài đăng đi kèm chữ rõ ràng (`Đã bán`, `Đã giữ chỗ`, `Đã gỡ`).
class ChatStatusChip extends StatelessWidget {
  const ChatStatusChip({super.key, required this.status});

  final ChatSaleStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      ChatSaleStatus.sold => (const Color(0xFFE7EEEC), const Color(0xFF43534F)),
      ChatSaleStatus.reserved => (
        const Color(0xFFFFF3CC),
        const Color(0xFF7A5600),
      ),
      ChatSaleStatus.removed => (
        const Color(0xFFFDECEC),
        const Color(0xFFA62626),
      ),
      ChatSaleStatus.active => (chatMintFill, chatBrandPrimary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
      ),
    );
  }
}
