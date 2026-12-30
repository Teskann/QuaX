import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/skeleton.dart';

/// Shows what [store] loaded, while the skeleton of [onLoading] fades out over it.
class SkeletonBuilder<S extends BaseStore<T>, T> extends StatelessWidget {
  final S store;
  final WidgetBuilder onLoading;
  final Widget Function(BuildContext context, dynamic error) onError;
  final Widget Function(BuildContext context, T state) onState;

  const SkeletonBuilder({
    super.key,
    required this.store,
    required this.onLoading,
    required this.onError,
    required this.onState,
  });

  @override
  Widget build(BuildContext context) => ScopedBuilder<S, T>(
    store: store,
    onLoading: (context) => FadeFromSkeleton(loading: true, child: onLoading(context)),
    onError: (context, error) => FadeFromSkeleton(loading: false, child: onError(context, error)),
    onState: (context, state) {
      // ScopedBuilder forgets the error of a load that failed before it was mounted
      final error = store.triple.error;
      return FadeFromSkeleton(loading: false, child: error == null ? onState(context, state) : onError(context, error));
    },
  );
}
