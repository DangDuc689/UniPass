import 'package:material_ui/material_ui.dart';

import '../profile/favorite_button.dart';
import '../profile/saved_controller.dart';
import 'logic/explore_formatters.dart';
import 'models/explore_models.dart';
import 'widgets/explore_image.dart';

class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.listing,
    this.saved,
    this.onTap,
    this.now,
  });

  final ExploreListing listing;
  final SavedController? saved;
  final VoidCallback? onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final priceText = formatVnd(listing.price);
    final subtitle = formatListingCardSubtitle(listing, now: now);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExploreImage(imageUrl: listing.coverImageUrl),
                      if (saved != null && listing.isPubliclyActive)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: FavoriteButton(
                            controller: saved!,
                            listingId: listing.id,
                            ownerId: listing.sellerId,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                listing.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                priceText,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
