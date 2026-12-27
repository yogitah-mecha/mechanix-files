part of 'file_explorer.dart';

/// Copy, cut, move and paste in the explorer, and their error sheets.
extension ExplorerMoveActions on FileExplorerPageState {
  /// Shows the no-space or no-permission sheet; false for other errors.
  bool _showOperationError(
    AppLocalizations l10n,
    FileOperationError failure,
  ) {
    final copying = failure.operation == FileOperation.copy;
    if (failure.replacesSource) {
      showAppSnackbar(
        context,
        l10n.cantReplaceHolder(p.basename(failure.path ?? '')),
      );
      return true;
    }
    switch (failure.kind) {
      case FileErrorKind.noSpace:
        showNotEnoughSpaceSheet(
          context,
          destination: failure.destination,
          needed: failure.needed,
          space: failure.space,
          onTrashClosed: controller.reload,
        );
        return true;
      case FileErrorKind.noPermission:
        final name = p.basename(failure.path ?? '');
        showNotAllowedSheet(
          context,
          title: switch (failure.failedEnd) {
            TransferEnd.destination =>
              copying ? l10n.cantCopyHere : l10n.cantMoveHere,
            TransferEnd.source =>
              copying ? l10n.cantOpenNamed(name) : l10n.cantMoveNamed(name),
          },
        );
        return true;
      case FileErrorKind.other:
        return false;
    }
  }

  /// Copies [items] (default: the selection) to the clipboard.
  void handleCopy([List<String>? items]) {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    context.read<FilesBloc>().add(StartCopyMode(paths));
    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;
    showAppSnackbar(
      context,
      AppLocalizations.of(context)!.readyToPaste(paths.length),
    );
  }

  /// Cuts [items] (default: the selection), to move with ⋮ → Paste.
  void handleCut([List<String>? items]) {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    context.read<FilesBloc>().add(StartMoveMode(paths));
    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;
    showAppSnackbar(
      context,
      AppLocalizations.of(context)!.readyToPaste(paths.length),
    );
  }

  /// Moves the selection into a new folder.
  Future<void> handleNewFolderWithSelection() async {
    final paths = selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final bloc = context.read<FilesBloc>();
    modeNotifier.value = ExplorerMode.moving;
    bloc.add(StartMoveMode(paths));
    await bloc.stream
        .firstWhere((s) => s.isMoveMode)
        .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
    clearSelection();
    if (!mounted) return;

    await handleCreateFolderWithItems();

    // Dismissed: leave move mode again.
    if (mounted && bloc.state.isMoveMode) {
      bloc.add(CancelMoveMode());
      modeNotifier.value = ExplorerMode.browsing;
    }
  }

  /// Moves [items] (default: the selection) to a folder picked in Move to.
  Future<void> handleMoveWithPicker([List<String>? items]) async {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<FilesBloc>();

    final destination = await showFolderPickerSheet(
      context,
      title: l10n.moveTo,
      items: paths,
      showHiddenFiles: controller.showHiddenFiles,
    );
    if (destination == null || !mounted) return;

    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;

    final completer = Completer<void>();
    final bar = PasteProgressBar(
      context,
      (percent) => l10n.movingItems(paths.length, percent),
    );
    bloc.add(
      Move(
        sourcePaths: paths,
        destinationPath: destination,
        completer: completer,
        progress: bar.progress,
      ),
    );

    // With conflicts, the listener shows the result.
    final outcome = await waitForPaste(bloc, completer);
    final cancelled = bar.cancelled;
    bar.close();
    if (!mounted || outcome == PasteOutcome.conflicts) return;
    // Failed: the error listener shows it.
    await controller.reload();
    if (outcome == PasteOutcome.failed || !mounted) return;
    if (cancelled) {
      showAppSnackbar(context, l10n.moveCancelled);
    } else {
      showMovedSnackbar(paths.length, destination);
    }
  }

  /// "3 items moved to Documents", with VIEW opening [destination].
  void showMovedSnackbar(int count, String destination) {
    final l10n = AppLocalizations.of(context)!;
    showAppSnackbar(
      context,
      l10n.itemsMovedTo(count, p.basename(destination)),
      actionLabel: l10n.view.toUpperCase(),
      onAction: () {
        // From search, VIEW leaves it for the destination folder.
        _closeSearch();
        controller.openDirectory(AppFileSystem.instance.directory(destination));
      },
    );
  }

  void handleSingleItemMove(String moveFilepath) {
    modeNotifier.value = ExplorerMode.moving;
    context.read<FilesBloc>().add(StartMoveMode([moveFilepath]));
  }

  Future<void> handlePaste() async {
    await PasteHandler.handlePaste(
      context: context,
      state: context.read<FilesBloc>().state,
      controller: controller,
      reload: reload,
    );
  }

  Future<void> handleCreateFolderWithItems([String moveFilepath = '']) async {
    final filesState = context.read<FilesBloc>().state;

    final hasSinglePath = moveFilepath.isNotEmpty;
    final hasMoveItems = filesState.movedPaths.isNotEmpty;

    if (!hasSinglePath && !hasMoveItems) {
      return;
    }

    // Ask for a name and create the folder
    final folderPath = await showNewFolderSheet();
    if (folderPath == null || !mounted) return;

    final previousPath = controller.getCurrentPath;

    // Open newly created folder
    await controller.openDirectory(
      AppFileSystem.instance.directory(folderPath),
    );

    if (!mounted) return;

    // Paste inside it
    await PasteHandler.handlePaste(
      context: context,
      state: filesState,
      controller: controller,
      reload: reload,
      moveFilepath: moveFilepath,
      // "3 items moved to <new folder>" with VIEW, as in Move to.
      onMoved: (count) => showMovedSnackbar(count, folderPath),
    );

    // Restore previous location
    await controller.openDirectory(
      AppFileSystem.instance.directory(previousPath),
    );

    reload();

    if (!mounted) return;

    final bloc = context.read<FilesBloc>();

    if (filesState.isMoveMode) {
      bloc.add(CancelMoveMode());
    }

    modeNotifier.value = ExplorerMode.browsing;
  }
}
