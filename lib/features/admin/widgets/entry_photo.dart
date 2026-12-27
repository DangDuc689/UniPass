import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';
import '../data/admin_repository.dart';

/// Tải ảnh bằng phiên hiện hành. Không tạo URL công khai cho bucket riêng.
class EntryPhoto extends StatefulWidget {
  const EntryPhoto({super.key, required this.entry, required this.repository});
  final AdminEntry entry;
  final AdminRepository repository;

  @override
  State<EntryPhoto> createState() => _EntryPhotoState();
}

class _EntryPhotoState extends State<EntryPhoto> {
  Future<Uint8List>? _load() => widget.entry.photoPath == null
      ? null
      : widget.repository.downloadPhoto(widget.entry);
  late Future<Uint8List>? _photo = _load();

  @override
  void didUpdateWidget(EntryPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.photoPath != widget.entry.photoPath ||
        oldWidget.repository != widget.repository) {
      _photo = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.entry is AdminAccount;
    final size = account ? 46.0 : 56.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(account ? size : 14),
      child: SizedBox.square(
        dimension: size,
        child: FutureBuilder<Uint8List>(
          future: _photo,
          builder: (context, snapshot) {
            final fallback = ColoredBox(
              color: mint,
              child: Center(
                child: account && widget.entry.name.isNotEmpty
                    ? Text(
                        widget.entry.name.characters.first.toUpperCase(),
                        style: const TextStyle(
                          color: evergreen,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : const Icon(Icons.sell_outlined, color: evergreen),
              ),
            );
            if (snapshot.connectionState != ConnectionState.done ||
                !snapshot.hasData) {
              return fallback;
            }
            return Image.memory(
              snapshot.requireData,
              fit: BoxFit.cover,
              cacheWidth: 180,
              errorBuilder: (_, _, _) => fallback,
            );
          },
        ),
      ),
    );
  }
}
