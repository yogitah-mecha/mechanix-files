part of 'file_explorer.dart';

/// Extract and compress: one zip job at a time, with progress and CANCEL.
extension ExplorerZipActions on FileExplorerPageState {
  /// Why a new zip job can't start now, or null if it can.
  String? _zipJobBusyMessage(AppLocalizations l10n) {
    if (_extracting) return l10n.extractInProgress;
    if (_compressing) return l10n.compressInProgress;
    return null;
  }

  /// Shows the extract sheet for a tapped zip.
  Future<void> handleZipTap(String zipPath) async {
    final busy = _zipJobBusyMessage(AppLocalizations.of(context)!);
    if (busy != null) {
      showAppSnackbar(context, busy);
      return;
    }
    final choice = await showExtractSheet(context, zipPath: zipPath);
    if (!mounted || choice == null) return;
    switch (choice) {
      case ExtractChoice.here:
        await handleExtractHere(zipPath);
      case ExtractChoice.to:
        await handleExtractTo(zipPath);
    }
  }

  /// Extracts next to the zip and opens the folder, with UNDO.
  Future<void> handleExtractHere(String zipPath) async {
    final l10n = AppLocalizations.of(context)!;
    final startPath = controller.getCurrentPath;
    final fromSearch = _searchRoute?.isActive ?? false;

    // Size for the space check; busy meanwhile. A bad zip fails later.
    ZipSummary? summary;
    _extracting = true;
    try {
      try {
        summary = await ZipExtractor.inspect(zipPath);
      } catch (_) {
        summary = null;
      }
      if (!mounted) return;
      if (!await _canExtractTo(summary, p.dirname(zipPath))) return;
    } finally {
      _extracting = false;
    }

    final folder = await _runExtraction(
      zipPath,
      p.dirname(zipPath),
      (progress) => ZipExtractor.extractHere(
        zipPath,
        progress: progress,
        summary: summary,
      ),
    );
    if (folder == null || !mounted) return;

    final count = await _visibleEntryCount(folder);
    if (!mounted) return;

    // Don't navigate if the user moved on meanwhile.
    final stillThere =
        controller.getCurrentPath == startPath &&
        fromSearch == (_searchRoute?.isActive ?? false);
    if (stillThere) {
      _closeSearch();
      await controller.openDirectory(AppFileSystem.instance.directory(folder));
    } else {
      await controller.reload();
    }
    if (!mounted) return;

    showAppSnackbar(
      context,
      l10n.itemsExtracted(count),
      actionLabel: l10n.undo.toUpperCase(),
      onAction: () => _undoExtractHere(folder),
    );
  }

  /// Deletes the extracted folder; goes up if it is open.
  Future<void> _undoExtractHere(String folder) async {
    try {
      await AppFileSystem.instance.directory(folder).delete(recursive: true);
    } catch (e) {
      AppLogger.e('Failed to undo extract of $folder: $e');
    }
    if (!mounted) return;

    final current = controller.getCurrentPath;
    if (current == folder || p.isWithin(folder, current)) {
      await controller.openDirectory(
        AppFileSystem.instance.directory(p.dirname(folder)),
      );
    } else {
      await controller.reload();
    }
  }

  /// Extracts into a folder picked in the Extract to sheet.
  Future<void> handleExtractTo(String zipPath) async {
    final l10n = AppLocalizations.of(context)!;

    // Zip checked first; busy meanwhile so a tap can't open a second sheet.
    final ZipSummary summary;
    _extracting = true;
    try {
      summary = await ZipExtractor.inspect(zipPath);
      if (summary.itemCount == 0) throw const ZipEmpty();
    } catch (e) {
      if (mounted) {
        showAppSnackbar(context, _extractErrorMessage(l10n, zipPath, e));
      }
      return;
    } finally {
      _extracting = false;
    }
    if (!mounted) return;

    final destination = await showFolderPickerSheet(
      context,
      title: l10n.extractTo,
      items: [zipPath],
      showHiddenFiles: controller.showHiddenFiles,
      allowItemsFolder: true,
      summary: FolderPickerSummary(
        icon: FileIcons.archiveFile,
        title: p.basename(zipPath),
        subtitle: _zipSubtitle(l10n, zipPath, summary),
      ),
    );
    if (destination == null || !mounted) return;
    _extracting = true;
    try {
      if (!await _canExtractTo(summary, destination)) return;
    } finally {
      _extracting = false;
    }

    final created = await _runExtraction(
      zipPath,
      destination,
      (progress) => ZipExtractor.extractTo(
        zipPath,
        destination,
        progress: progress,
        summary: summary,
      ),
    );
    if (created == null || !mounted) return;

    await controller.reload();
    if (!mounted) return;

    showAppSnackbar(
      context,
      l10n.extractedTo(_folderLabel(l10n, destination)),
      actionLabel: l10n.view.toUpperCase(),
      onAction: () {
        // From search, VIEW leaves it for the destination folder.
        _closeSearch();
        controller.openDirectory(AppFileSystem.instance.directory(destination));
      },
    );
  }

