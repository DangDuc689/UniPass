import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hiển thị ảnh sản phẩm an toàn cho ảnh local (`assets/`), ảnh mạng (`http(s)`),
/// đường dẫn bucket riêng `unipass-listings` và fallback khi ảnh lỗi.
class ExploreImage extends StatefulWidget {
  const ExploreImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
  });

  final String? imageUrl;
  final BoxFit fit;

  @override
  State<ExploreImage> createState() => _ExploreImageState();
}

class _ExploreImageState extends State<ExploreImage> {
  static const _listingsBucket = 'unipass-listings';
  static final Map<String, Uint8List> _storageCache = {};

  Future<Uint8List?>? _storageFuture;

  @override
  void initState() {
    super.initState();
    _prepareStorageLoad();
  }

  @override
  void didUpdateWidget(covariant ExploreImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _prepareStorageLoad();
    }
  }

  void _prepareStorageLoad() {
    final url = widget.imageUrl?.trim();
    if (url == null ||
        url.isEmpty ||
        url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('assets/')) {
      _storageFuture = null;
      return;
    }

    final cached = _storageCache[url];
    if (cached != null && cached.isNotEmpty) {
      _storageFuture = null;
      return;
    }

    _storageFuture = _downloadFromStorage(url);
  }

  Future<Uint8List?> _downloadFromStorage(String path) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) return null;
      final bytes = await client.storage
          .from(_listingsBucket)
          .download(path)
          .timeout(const Duration(seconds: 12));
      if (bytes.isNotEmpty) {
        _storageCache[path] = bytes;
        return bytes;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl?.trim();
    if (url == null || url.isEmpty) {
      return const _ExploreImageFallback();
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: widget.fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const _ExploreImageFallback(isLoading: true);
        },
      );
    }

    if (url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: widget.fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
      );
    }

    final cached = _storageCache[url];
    if (cached != null && cached.isNotEmpty) {
      return Image.memory(
        cached,
        fit: widget.fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
      );
    }

    final future = _storageFuture;
    if (future == null) {
      return const _ExploreImageFallback();
    }

    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _ExploreImageFallback(isLoading: true);
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return const _ExploreImageFallback();
        }
        return Image.memory(
          bytes,
          fit: widget.fit,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const _ExploreImageFallback(),
        );
      },
    );
  }
}

class _ExploreImageFallback extends StatelessWidget {
  const _ExploreImageFallback({this.isLoading = false});

  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: const Color(0xFFEBF5F2),
      child: Center(
        child: isLoading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: colors.primary,
                ),
              )
            : Icon(
                Icons.image_outlined,
                size: 32,
                color: colors.primary.withValues(alpha: 0.45),
              ),
      ),
    );
  }
}
