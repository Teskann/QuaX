import 'package:dart_twitter_api/api/trends/data/trend_location.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/trends/trends_model.dart';
import 'package:provider/provider.dart';
import 'package:quax/ui/page_tab_bar.dart';

class TrendsTabBar extends StatefulWidget {
  const TrendsTabBar({super.key});

  @override
  State<TrendsTabBar> createState() => _TrendsTabBarState();
}

class _TrendsTabBarState extends State<TrendsTabBar> with TickerProviderStateMixin {
  late TabController _tabController;
  late final Disposer _stopObservingLocations;

  List<Widget> _tabs = [];

  @override
  void initState() {
    super.initState();
    var model = context.read<UserTrendLocationModel>();
    model.loadTrendLocation();

    _tabs = [];
    _tabController = getController();

    _stopObservingLocations = model.observer(
      onState: (state) {
        _tabs = getTabs(state.locations, onDelete: (location) async => await model.remove(location));
        _tabController.dispose();
        _tabController = getController();
        _tabController.index = state.indexOfActive;
        setState(() {});
      },
    );
  }

  List<Widget> getTabs(List<TrendLocation> locations, {required Function(TrendLocation) onDelete}) {
    _tabs.clear();
    return [
      ...locations.map((location) {
        return _LocationTab(location, onDelete: (location) => onDelete(location));
      }),
    ];
  }

  TabController getController() => TabController(length: _tabs.length, vsync: this);

  @override
  Widget build(BuildContext context) {
    var model = context.read<UserTrendLocationModel>();

    return ScopedBuilder<UserTrendLocationModel, UserTrendLocations>(
      store: context.read<UserTrendLocationModel>(),
      onState: (context, state) {
        return PageTabBar(
          controller: _tabController,
          onTap: (index) async {
            await model.change(state.locations[index]);
          },
          labels: _tabs,
        );
      },
    );
  }

  @override
  void dispose() {
    _stopObservingLocations();
    _tabController.dispose();
    super.dispose();
  }
}

class _LocationTab extends StatelessWidget {
  final TrendLocation location;
  final Function(TrendLocation) onDelete;

  const _LocationTab(this.location, {required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () async {
        if (await removeTab(context, location)) {
          onDelete(location);
        }
      },
      behavior: HitTestBehavior.opaque,
      // As high as the tab, so that a long press anywhere on it works
      child: Center(widthFactor: 1, child: Text(location.name!)),
    );
  }

  Future<bool> removeTab(BuildContext context, TrendLocation location) async {
    bool delete = false;

    if (location.woeid != 1) {
      delete =
          await showMenu<bool>(
            context: context,
            position: _calcPosition(context),
            items: [PopupMenuItem(height: menuItemHeight, value: true, child: Text(L10n.of(context).delete))],
          ) ??
          false;
    }
    return delete;
  }

  RelativeRect _calcPosition(BuildContext context) {
    final RenderBox tab = context.findRenderObject()! as RenderBox;
    final RenderBox overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;

    return RelativeRect.fromRect(
      Rect.fromPoints(
        tab.localToGlobal(Offset.zero, ancestor: overlay),
        tab.localToGlobal(tab.size.bottomRight(Offset.zero) + Offset.zero, ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
  }
}