  /// Runs [extract] with a progress snackbar; null if cancelled or failed.
  Future<T?> _runExtraction<T>(
    String zipPath,
    String destination,
    Future<T> Function(CopyProgress progress) extract,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final name = p.basename(zipPath);
    return _runZipJob(
      extract,
      name: name,
      destination: destination,
      // An unreadable zip is a source error.
      notAllowedTitle:
          (error) =>
              _failedOnZip(error, destination)
                  ? l10n.cantOpenNamed(name)
                  : l10n.cantExtractHere,
      label: (slot, percent) => l10n.extractingNamed(slot, percent),
      errorMessage: (e) => _extractErrorMessage(l10n, zipPath, e),
      setBusy: (busy) => _extracting = busy,
    );
  }

  /// False, after its sheet, if [destination] isn't writable or lacks space.
  Future<bool> _canExtractTo(ZipSummary? summary, String destination) async {
    if (!canWritePath(destination)) {
      final l10n = AppLocalizations.of(context)!;
      await showNotAllowedSheet(context, title: l10n.cantExtractHere);
      return false;
    }
    if (summary == null) return true;
    final space = await storageSpaceOf(destination);
    if (space == null || summary.uncompressedSize <= space.free) return true;
    if (mounted) {
      await showNotEnoughSpaceSheet(
        context,
        destination: destination,
        needed: summary.uncompressedSize,
        space: space,
        onTrashClosed: controller.reload,
      );
    }
    return false;
  }

  /// Runs [job] with progress and CANCEL; null if cancelled or failed.
  Future<T?> _runZipJob<T>(
    Future<T> Function(CopyProgress progress) job, {
    required String name,
    required String destination,
    required String Function(Object error) notAllowedTitle,
    required String Function(String nameSlot, int percent) label,
    required String Function(Object error) errorMessage,
    required void Function(bool busy) setBusy,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    setBusy(true);

    final progress = CopyProgress();
    // Label with a slot for the name.
    final labelText = ValueNotifier(label(progressNameSlot, 0));
    void updateLabel() {
      labelText.value = label(
        progressNameSlot,
        (progress.fraction.value * 100).round(),
      );
    }

    progress.fraction.addListener(updateLabel);

    // Skip the snackbar for quick jobs.
    MechanixSnackbarController? bar;
    final showTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      bar = showProgressSnackbar(
        context,
        labelText,
        name: name,
        actionLabel: l10n.cancel.toUpperCase(),
        onAction: progress.cancel,
      );
    });

    Object? error;
    T? result;
    try {
      result = await job(progress);
    } catch (e) {
      error = e;
    } finally {
      setBusy(false);
      showTimer.cancel();
      bar?.close();
      progress.fraction.removeListener(updateLabel);
      progress.dispose();
      labelText.dispose();
    }

