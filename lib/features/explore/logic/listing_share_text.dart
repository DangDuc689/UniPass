import '../models/explore_models.dart';
import 'listing_link.dart';

/// Sao chép và chia sẻ cùng một đường dẫn, không kèm thông tin người đăng.
String buildListingShareText(ExploreListing listing) =>
    buildListingLink(listing.id).toString();
