import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/paging.dart';

/// What a list that loads page by page shows for its items, its loads, its errors and when it is empty.
PagedChildBuilderDelegate<T> pagedBuilderDelegate<T>({
  required ItemWidgetBuilder<T> itemBuilder,
  required Widget firstPageSkeleton,
  required Widget newPageSkeleton,
  required ErrorPrefix firstPageErrorPrefix,
  required ErrorPrefix newPageErrorPrefix,
  String? errorScreenName,
  required VoidCallback onRetry,
  required Widget empty,
}) => PagedChildBuilderDelegate(
  itemBuilder: itemBuilder,
  firstPageProgressIndicatorBuilder: (_) => firstPageSkeleton,
  newPageProgressIndicatorBuilder: (_) => newPageSkeleton,
  firstPageErrorIndicatorBuilder: (_, error) => FullPageErrorWidget(
    error: pagingErrorOf(error)?.error,
    stackTrace: pagingErrorOf(error)?.stackTrace,
    prefix: firstPageErrorPrefix,
    screenName: errorScreenName,
    onRetry: onRetry,
  ),
  newPageErrorIndicatorBuilder: (_, error) => ErrorCard(
    error: pagingErrorOf(error)?.error,
    stackTrace: pagingErrorOf(error)?.stackTrace,
    prefix: newPageErrorPrefix,
    screenName: errorScreenName,
    onRetry: onRetry,
  ),
  noItemsFoundIndicatorBuilder: (_) => empty,
);

/// A list that loads its items page by page, with an error card when a page fails.
class PagedResults<T> extends StatelessWidget {
  final PagingController<int, T> controller;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget? separator;
  final Widget skeleton;

  /// The outline of the whole first page, by default [skeleton] over and over.
  final Widget? firstPageSkeleton;
  final ErrorPrefix errorPrefix;

  /// By default the same as [errorPrefix].
  final ErrorPrefix? newPageErrorPrefix;
  final String? errorScreenName;

  /// By default, tells there are no results.
  final String? emptyMessage;

  /// What shows when there are no items, instead of [emptyMessage].
  final Widget? emptyWidget;

  const PagedResults({
    super.key,
    required this.controller,
    required this.itemBuilder,
    this.separator,
    required this.skeleton,
    this.firstPageSkeleton,
    required this.errorPrefix,
    this.newPageErrorPrefix,
    this.errorScreenName,
    this.emptyMessage,
    this.emptyWidget,
  }) : assert(emptyMessage == null || emptyWidget == null);

  @override
  Widget build(BuildContext context) {
    return PagingListener<int, T>(
      controller: controller,
      builder: (context, state, fetchNextPage) => FadeFromSkeleton(
        loading: state.status == PagingStatus.loadingFirstPage,
        child: PagedListView<int, T>.separated(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          state: state,
          fetchNextPage: fetchNextPage,
          separatorBuilder: (_, _) => separator ?? const SizedBox.shrink(),
          addAutomaticKeepAlives: false,
          builderDelegate: pagedBuilderDelegate(
            itemBuilder: (context, item, _) => itemBuilder(context, item),
            firstPageSkeleton: firstPageSkeleton ?? SkeletonPage(skeleton),
            newPageSkeleton: LoadingSkeleton(child: skeleton),
            firstPageErrorPrefix: errorPrefix,
            newPageErrorPrefix: newPageErrorPrefix ?? errorPrefix,
            errorScreenName: errorScreenName,
            onRetry: fetchNextPage,
            empty: emptyWidget ?? Center(child: Text(emptyMessage ?? L10n.of(context).no_results)),
          ),
        ),
      ),
    );
  }
}
