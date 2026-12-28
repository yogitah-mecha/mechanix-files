import 'dart:async';
import 'package:file/file.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_compressor.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:mechanix_files/features/files_explorer/presentation/extract_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/explorer_app_bar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/breadcrumbs.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/trash_confirmation_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/folder_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/folder_picker_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart';
import 'package:mechanix_files/features/trash/presentation/trash.dart';
import 'package:mechanix_files/features/files_explorer/presentation/multiselect_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/name_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/paste_handler.dart';
import 'package:mechanix_files/features/files_explorer/presentation/storage_sheets.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/search/presentation/search_page.dart';
import 'package:mechanix_files/features/trash/bloc/trash_bloc.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';
import 'package:mechanix_files/features/trash/presentation/delete_confirmation_sheet.dart';
import 'package:mechanix_files/features/trash/presentation/delete_progress_snackbar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

part 'explorer_move_actions.dart';
part 'explorer_name_actions.dart';
part 'explorer_zip_actions.dart';

enum ExplorerMode {
  browsing, // normal explorer
  selecting, // multi-select mode
  moving, // move-to mode
  copying, // copy-to mode
}

class FileExplorerPage extends StatefulWidget {
  final String? startPath;
  final List<FileItem> path;

  const FileExplorerPage({super.key, this.startPath, this.path = const []});

  @override
  State<FileExplorerPage> createState() => FileExplorerPageState();
}

class FileExplorerPageState extends State<FileExplorerPage> {
  final FileManagerController controller = FileManagerController();
  List<FileSystemEntity> files = [];
  String currentPath = '';
  final ValueNotifier<bool> selectionModeNotifier = ValueNotifier(false);

  final ValueNotifier<Set<String>> selectedPathsNotifier = ValueNotifier({});

  final ValueNotifier<bool> hasSelectionNotifier = ValueNotifier(false);

  /// Whether items here can be moved to trash. False on a phone, where the
  /// menus offer Delete permanently instead, as GNOME Files does.
  final ValueNotifier<bool> canTrashNotifier = ValueNotifier(true);
  final ScrollController _scrollController = ScrollController();

  final downloadsDir = AppPaths.downloadsDir;
  final documentsDir = AppPaths.documentsDir;
  final homeDir = AppPaths.homeDir;
  final recentDir = AppPaths.recentDir;
  bool isHomePageDir = false;
  bool _copyConflictDialogOpen = false;

  /// Copy conflicts are being resolved; the result shows after.
  bool _resolvingCopyConflicts = false;

  final ValueNotifier<ExplorerMode> modeNotifier = ValueNotifier(
    ExplorerMode.browsing,
  );
  final _focusNode = FocusNode();

  final Map<String, double> _scrollPositions = {};
  bool _shouldRestoreScroll = false;

  @override
  void initState() {
    super.initState();

    _scrollController.addListener(_onScroll);

    controller.getPathNotifier.addListener(_onPathChanged);
    controller.paginatedEntities.addListener(_onEntitiesChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) => _initializeExplorer());

