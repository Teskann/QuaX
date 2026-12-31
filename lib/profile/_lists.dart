import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/lists/x_list_tile.dart';
import 'package:quax/ui/banner_tile.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/paging.dart';

/// The public lists [user] made or follows.
class ProfileLists extends StatefulWidget {
  final UserWithExtra user;

  const ProfileLists({super.key, required this.user});

  @override
  State<ProfileLists> createState() => _ProfileListsState();
}

class _ProfileListsState extends State<ProfileLists> {
  late final _paging = CursorPagingController<String, XList>(
    (cursor) => Twitter.getUserLists(widget.user.idStr!, cursor: cursor),
  );

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async => _paging.pagingController.refresh(),
    child: PagedResults<XList>(
      controller: _paging.pagingController,
      itemBuilder: (_, list) => XListTile(list: list),
      skeleton: const BannerTileSkeleton(),
      errorPrefix: (l10n) => l10n.unable_to_load_the_lists,
      errorScreenName: widget.user.screenName,
      emptyWidget: _NoLists(screenName: widget.user.screenName ?? ''),
    ),
  );
}

class _NoLists extends StatelessWidget {
  final String screenName;

  const _NoLists({required this.screenName});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: StatusCard(
      icon: Icons.list_alt,
      title: L10n.of(context).no_lists_title(screenName),
      details: L10n.of(context).no_lists_message,
      actions: const [],
      level: StatusLevel.info,
    ),
  );
}