    if (error != null) {
      if (!mounted) return null;
      final kind =
          error is CompressNoSpace
              ? FileErrorKind.noSpace
              : FileErrorKind.of(error);
      switch (kind) {
        case FileErrorKind.noSpace:
          // Reloaded below, also after OPEN TRASH.
          await showNotEnoughSpaceSheet(context, destination: destination);
        case FileErrorKind.noPermission:
          await showNotAllowedSheet(context, title: notAllowedTitle(error));
        case FileErrorKind.other:
          showAppSnackbar(context, errorMessage(error));
      }
      if (mounted) await controller.reload();
      return null;
    }
    return result;
  }

  /// Whether [error] is about the zip, not the [destination] folder.
  static bool _failedOnZip(Object error, String destination) {
    final path = error is ExtractFailed ? error.path : null;
    return path != null &&
        path != destination &&
        !p.isWithin(destination, path);
  }

  /// Snackbar text for an extraction error.
  static String _extractErrorMessage(
    AppLocalizations l10n,
    String zipPath,
    Object error,
  ) {
    final name = p.basename(zipPath);
    if (error is ExtractCancelled) return l10n.extractCancelled;
    if (error is ZipPasswordProtected) return l10n.zipPasswordProtected(name);
    if (error is ZipEmpty) return l10n.zipEmpty(name);
    AppLogger.e('Failed to extract $zipPath: $error');
    return l10n.extractFailed(name);
  }

  /// Zips [items] (default: the selection) next to them; items from several
  /// folders (search) ask for a folder first.
  Future<void> handleCompress([List<String>? items]) async {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final busy = _zipJobBusyMessage(l10n);
    if (busy != null) {
      showAppSnackbar(context, busy);
      return;
    }

    final String folder;
    final common = ZipCompressor.commonParent(paths);
    if (common != null) {
      folder = common;
    } else {
      final picked = await showFolderPickerSheet(
        context,
        title: l10n.compressTo,
        items: paths,
        showHiddenFiles: controller.showHiddenFiles,
        allowItemsFolder: true,
      );
      if (picked == null || !mounted) return;
      folder = picked;
    }

    // Checked before asking for a name.
    if (!canWritePath(folder)) {
      await showNotAllowedSheet(context, title: l10n.cantCompressHere);
      return;
    }

    final suggested = ZipCompressor.suggestedName(
      paths,
      folder,
      multipleName: l10n.archiveDefaultName,
    );
    final name = await showNameSheet(
      context,
      title:
          paths.length == 1 ? l10n.compress : l10n.compressItems(paths.length),
      initialName: suggested,
      showBack: true,
      showClear: true,
      selectBaseName: true,
      fieldKey: const ValueKey('compress_name_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onSave:
          (name) =>
              _nameError(l10n, folder, ZipCompressor.withZipExtension(name)),
    );
    if (name == null || !mounted) return;

    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;

    final zipName = ZipCompressor.withZipExtension(name);
    final startPath = controller.getCurrentPath;
    final fromSearch = _searchRoute?.isActive ?? false;

    final zipPath = await _runZipJob(
      (progress) => ZipCompressor.compress(
        paths,
        p.join(folder, zipName),
        progress: progress,
      ),
      name: zipName,
      destination: folder,
      notAllowedTitle: (_) => l10n.cantCompressHere,
      label: (slot, percent) => l10n.compressingNamed(slot, percent),
      errorMessage: (e) => _compressErrorMessage(l10n, zipName, e),
      setBusy: (busy) => _compressing = busy,
    );
    if (zipPath == null || !mounted) return;

    await controller.reload();
    if (!mounted) return;

    // Still looking at the zip's folder: offer UNDO; otherwise VIEW.
    final zipVisible =
        p.equals(controller.getCurrentPath, folder) &&
        controller.getCurrentPath == startPath &&
        !fromSearch;
    if (zipVisible) {
      showAppSnackbar(
        context,
        l10n.compressedTo(p.basename(zipPath)),
        actionLabel: l10n.undo.toUpperCase(),
        onAction: () => _undoCompress(zipPath),
      );
    } else {
      showAppSnackbar(
        context,
        l10n.compressedTo(p.basename(zipPath)),
        actionLabel: l10n.view.toUpperCase(),
        onAction: () {
          // From search, VIEW leaves it for the zip's folder.
          _closeSearch();
          controller.openDirectory(AppFileSystem.instance.directory(folder));
        },
      );
    }
  }

  /// Deletes a zip made by Compress.
  Future<void> _undoCompress(String zipPath) async {
    try {
      await AppFileSystem.instance.file(zipPath).delete();
    } catch (e) {
      AppLogger.e('Failed to undo compress to $zipPath: $e');
    }
    if (mounted) await controller.reload();
  }

  /// Snackbar text for a compression error.
  static String _compressErrorMessage(
    AppLocalizations l10n,
    String zipName,
    Object error,
  ) {
    if (error is CompressCancelled) return l10n.compressCancelled;
    if (error is CompressUnreadable) {
      return l10n.compressUnreadable(p.basename(error.path));
    }
    AppLogger.e('Failed to compress to $zipName: $error');
    return l10n.compressFailed(zipName);
  }

  /// "5 items · 6 KB".
  static Future<String> _zipSubtitle(
    AppLocalizations l10n,
    String zipPath,
    ZipSummary summary,
  ) async {
    var size = 0;
    try {
      size = await AppFileSystem.instance.file(zipPath).length();
    } catch (_) {
      // Show 0 B.
    }
    return l10n.itemCountWithSize(summary.itemCount, formatBytesDecimal(size));
  }

  /// Item count in [folder], respecting hidden files.
  Future<int> _visibleEntryCount(String folder) async {
    final showHidden = controller.showHiddenFiles;
    try {
      return await AppFileSystem.instance
          .directory(folder)
          .list(followLinks: false)
          .where((e) => showHidden || !p.basename(e.path).startsWith('.'))
          .length;
    } catch (_) {
      return 0;
    }
  }

  /// Display name for [path], e.g. "Documents".
  static String _folderLabel(AppLocalizations l10n, String path) {
    final normalized = p.normalize(path);
    if (normalized == '/') return l10n.root;
    final known = {
      AppPaths.homeDir: l10n.home,
      AppPaths.documentsDir: l10n.documents,
      AppPaths.downloadsDir: l10n.downloads,
      AppPaths.picturesDir: l10n.pictures,
      AppPaths.musicDir: l10n.music,
      AppPaths.videosDir: l10n.videos,
    };
    for (final MapEntry(key: dir, value: label) in known.entries) {
      if (p.normalize(dir) == normalized) return label;
    }
    return p.basename(normalized);
  }
}
