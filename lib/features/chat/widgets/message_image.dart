import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/chat_repository.dart';
import 'chat_photo.dart';

/// Giữ lần tải hiện tại khi người dùng gõ chữ hoặc presence thay đổi.
class MessageImage extends StatefulWidget {
  const MessageImage({super.key, required this.repository, required this.path});

  final ChatRepository repository;
  final String path;

  @override
  State<MessageImage> createState() => _MessageImageState();
}

class _MessageImageState extends State<MessageImage> {
  late Future<Uint8List> _download = _load();

  Future<Uint8List> _load() => widget.repository.downloadChatImage(widget.path);

  @override
  void didUpdateWidget(MessageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.repository != widget.repository) {
      _download = _load();
    }
  }

  void _open(Uint8List bytes) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            leading: const CloseButton(),
          ),
          body: SizedBox.expand(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Widget _retry() => Center(
    child: TextButton.icon(
      onPressed: () => setState(() => _download = _load()),
      icon: const Icon(Icons.refresh),
      label: const Text('Tải lại ảnh'),
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    width: 230,
    height: 180,
    color: chatMintFill,
    child: FutureBuilder<Uint8List>(
      future: _download,
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) return _retry();
        return GestureDetector(
          onTap: () => _open(bytes),
          child: Image.memory(
            bytes,
            semanticLabel: 'Mở ảnh toàn màn hình',
            cacheWidth: 500,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _retry(),
          ),
        );
      },
    ),
  );
}
