part of 'file_explorer.dart';

/// New folder and rename sheets, and the name checks they share.
extension ExplorerNameActions on FileExplorerPageState {
  /// Asks for a name and creates the folder in the current folder.
  Future<String?> showNewFolderSheet() async {
    final dir = controller.getCurrentPath;
    final suggested = await generateUniqueFolderName(context, dir);
    if (!mounted) return null;

    final l10n = AppLocalizations.of(context)!;
    final repository = context.read<FileRepository>();

    final name = await showNameSheet(
      context,
      title: l10n.newFolder,
      initialName: suggested,
      showBack: true,
      showClear: true,
      fieldKey: const ValueKey('new_folder_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onSave: (name) async {
        final error = await _nameError(l10n, dir, name);
        if (error != null) return error;
        try {
          await repository.createFolder(dir, name);
          return null;
        } catch (_) {
          return l10n.createFolderFailed;
        }
      },
    );
    if (name == null) return null;

    await controller.reload();
    return p.join(dir, name);
  }

  /// Asks for a new name for [initialName] and renames it.
  Future<String?> showRenameSheet({required String initialName}) async {
    final dir = controller.getCurrentPath;
    final oldPath = p.join(dir, initialName);
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<FilesBloc>();
    final isDir = AppFileSystem.instance.isDirectorySync(oldPath);

    // Highlights the item while it is being renamed.
    controller.markNewFolder(oldPath);

    final newName = await showNameSheet(
      context,
      title: l10n.rename,
      initialName: initialName,
      showBack: true,
      showClear: true,
      selectBaseName: !isDir,
      fieldKey: const ValueKey('rename_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onChanged: (value) => controller.setLiveRename(oldPath, value),
      onSave: (name) async {
        if (name == initialName) return null;
        return _nameError(l10n, dir, name);
      },
    );

    controller.clearLiveRename();
    controller.clearNewFolder();

    if (newName == null || newName == initialName) return newName;

    bloc.add(
      Rename(oldPath: oldPath, newName: newName, controller: controller),
    );

    if (mounted) {
      showAppSnackbar(
        context,
        l10n.renamed,
        actionLabel: l10n.undo.toUpperCase(),
        onAction:
            () => _undoRename(bloc, l10n, p.join(dir, newName), initialName),
      );
    }
    return newName;
  }

  /// Renames [path] back to [originalName] if that name is still free.
  Future<void> _undoRename(
    FilesBloc bloc,
    AppLocalizations l10n,
    String path,
    String originalName,
  ) async {
    final error = await _nameError(l10n, p.dirname(path), originalName);
    if (error != null) {
      if (mounted) showAppSnackbar(context, error);
      return;
    }
    bloc.add(
      Rename(oldPath: path, newName: originalName, controller: controller),
    );
  }

  /// Why [name] can't be used in [dir], or null if it can.
  Future<String?> _nameError(AppLocalizations l10n, String dir, String name) =>
      nameErrorIn(l10n, dir, name);

  /// Why [name] isn't a valid file name, or null if it is.
  String? _invalidNameError(AppLocalizations l10n, String name) =>
      invalidNameError(l10n, name);
}
