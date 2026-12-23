import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/release_notes/release_notes.dart';
import 'package:quax/release_notes/release_notes_card.dart';
import 'package:quax/release_notes/release_notes_model.dart';

/// The notes of the releases the user has not hidden yet, at the top of a feed.
class ReleaseNotesBanner extends StatelessWidget {
  const ReleaseNotesBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.read<ReleaseNotesModel?>();
    if (model == null) return const SizedBox.shrink();
    return ScopedBuilder<ReleaseNotesModel, List<ReleaseNote>>(
      store: model,
      onState: (_, releases) =>
          releases.isEmpty ? const SizedBox.shrink() : ReleaseNotesCard(releases: releases, onHide: model.hide),
    );
  }
}
