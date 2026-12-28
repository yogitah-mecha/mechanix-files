import 'dart:async';
import 'dart:io' as io;
import 'dart:io' hide File, Directory, FileSystemEntity, FileSystemException;
import 'dart:isolate';

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/files_explorer/data/models/entry_info.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

enum SortBy { name, modTime, accessedTime, type, size }

class FileManagerController {
  final ValueNotifier<String> _path = ValueNotifier<String>('');
  final ValueNotifier<SortBy> _sort = ValueNotifier<SortBy>(SortBy.name);
  final ValueNotifier<List<FileSystemEntity>> paginatedEntities =
      ValueNotifier<List<FileSystemEntity>>([]);

  /// True while a newly opened folder is being read; its list is empty
  /// until then.
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  static const int _pageSize = 20;

  final List<FileSystemEntity> _allEntities = [];
  List<FileSystemEntity> _filteredEntities = [];

  /// Each listed item's info, by path.
  final Map<String, EntryInfo> _info = {};

  /// Load number; only the latest load's result is shown.
  int _loadId = 0;
  bool _disposed = false;

  int _visibleCount = _pageSize;
  final Map<String, int> _visibleCounts = {};

  List<FileSystemEntity> get filteredEntities =>
      List.unmodifiable(_filteredEntities);

  /// What the last load read about [path], without touching the disk.
  EntryInfo? infoOf(String path) => _info[path];

  bool _ascending = true;
  bool get isAscending => _ascending;

  SortBy get sortedBy => _sort.value;

  bool showHiddenFiles = false;

  /// Watch (inotify) on the open folder, so changes by other programs show.
  StreamSubscription<FileSystemEvent>? _folderWatch;
  String? _watchedPath;
  Timer? _changeTimer;

  /// Reload this long after the last change, once per burst.
  static const _changeDelay = Duration(milliseconds: 300);

  void _updatePath(String path) {
    if (_path.value.isNotEmpty) {
      _visibleCounts[_path.value] = _visibleCount;
    }
    _visibleCounts.removeWhere((savedPath, _) => p.isWithin(path, savedPath));
    _path.value = path;
  }

  String? newFolderPath;

  /// Mark the given folder path as the "new" folder and refresh the list.
  /// Call this *before* reloading so the UI can place it at the top immediately.
  void markNewFolder(String path) {
    newFolderPath = path;
    // Re-apply sort/filter so UI picks up this change
    _applyFilter();
  }

  /// Clear the "new folder" flag (e.g. when rename overlay closes)
  void clearNewFolder() {
    newFolderPath = null;
    _applyFilter();
  }

  String? _renamingPath;
  String? _renamingValue;

  void setLiveRename(String path, String value) {
    _renamingPath = path;
    _renamingValue = value;
    _applyFilter();
  }

  void clearLiveRename() {
    _renamingPath = null;
    _renamingValue = null;
    _applyFilter();
  }

  String getDisplayName(FileSystemEntity entity) {
    if (entity.path == _renamingPath && _renamingValue != null) {
      return _renamingValue!;
    }
    return p.basename(entity.path);
  }

  /// ValueNotifier of the current directory's basename
  ///
  /// ie:
  /// ```dart
  /// ValueListenableBuilder<String>(
  ///    valueListenable: controller.titleNotifier,
  ///    builder: (context, title, _) {
  ///     return Text(title);
  ///   },
  /// ),
  /// ```
  final ValueNotifier<String> titleNotifier = ValueNotifier<String>('');

  /// Get ValueNotifier of path
  ValueNotifier<String> get getPathNotifier => _path;

  /// Get ValueNotifier of SortedBy
  ValueNotifier<SortBy> get getSortedByNotifier => _sort;

  /// The sorting type that is currently in use is returned.
  SortBy get getSortedBy => _sort.value;

  /// Get current Directory.
  Directory get getCurrentDirectory =>
      AppFileSystem.instance.directory(_path.value);

  /// Get current path, similar to [getCurrentDirectory].
  String get getCurrentPath => _path.value;

  /// Set current directory path by providing string of path, similar to [openDirectory].
  set setCurrentPath(String path) {
    _updatePath(path);
  }

  /// return true if current directory is the root. false, if the current directory not on root of the stogare.
  Future<bool> isRootDirectory() async {
    final List<Directory> storageList = (await getStorageList());
    return (storageList
        .where(
          (element) =>
              element.path ==
              AppFileSystem.instance.directory(_path.value).path,
        )
        .isNotEmpty);
  }

