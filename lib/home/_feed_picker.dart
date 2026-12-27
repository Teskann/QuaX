import 'package:material_ui/material_ui.dart';
import 'package:quax/home/home_feeds.dart';
import 'package:quax/subscriptions/group_appearance.dart';
import 'package:quax/ui/list_sheet.dart';

/// The name of the feed shown on the home page, which opens the list of the others.
class FeedPicker extends StatelessWidget {
  final List<HomeFeed> feeds;
  final HomeFeed shown;
  final ValueChanged<HomeFeed> onPicked;

  const FeedPicker({super.key, required this.feeds, required this.shown, required this.onPicked});

  Future<void> _pick(BuildContext context) async {
    final picked = await showListSheet<HomeFeed>(context, (_) => _FeedsSheet(feeds: feeds, shown: shown));
    if (picked != null && context.mounted) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _pick(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(shown.name, overflow: TextOverflow.ellipsis)),
            Icon(Icons.expand_more, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    ),
  );
}

class _FeedsSheet extends StatelessWidget {
  final List<HomeFeed> feeds;
  final HomeFeed shown;

  const _FeedsSheet({required this.feeds, required this.shown});

  @override
  Widget build(BuildContext context) => ListSheet(
    children: [for (final feed in feeds) _FeedTile(feed: feed, selected: feed.id == shown.id)],
  );
}

class _FeedTile extends StatelessWidget {
  final HomeFeed feed;
  final bool selected;

  const _FeedTile({required this.feed, required this.selected});

  @override
  Widget build(BuildContext context) {
    final tone = groupTone(context, feed.color);
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(6)),
        child: Icon(feed.icon, size: 20, color: tone.foreground),
      ),
      title: Text(feed.name),
      trailing: selected ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary) : null,
      onTap: () => Navigator.pop(context, feed),
    );
  }
}
