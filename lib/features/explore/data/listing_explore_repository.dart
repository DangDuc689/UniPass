import 'package:supabase_flutter/supabase_flutter.dart';

import '../../listings/data/listing_repository.dart';
import '../../listings/models/listing_models.dart';
import '../logic/explore_query_engine.dart';
import '../models/explore_models.dart';
import 'explore_repository.dart';

/// Adapter nối màn Khám phá & Chi tiết tin sang [ListingRepository] dùng chung
/// (bao gồm [SupabaseListingRepository] và [InMemoryListingRepository]).
class ListingExploreRepository implements ExploreRepository {
  ListingExploreRepository(this.listingRepository, {this.client});

  static const _sellerRpcTimeout = Duration(seconds: 12);

  final ListingRepository listingRepository;
  final SupabaseClient? client;

  @override
  Future<List<ExploreCategory>> getActiveCategories() async {
    final categories = await listingRepository.getActiveCategories();
    return List<ExploreCategory>.unmodifiable([
      for (final item in categories)
        ExploreCategory(id: item.id, label: item.label),
    ]);
  }

  @override
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  }) async {
    final listings = await listingRepository.getPublicListings();
    final sellers = await _loadMissingSellers(listings);
    final mapped = listings
        .map((item) => _toExploreListing(item, sellers[item.id]))
        .toList();
    return filterAndSortListings(mapped, filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    final listing = await listingRepository.getListingById(listingId);
    if (listing == null) return null;
    final sellers = await _loadMissingSellers([listing]);
    return _toExploreListing(listing, sellers[listing.id]);
  }

  @override
  Future<int?> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    return listingRepository.recordListingView(
      listingId,
      viewerUserId: viewerUserId,
    );
  }

  Future<Map<String, ({String name, String? school})>> _loadMissingSellers(
    List<Listing> listings,
  ) async {
    final supabase = client;
    if (supabase == null || listings.isEmpty) return const {};
    final missingIds = [
      for (final item in listings)
        if (item.ownerName.trim().isEmpty) item.id,
    ];
    if (missingIds.isEmpty) return const {};

    try {
      final result = await supabase
          .rpc<dynamic>(
            'public_listing_sellers',
            params: {'target_listing_ids': missingIds},
          )
          .timeout(_sellerRpcTimeout);
      if (result is! List) return const {};

      final sellers = <String, ({String name, String? school})>{};
      for (final raw in result) {
        if (raw is! Map) continue;
        final id = raw['listing_id']?.toString();
        if (id == null || id.isEmpty) continue;
        final name = (raw['seller_name']?.toString() ?? '').trim();
        sellers[id] = (
          name: name.isEmpty ? 'Người bán' : name,
          school: raw['seller_school']?.toString(),
        );
      }
      return sellers;
    } catch (_) {
      return const {};
    }
  }

  ExploreListing _toExploreListing(
    Listing listing, [
    ({String name, String? school})? seller,
  ]) {
    final displayName = listing.ownerName.trim();
    final sellerName = displayName.isNotEmpty
        ? displayName
        : (seller?.name ?? 'Người bán');
    final sellerSchool =
        listing.ownerSchool != null && listing.ownerSchool!.trim().isNotEmpty
        ? listing.ownerSchool
        : seller?.school;

    return ExploreListing(
      id: listing.id,
      postType: ExplorePostType.fromCode(listing.postType.code),
      title: listing.title,
      categoryId: listing.categoryId,
      price: listing.price,
      condition: ExploreListingCondition.fromCode(listing.condition.code),
      description: listing.description,
      imageUrls: listing.imageUrls,
      sellerId: listing.ownerId,
      sellerName: sellerName,
      sellerSchool: sellerSchool,
      saleStatus: ExploreSaleStatus.fromCode(listing.saleStatus.code),
      isHiddenByAdmin: listing.isHiddenByAdmin,
      viewCount: listing.viewCount,
      createdAt: listing.createdAt,
    );
  }
}
