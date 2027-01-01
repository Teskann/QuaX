import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/saved/saved_tab_order.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/ui/confirm.dart';
import 'package:quax/ui/list_sheet.dart';

/// Opens the sheet that picks the folders of a post. Checking a folder saves the post if needed.
Future<void> showSaveToFolderSheet(BuildContext context,
    {required String tweetId, String? userId, required Map<String, dynamic> content}) async {
  var savedModel = context.read<SavedTweetModel>();
  var folderModel = context.read<SavedTweetFolderModel>();

  await folderModel.listFolders();
  await HapticFeedback.lightImpact();

  if (!context.mounted) {
    return;
  }

  await showListSheet(
    context,
    (_) => _SaveToFolderSheet(
        tweetId: tweetId,
        userId: userId,
        content: content,
        savedModel: savedModel,
        folderModel: folderModel),
  );
}

class _SaveToFolderSheet extends StatelessWidget {
  final String tweetId;
  final String? userId;
  final Map<String, dynamic> content;
  final SavedTweetModel savedModel;
  final SavedTweetFolderModel folderModel;

  const _SaveToFolderSheet(
      {required this.tweetId,
      required this.userId,
      required this.content,
      required this.savedModel,
      required this.folderModel});

  Future<void> _saveToFolder(String folderId) => savedModel.saveToFolder(tweetId, userId, content, folderId);

  Future<void> _createFolderAndSave(BuildContext context) async {
    final folder = await showCreateFolderDialog(context, folderModel);
    if (folder != null) await _saveToFolder(folder.id);
  }

  @override
  Widget build(BuildContext context) {
    return ScopedBuilder<SavedTweetFolderModel, List<SavedTweetFolder>>(
      store: folderModel,
      onState: (context, folders) => ListSheet(
        title: L10n.of(context).save_to_folder,
        footer: ListTile(
          leading: const Icon(Icons.create_new_folder_outlined),
          title: Text(L10n.of(context).create_new_folder),
          onTap: () => _createFolderAndSave(context),
        ),
        children: [
          ScopedBuilder<SavedTweetModel, List<SavedTweet>>(
            store: savedModel,
            onState: (context, _) => _folderRows(
                foldersInTabOrder(folders, PrefService.of(context, listen: false).get(optionSavedTabOrder))),
          ),
        ],
      ),
    );
  }

  Widget _folderRows(List<SavedTweetFolder> folders) {
    final checkedIds = savedModel.folderIdsOf(tweetId);
    return Column(
      children: [
        for (final folder in folders)
          CheckboxListTile(
            contentPadding: checkboxSheetRowPadding,
            title: Text(folder.name),
            value: checkedIds.contains(folder.id),
            onChanged: (checked) =>
                checked! ? _saveToFolder(folder.id) : savedModel.removeFromFolder(tweetId, folder.id),
          ),
      ],
    );
  }
}

Future<SavedTweetFolder?> showCreateFolderDialog(BuildContext context, SavedTweetFolderModel folderModel,
    {SavedTweetFolder? existing}) {
  return showDialog<SavedTweetFolder>(
    context: context,
    builder: (_) => _EditFolderDialog(folderModel: folderModel, existing: existing),
  );
}

/// Confirms deletion of [folder]; on confirm, deletes it and reloads the saved list.
Future<void> showDeleteFolderDialog(
    BuildContext context, SavedTweetFolderModel folderModel, SavedTweetFolder folder) async {
  var savedModel = context.read<SavedTweetModel>();

  final l10n = L10n.of(context);
  final confirmed = await confirm(
    context,
    title: l10n.delete_folder,
    content: l10n.delete_folder_description,
    cancelLabel: l10n.cancel,
    confirmLabel: l10n.delete,
  );

  if (!confirmed) {
    return;
  }

  await folderModel.deleteFolder(folder.id);
  await savedModel.listSavedTweets();
}

class _EditFolderDialog extends StatefulWidget {
  final SavedTweetFolderModel folderModel;
  final SavedTweetFolder? existing;

  const _EditFolderDialog({required this.folderModel, this.existing});

  @override
  State<_EditFolderDialog> createState() => _EditFolderDialogState();
}

class _EditFolderDialogState extends State<_EditFolderDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    var name = _controller.text.trim();
    if (name.isEmpty) {
      return;
    }

    var existing = widget.existing;
    if (existing == null) {
      var folder = await widget.folderModel.createFolder(name);
      if (mounted) Navigator.pop(context, folder);
    } else {
      await widget.folderModel.updateFolder(existing.id, name);
      if (mounted) {
        Navigator.pop(context, existing.copyWith(name: name));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? L10n.of(context).create_new_folder : L10n.of(context).edit_folder),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: L10n.of(context).folder_name),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.of(context).cancel)),
        FilledButton(
            onPressed: _submit,
            child: Text(widget.existing == null ? L10n.of(context).create : L10n.of(context).save)),
      ],
    );
  }
}