  /// Get list of available storage in the device
  /// returns an empty list if there is no storage
  static Future<List<Directory>> getStorageList() async {
    if (Platform.isLinux) {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        return [AppFileSystem.instance.directory(home)];
      }
      return [AppFileSystem.instance.directory('/')]; // final fallback
    }
    return [];
  }

  /// Jumps to the parent directory of currently opened directory if the parent is accessible.
  Future<void> goToParentDirectory() async {
    if (!(await isRootDirectory())) {
      openDirectory(AppFileSystem.instance.directory(_path.value).parent);
    }
  }

  /// Opens a directory; a newer load or [dispose] drops this one's result.
  Future<void> openDirectory(FileSystemEntity entity) async {
    if (entity is! Directory) {
      throw Exception('Please provide a Directory');
    }
    if (_disposed) return;

    final otherFolder = entity.path != _path.value;
    _updatePath(entity.path);
    final load = ++_loadId;

    // A reload keeps showing the folder; another folder starts empty, so
    // the previous one's items don't show under its name.
    if (otherFolder) {
      _allEntities.clear();
      _info.clear();
      _filteredEntities = [];
      paginatedEntities.value = [];
      loading.value = true;
    }

    try {
      final listed = await _readFolder(entity.path);
      if (_disposed || load != _loadId) return;

      _allEntities
        ..clear()
        ..addAll(listed.map((entry) => entry.$1));
      _info
        ..clear()
        ..addEntries(listed.map((entry) => MapEntry(entry.$1.path, entry.$2)));
      _visibleCount = _visibleCounts[entity.path] ?? _pageSize;
      _applyFilter();
      _watchFolder(entity.path);
    } catch (e, st) {
      if (_disposed || load != _loadId) return;
      AppLogger.e('Error loading directory ${entity.path}: $e\n$st');

      _allEntities.clear();
      _info.clear();
      _filteredEntities = [];
      paginatedEntities.value = [];
      _stopWatching();
    } finally {
      if (!_disposed && load == _loadId) loading.value = false;
    }
  }

  /// Lists [path] with each item's info in an isolate, so the UI won't freeze.
  static Future<List<(FileSystemEntity, EntryInfo)>> _readFolder(
    String path,
  ) async {
    final fs = AppFileSystem.instance;
    if (fs is LocalFileSystem) {
      final listed = await Isolate.run(() => _listWithInfo(path));
      return [
        for (final (itemPath, info) in listed)
          (_entityOf(fs, itemPath, info.type), info),
      ];
    }
    // In-memory file systems (tests) can't be reached from an isolate.
    final entities = await fs.directory(path).list(followLinks: false).toList();
    return [
      for (final entity in entities)
        (entity, _infoFrom(entity, await entity.stat())),
    ];
  }

  /// Runs in the isolate: one listing and one stat per item.
  static List<(String, EntryInfo)> _listWithInfo(String path) => [
    for (final entity in io.Directory(path).listSync(followLinks: false))
      (entity.path, _infoFrom(entity, entity.statSync())),
  ];

  static EntryInfo _infoFrom(io.FileSystemEntity entity, io.FileStat stat) =>
      EntryInfo(
        type:
            entity is io.Link
                ? FileSystemEntityType.link
                : entity is io.Directory
                ? FileSystemEntityType.directory
                : FileSystemEntityType.file,
        size: stat.size,
        modified: stat.modified,
        accessed: stat.accessed,
      );

  static FileSystemEntity _entityOf(
    FileSystem fs,
    String path,
    FileSystemEntityType type,
  ) {
    if (type == FileSystemEntityType.directory) return fs.directory(path);
    if (type == FileSystemEntityType.link) return fs.link(path);
    return fs.file(path);
  }

  /// Watches [path] (only its own entries, not subfolders) and stops
  /// watching the previous folder.
  void _watchFolder(String path) {
    if (_watchedPath == path && _folderWatch != null) return;
    _stopWatching();
    _watchedPath = path;
    try {
      _folderWatch = AppFileSystem.instance
          .directory(path)
          .watch()
          .listen(
            (_) => _onFolderChanged(),
            onError: (Object e) {
              AppLogger.e('Watching $path: $e');
              _stopWatching();
            },
            // The folder was deleted or its drive unmounted.
            onDone: () {
              if (_watchedPath == path) _folderWatch = null;
            },
          );
    } on UnsupportedError {
      // In-memory file systems (tests) can't be watched.
    } on FileSystemException catch (e) {
      AppLogger.e('Watching $path: $e');
    }
  }

  void _onFolderChanged() {
    _changeTimer?.cancel();
    _changeTimer = Timer(_changeDelay, reload);
  }

  void _stopWatching() {
    _changeTimer?.cancel();
    _folderWatch?.cancel();
    _folderWatch = null;
    _watchedPath = null;
  }

  /// Load next page of files and emit via StreamController
  void loadNextChunk() {
    if (_visibleCount >= _filteredEntities.length) {
      return;
    }

    _visibleCount += _pageSize;
    _emitVisibleItems();
  }

  void _emitVisibleItems() {
    if (_disposed) return;
    final count = _visibleCount.clamp(0, _filteredEntities.length);

    paginatedEntities.value = _filteredEntities.take(count).toList();
  }

  void toggleShowHiddenFiles() {
    showHiddenFiles = !showHiddenFiles;
    reload(); // Reapply filtering
  }

  /// Sorts by the info read at load time: no disk access.
  List<FileSystemEntity> _sortEntities(List<FileSystemEntity> list) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    int sizeOf(FileSystemEntity entity) => _info[entity.path]?.size ?? 0;
    DateTime modifiedOf(FileSystemEntity entity) =>
        _info[entity.path]?.modified ?? epoch;
    DateTime accessedOf(FileSystemEntity entity) =>
        _info[entity.path]?.accessed ?? epoch;
    int byName(FileSystemEntity a, FileSystemEntity b) => p
        .basename(a.path)
        .toLowerCase()
        .compareTo(p.basename(b.path).toLowerCase());
    int ordered(int compare) => _ascending ? compare : -compare;

    list.sort((a, b) {
      final aIsDir = a is Directory;
      final bIsDir = b is Directory;

      switch (_sort.value) {
        case SortBy.name:
          // Folders first.
          if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
          return ordered(byName(a, b));

        case SortBy.type:
          if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
          final aType = aIsDir ? 'dir' : p.extension(a.path);
          final bType = bIsDir ? 'dir' : p.extension(b.path);
          final typeCompare = ordered(aType.compareTo(bType));
          if (typeCompare != 0) return typeCompare;
          return ordered(byName(a, b));

        case SortBy.size:
          // Folders first going up, last going down; among them A to Z.
          if (aIsDir != bIsDir)
            return (aIsDir ? -1 : 1) * (_ascending ? 1 : -1);
          if (aIsDir) return byName(a, b);
          return ordered(sizeOf(a).compareTo(sizeOf(b)));

        case SortBy.modTime:
          return ordered(modifiedOf(a).compareTo(modifiedOf(b)));

        case SortBy.accessedTime:
          return ordered(accessedOf(a).compareTo(accessedOf(b)));
      }
    });

    return list;
  }

  void _applyFilter() {
    List<FileSystemEntity> list = List<FileSystemEntity>.from(_allEntities);

    if (!showHiddenFiles) {
      list =
          list.where((entity) {
            return !p.basename(entity.path).startsWith('.');
          }).toList();
    }

    list = _sortEntities(list);

    _filteredEntities = list;

    _emitVisibleItems();
  }

  /// Reloads the currently open directory (same as reopening it)
  Future<void> reload() async {
    if (_disposed) return;
    final currentPath = getPathNotifier.value;

    if (currentPath.isEmpty) return;

    final dir = AppFileSystem.instance.directory(currentPath);

    if (!await dir.exists() || _disposed) return;

    await openDirectory(dir);
  }

  /// Dispose FileManagerController
  void dispose() {
    _disposed = true;
    _stopWatching();
    _path.dispose();
    paginatedEntities.dispose();
    loading.dispose();
    titleNotifier.dispose();
    _sort.dispose();
    _visibleCounts.clear();
  }

  void syncSettings({
    required bool showHidden,
    String? sortBy,
    bool? ascending,
  }) {
    showHiddenFiles = showHidden;
    // An empty or unknown name (settings not loaded yet) keeps the current sort.
    final sort = SortBy.values.asNameMap()[sortBy];
    if (sort != null) {
      _sort.value = sort;
      _ascending = ascending ?? _ascending;
    }

    // Apply immediately to existing files
    _applyFilter();
  }
}