    _openKeyboardAfterLoad();
  }

  void _onPathChanged() {
    final oldPath = currentPath;
    final newPath = controller.getPathNotifier.value;

    if (oldPath.isNotEmpty && _scrollController.hasClients) {
      _scrollPositions[oldPath] = _scrollController.offset;
    }

    _scrollPositions.removeWhere(
      (savedPath, _) => p.isWithin(newPath, savedPath),
    );

    setState(() {
      currentPath = newPath;
      _shouldRestoreScroll = true;
    });
    _updateCanTrash(newPath);
  }

  Future<void> _updateCanTrash(String path) async {
    if (path.isEmpty) return;
    final canTrash = await context.read<TrashRepository>().canTrashIn(path);
    // Another folder may have opened meanwhile.
    if (mounted && currentPath == path) canTrashNotifier.value = canTrash;
  }

  void _onEntitiesChanged() {
    // A newly opened folder starts empty: wait for its items.
    if (controller.paginatedEntities.value.isEmpty) return;
    if (_shouldRestoreScroll) {
      _shouldRestoreScroll = false;
      final targetOffset = _scrollPositions[currentPath] ?? 0.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(targetOffset);
        }
      });
    }
  }

  Future<void> _initializeExplorer() async {
    if (!mounted) return;

    final filesState = context.read<FilesBloc>().state;
    controller.syncSettings(
      showHidden: filesState.showHiddenFiles,
      sortBy: filesState.currentSortBy,
      ascending: filesState.isAscending,
    );

    // The target opens directly: Back walks up from its path.
    final initialPath = widget.startPath;
    final type =
        initialPath == null
            ? FileSystemEntityType.notFound
            : await AppFileSystem.instance.type(initialPath);
    if (!mounted) return;

    if (type == FileSystemEntityType.file) {
      final file = AppFileSystem.instance.file(initialPath!);

      // Its folder, then the file in Files' own preview.
      await controller.openDirectory(file.parent);
      if (!mounted) return;

      // 3. Open the file in Files' own preview: Files was chosen to open it,
      // so it isn't handed on to the type's default app.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        handleFileTap(
          context,
          file,
          initialPath,
          false,
          this,
          controller,
          tryDefaultApp: false,
        );
      });
    } else if (type == FileSystemEntityType.directory) {
      await controller.openDirectory(
        AppFileSystem.instance.directory(initialPath!),
      );
    } else {
      // No start path, or it's gone.
      await controller.openDirectory(AppFileSystem.instance.directory(homeDir));
    }
  }

  void _openKeyboardAfterLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      await Future.delayed(const Duration(milliseconds: 300));
      _focusNode.requestFocus();
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasPixels || !position.hasContentDimensions) return;

    final maxScroll = position.maxScrollExtent;
    final currentScroll = position.pixels;

    // Trigger near bottom
    if (currentScroll >= 0.8 * maxScroll) {
      controller.loadNextChunk();
    }
  }

  @override
  void dispose() {
    controller.getPathNotifier.removeListener(_onPathChanged);
    controller.paginatedEntities.removeListener(_onEntitiesChanged);

    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    canTrashNotifier.dispose();
    // Stops the folder watcher and drops late loads.
    controller.dispose();

    super.dispose();
  }

  Future<void> handleBack() async {
    // 1. Exit selection mode first
    if (selectionModeNotifier.value) {
      clearSelection();
      return;
    }

    // 2. Normal navigation logic
    if (controller.getCurrentPath.isEmpty) return;

    final current = AppFileSystem.instance.directory(controller.getCurrentPath);
    final parent = current.parent;

    if (parent.path == current.path || await controller.isRootDirectory()) {
      homeNavigation();
      return;
    }

    await controller.goToParentDirectory();
  }

  void homeNavigation() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isAtRoot = currentPath == '/' || currentPath.isEmpty;

    final isDocumentsDir = currentPath == documentsDir;
    final isDownloadsDir = currentPath == downloadsDir;
    final isHomeDir = currentPath == homeDir;
    final isRecentDir = currentPath == recentDir;
    // Back from the folder this page opened on returns to Locations.
    final isStartDir = currentPath == widget.startPath;
    isHomePageDir =
        isHomeDir ||
        isDownloadsDir ||
        isDocumentsDir ||
        isAtRoot ||
        isRecentDir ||
        isStartDir;

    return MultiBlocListener(
      listeners: [
        // Global error message handler: the one place errors are shown.
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (previous, current) =>
                  previous.error != current.error && current.error != null,
          listener: (context, state) {
            final l10n = AppLocalizations.of(context)!;
            final error = state.error ?? '';
            final failure = state.operationError;
            if (failure != null && _showOperationError(l10n, failure)) return;
            showAppSnackbar(context, switch (failure?.operation) {
              FileOperation.copy => l10n.copyFailed,
              FileOperation.move => l10n.moveFailed,
              null => l10n.errorMessage(error),
            });
          },
        ),

        // Move: Show conflict resolution dialog
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) => prev.conflictingPaths != curr.conflictingPaths,
          listener: (context, state) async {
            if (!mounted) return;

            if (!_copyConflictDialogOpen &&
                !state.loading &&
                state.conflictingPaths.isNotEmpty &&
                state.isMoveMode) {
              final conflicts =
                  state.conflictingPaths.map((path) {
                    return FileConflict(
                      path: path,
                      fileName: p.basename(path),
                      destination: state.conflictDestinationPath,
                    );
                  }).toList();

              _copyConflictDialogOpen = true;

              final cancelled = await PasteHandler.handleConflictsSequentially(
                context,
                conflicts,
              );

              if (!mounted) return;

              final moved = context.read<FilesBloc>().state.pastedCount;
              if (cancelled) {
                showAppSnackbar(
                  context,
                  AppLocalizations.of(context)!.moveCancelled,
                );
              } else if (moved > 0) {
                showMovedSnackbar(moved, state.conflictDestinationPath);
              } else {
                showAppSnackbar(
                  context,
                  AppLocalizations.of(context)!.noItemsMoved,
                );
              }

              context.read<FilesBloc>().add(CancelMoveMode());

              reload();

              _copyConflictDialogOpen = false;
            }
          },
        ),

        //Copy: Show conflict resolution dialog
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) =>
                  prev.conflictingPaths != curr.conflictingPaths ||
                  prev.isCopyMode != curr.isCopyMode,
          listener: (context, state) {
            if (!state.loading &&
                state.conflictingPaths.isNotEmpty &&
                state.isCopyMode) {
              _resolvingCopyConflicts = true;

              resolveCopyConflicts(
                context: context,
                conflictingPaths: state.conflictingPaths,
                destinationPath: state.conflictDestinationPath,
                controller: controller,
              );
            } else if (!state.loading &&
                state.conflictingPaths.isEmpty &&
                !state.isCopyMode &&
                _resolvingCopyConflicts) {
              _resolvingCopyConflicts = false;
              final l10n = AppLocalizations.of(context)!;
              showAppSnackbar(
                context,
                state.pasteCancelled
                    ? l10n.copyCancelled
                    : state.pastedCount > 0
                    ? l10n.itemsCopied(state.pastedCount)
                    : l10n.noItemsCopied,
              );

              context.read<FilesBloc>().add(CancelCopyMode());
              modeNotifier.value = ExplorerMode.browsing;
              reload();
            }
          },
        ),

        // Controller settings sync
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) =>
                  prev.showHiddenFiles != curr.showHiddenFiles ||
                  prev.currentSortBy != curr.currentSortBy ||
                  prev.isAscending != curr.isAscending,
          listener: (context, state) {
            controller.syncSettings(
              showHidden: state.showHiddenFiles,
              sortBy: state.currentSortBy,
              ascending: state.isAscending,
            );
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        appBar: MechanixAppBar.small(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          leading: ExplorerAppBarLeading(state: this),
          actions: [
            // Copied and cut items are pasted from the folder menu, so the
            // app bar has no paste-destination mode.
            ExplorerAppBarActions(state: this),
          ],
          title: ValueListenableBuilder<Set<String>>(
            valueListenable: selectedPathsNotifier,
            builder: (context, selectedPaths, _) {
              return ValueListenableBuilder<bool>(
                valueListenable: selectionModeNotifier,
                builder: (context, isSelectionMode, _) {
                  return ExplorerBreadcrumbs(
                    currentPath: currentPath,
                    selectionCount: selectedPaths.length,
                    isSelectionMode: isSelectionMode,
                  );
                },
              );
            },
          ),
        ),

        body: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ExplorerListSection(
                    controller: controller,
                    scrollController: _scrollController,
                    selectionModeNotifier: selectionModeNotifier,
                    selectedPathsNotifier: selectedPathsNotifier,
                    onToggleSelection: toggleSelection,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Opens search for the current folder (not its subfolders). A folder
  /// picked there is opened here.
  Future<void> onSearchPressed() async {
    final route = MaterialPageRoute<Directory>(
      builder:
          (_) => SearchPage(
            rootPath: controller.getCurrentPath,
            controller: controller,
            explorerState: this,
          ),
    );
    _searchRoute = route;
    final folder = await Navigator.of(context).push(route);
    if (_searchRoute == route) _searchRoute = null;
    if (!mounted || folder == null) return;
    await controller.openDirectory(folder);
  }

  /// The open search page, if any, so "VIEW" can close it.
  Route<Directory>? _searchRoute;

  /// Closes search when an action from its results leads elsewhere.
  void _closeSearch() {
    final route = _searchRoute;
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
    _searchRoute = null;
  }

  /// Shows the details sheet of [path].
  void showInfo(String path) {
    showFileDetailsSheet(context, path);
  }

  void showMultiselectActions() {
    showMultiselectActionsSheet(context, controller: controller, state: this);
  }

  bool isSelected(String path) => selectedPathsNotifier.value.contains(path);

  void setHasSelection(bool value) {
    if (hasSelectionNotifier.value != value) {
      hasSelectionNotifier.value = value;
    }
  }

  void toggleSelection(String path) {
    final current = Set<String>.from(selectedPathsNotifier.value);

    if (current.contains(path)) {
      current.remove(path);
    } else {
      current.add(path);
    }

    selectedPathsNotifier.value = current;

    final hasSelection = current.isNotEmpty;

    selectionModeNotifier.value = hasSelection;
    setHasSelection(hasSelection);

    // sync mode with selection state
    modeNotifier.value =
        hasSelection ? ExplorerMode.selecting : ExplorerMode.browsing;
  }

  void clearSelection() {
    selectedPathsNotifier.value = {};
    selectionModeNotifier.value = false;
    hasSelectionNotifier.value = false;
  }

  void enableSelect() {
    selectionModeNotifier.value = true;
    selectedPathsNotifier.value = {};
    modeNotifier.value = ExplorerMode.selecting;
  }

  void openMenu() {
    if (selectionModeNotifier.value) {
      showMultiselectActions();
    } else {
      showFolderActionsSheet(context, controller: controller, state: this);
    }
  }

  void handleSelectAll() {
    // final files = controller.paginatedEntities.value;
    final files = controller.filteredEntities;
    final allPaths = {for (final file in files) file.path};
    selectedPathsNotifier.value = allPaths;

    final hasSelection = allPaths.isNotEmpty;
    selectionModeNotifier.value = hasSelection;

    setHasSelection(hasSelection);
  }

  void reload() {
    controller.reload();
  }

  void toggleHiddenFiles() {
    controller.toggleShowHiddenFiles();

    context.read<FilesBloc>().add(ToggleHiddenFiles());
  }

  /// One zip job (extract or compress) at a time.
  bool _extracting = false;
  bool _compressing = false;

  /// Moves the selected items to trash, or, where there's no trash (a
  /// phone), deletes them permanently, as GNOME Files does.
  Future<void> handleMoveToTrash() async {
    final paths = selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;
    // Checked now: the folder check may not have finished yet.
    final canTrash = await context.read<TrashRepository>().canTrashIn(
      p.dirname(paths.first),
    );
    if (!mounted) return;
    canTrashNotifier.value = canTrash;
    if (!canTrash) return handleDeletePermanently(paths);

    final confirmed = await showMoveToTrashConfirmationSheet(
      context: context,
      paths: paths,
    );
    if (confirmed != true || !mounted) return;

    clearSelection();
    final result = await _moveToTrash(paths);
    await controller.reload();
    if (!mounted) return;
    if (result == null) {
      final l10n = AppLocalizations.of(context)!;
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(paths.length));
      return;
    }
    if (await _offerDeleteWhereNoTrash(result)) return;
    if (mounted) _reportTrashed(result);
  }

  /// Moves [paths] to trash; null if that failed as a whole.
  Future<TrashResult?> _moveToTrash(List<String> paths) async {
    final completer = Completer<TrashResult>();
    context.read<TrashBloc>().add(MoveToTrash(paths, completer: completer));
    try {
      return await completer.future;
    } catch (_) {
      return null; // Logged by the bloc.
    }
  }

  /// Offers to delete items whose filesystem has no trash, as GNOME does;
  /// protected items (home, a trash) just fail. True if they were deleted,
  /// which reports the result itself.
  Future<bool> _offerDeleteWhereNoTrash(TrashResult result) async {
    final noTrash = [
      for (final MapEntry(key: path, value: reason) in result.failed.entries)
        if (reason == TrashFailure.noTrash) path,
    ];
    if (noTrash.isEmpty) return false;

    final l10n = AppLocalizations.of(context)!;
    final delete = await showDeletePermanentlyConfirmationSheet(
      context,
      title:
          noTrash.length == 1
              ? l10n.cantTrashNamedItem(p.basename(noTrash.single))
              : l10n.cantTrashCountItems(noTrash.length),
      message: l10n.cannotBeUndone,
      confirmLabel: l10n.delete,
    );
    if (delete != true || !mounted) return false;

    final otherFailures = result.failed.length - noTrash.length;
    if (otherFailures > 0) {
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(otherFailures));
    }
    await _deletePaths(noTrash, quiet: otherFailures > 0);
    return true;
  }

  /// "Moved to trash" with OPEN TRASH, as in the design, or the number of
  /// items that couldn't be moved.
  void _reportTrashed(TrashResult result) {
    final l10n = AppLocalizations.of(context)!;
    final notMoved = result.failed.length;
    if (notMoved > 0) {
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(notMoved));
    } else if (result.trashed.isNotEmpty) {
      showAppSnackbar(
        context,
        l10n.itemsMovedToTrash(result.trashed.length),
        actionLabel: l10n.openTrash.toUpperCase(),
        onAction: openTrash,
      );
    }
  }

  /// Asks to confirm, then deletes [paths] for good; for places without a
  /// trash, such as a phone.
  Future<void> handleDeletePermanently(List<String> paths) async {
    if (paths.isEmpty) return;
    final isFolder =
        paths.length == 1 &&
        await AppFileSystem.instance.isDirectory(paths.single);
    if (!mounted) return;
    final confirmed = await showDeleteItemsConfirmationSheet(
      context,
      count: paths.length,
      name: p.basename(paths.first),
      isFolder: isFolder,
    );
    if (confirmed != true || !mounted) return;
    clearSelection();
    await _deletePaths(paths);
  }

  /// Deletes [paths] with progress, then reloads. Reports the result unless
  /// [quiet] (another message is showing).
  Future<void> _deletePaths(List<String> paths, {bool quiet = false}) async {
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<TrashBloc>();
    DeleteResult? result;
    try {
      result = await runWithDeleteProgress(
        context,
        label: l10n.deletingItems,
        job: (progress) {
          final completer = Completer<DeleteResult>();
          bloc.add(
            DeletePaths(paths, progress: progress, completer: completer),
          );
          return completer.future;
        },
      );
    } catch (_) {
      // Logged by the bloc; reported as failed.
    }
    await controller.reload();
    if (mounted && !quiet) {
      showDeleteResult(context, result, count: paths.length);
    }
  }

  /// Opens the Trash page; reloads this folder when it closes, as items may
  /// have been restored into it.
  Future<void> openTrash() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TrashPage()),
    );
    if (mounted) await controller.reload();
  }
}
