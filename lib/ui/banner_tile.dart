import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A tile with a banner, such as a community or a list. With no banner, it shows [icon].
class BannerTile extends StatelessWidget {
  final String? bannerUrl;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const BannerTile({
    super.key,
    required this.bannerUrl,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final banner = bannerUrl;
    return ListTile(
      leading: Skeleton.replace(
        replacement: const Bone.square(size: 48, uniRadius: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox.square(
            dimension: 48,
            child: banner == null ? Icon(icon) : ExtendedImage.network(banner, fit: BoxFit.cover),
          ),
        ),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}

/// A made-up [BannerTile], to draw as a skeleton.
class BannerTileSkeleton extends StatelessWidget {
  const BannerTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => BannerTile(
    bannerUrl: null,
    icon: Icons.groups,
    title: BoneMock.title,
    subtitle: BoneMock.subtitle,
    onTap: () {},
  );
}
