import '../../listings/data/listing_repository.dart';
import '../../listings/models/listing_models.dart';
import '../logic/explore_query_engine.dart';
import '../models/explore_models.dart';
import 'explore_repository.dart';

/// Adapter nối màn Khám phá & Chi tiết tin sang [ListingRepository] dùng chung
/// (bao gồm [SupabaseListingRepository] và [InMemoryListingRepository]).
class ListingExploreRepository implements ExploreRepository {
  ListingExploreRepository(this.listingRepository);

  final ListingRepository listingRepository;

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
    final mapped = listings.map(_toExploreListing).toList();
    return filterAndSortListings(mapped, filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    final listing = await listingRepository.getListingById(listingId);
    if (listing == null) return null;
    return _toExploreListing(listing);
  }

  ExploreListing _toExploreListing(Listing listing) {
    final displayName = listing.ownerName.trim();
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
      sellerName: displayName.isEmpty ? 'Người bán' : displayName,
      sellerSchool: listing.ownerSchool,
      saleStatus: ExploreSaleStatus.fromCode(listing.saleStatus.code),
      isHiddenByAdmin: listing.isHiddenByAdmin,
      createdAt: listing.createdAt,
    );
  }
}
