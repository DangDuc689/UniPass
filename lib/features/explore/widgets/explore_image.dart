import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../listings/data/supabase_listing_repository.dart';
import '../../listings/services/listing_image_uploader.dart';

/// Hiển thị ảnh sản phẩm an toàn cho ảnh local (`assets/`), ảnh mạng (`http(s)`),
/// ảnh lưu đệm cục bộ và ảnh trong bucket private Supabase (`unipass-listings`).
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
  Future<Uint8List?>? _privateImageFuture;

  @override
  void initState() {
    super.initState();
    _initPrivateImageFuture();
  }

  @override
  void didUpdateWidget(covariant ExploreImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _initPrivateImageFuture();
    }
  }

  void _initPrivateImageFuture() {
    final url = widget.imageUrl?.trim();
    if (url == null ||
        url.isEmpty ||
        url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('assets/') ||
        url.startsWith('mock://') ||
        url.startsWith('local://') ||
        url.startsWith('pending://')) {
      _privateImageFuture = null;
      return;
    }

    final cached = ListingLocalImageCache.get(url);
    if (cached != null && cached.isNotEmpty) {
      _privateImageFuture = null;
      return;
    }

    _privateImageFuture = _downloadPrivateListingImage(url);
  }

  Future<Uint8List?> _downloadPrivateListingImage(String path) async {
    SupabaseClient? client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return null;
    }

    try {
      final bytes = await client.storage
          .from(kListingsStorageBucket)
          .download(path)
          .timeout(const Duration(seconds: 12));
      if (bytes.isNotEmpty) {
        ListingLocalImageCache.put(path, bytes);
      }
      return bytes;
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

    final cached = ListingLocalImageCache.get(url);
    if (cached != null && cached.isNotEmpty) {
      return Image.memory(
        cached,
        fit: widget.fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const _ExploreImageFallback(),
      );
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

    if (_privateImageFuture != null) {
      return FutureBuilder<Uint8List?>(
        future: _privateImageFuture,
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

    return const _ExploreImageFallback();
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
