import 'package:quax/space/space.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A made-up space, to draw as a skeleton.
final placeholderSpace = Space(
  id: '',
  title: BoneMock.chars(40),
  state: SpaceState.ended,
  hosts: [_user],
  speakers: List.filled(7, _user),
);

final _user = SpaceUser(name: BoneMock.name, screenName: BoneMock.name);
