import 'dart:async';
import 'dart:isolate';
import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/file_system_utils.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:path/path.dart' as p;

/// Bytes read and written at a time in a copy with progress.
const _chunkBytes = 1 << 20;

/// rwx for owner, group and others; setuid and the like aren't copied.
const _permissionBits = 0x1ff;

/// A copied folder; its metadata is set once the copy is complete.
typedef _CopiedFolder = ({Directory source, String destPath});

class FileRepositoryImpl implements FileRepository {
  final FileSystem _fs;
  final StorageProbe _probe;

  FileRepositoryImpl({
    FileSystem? fs,
    StorageProbe probe = const StorageProbe(),
  }) : _fs = fs ?? AppFileSystem.instance,
       _probe = probe;

  @override
  Future<List<FileSystemEntity>> getPaginatedFileSystemList({
    String path = '/',
    int page = 1,
    int pageSize = 50,
  }) async {
    try {
      final Directory dir = _fs.directory(path);

      if (!dir.existsSync()) {
        return [];
      }

      final int start = (page - 1) * pageSize;

      // Use skip/take directly on the stream for pagination
      final items =
          await dir
              .list(recursive: false, followLinks: false)
              .skip(start)
              .take(pageSize)
              .toList();

      return items;
    } catch (e, stackTrace) {
      AppLogger.e("Failed to list file system at $path: $e, $stackTrace");
      return [];
    }
  }

  @override
  Future<void> createFolder(String path, String folderName) async {
    final dir = _fs.directory(path).childDirectory(folderName);
    if (!dir.existsSync()) {
      dir.createSync();
    }
  }

  @override
  Future<void> renameEntity(String oldPath, String newName) async {
    final newPath = p.join(p.dirname(oldPath), newName);
    final type = _fs.typeSync(oldPath);

    if (type == FileSystemEntityType.directory) {
      await _fs.directory(oldPath).rename(newPath);
    } else {
      await _fs.file(oldPath).rename(newPath);
    }
  }

  @override
  Future<FileOperationError?> checkBeforeStart(
    FileOperation operation,
    List<String> sourcePaths,
    String destinationPath, {
    CopyProgress? progress,
  }) async {
    FileOperationError blocked(
      FileErrorKind kind,
      TransferEnd failedEnd, {
      String? path,
      int? needed,
      StorageSpace? space,
    }) => FileOperationError(
      operation: operation,
      kind: kind,
      failedEnd: failedEnd,
      destination: destinationPath,
      path: path,
      needed: needed,
      space: space,
    );

    if (!_probe.canWrite(destinationPath)) {
      return blocked(
        FileErrorKind.noPermission,
        TransferEnd.destination,
        path: destinationPath,
      );
    }

    var counted = sourcePaths;
    if (operation == FileOperation.move) {
      // Moving removes the item from its folder.
      for (final source in sourcePaths) {
        if (!_probe.canWrite(p.dirname(source))) {
          return blocked(
            FileErrorKind.noPermission,
            TransferEnd.source,
            path: source,
          );
        }
      }
      // A move within one storage is a rename: only items from other
      // storages take space. One lookup per folder.
      final folders =
          {for (final source in sourcePaths) p.dirname(source)}.toList();
      final storages = await _probe.storagesOf([destinationPath, ...folders]);
      final target = storages.first;
      final storageOf = {
        for (var i = 0; i < folders.length; i++) folders[i]: storages[i + 1],
      };
      counted = [
        for (final source in sourcePaths)
          if (storageOf[p.dirname(source)] != target) source,
      ];
      if (counted.isEmpty) return null;
    }

    // Measured once: the progress bar uses the same total.
    final space = await _probe.spaceOf(destinationPath);
    if (space == null && progress == null) return null;
    final needed = await _totalBytes(counted, progress);
    // Cancelled while counting: the copy stops at once.
    if (progress?.isCancelled ?? false) return null;
    progress?.totalBytes = needed;
    if (space == null || needed <= space.free) return null;
    return blocked(
      FileErrorKind.noSpace,
      TransferEnd.destination,
      needed: needed,
      space: space,
    );
  }

  /// Runs [action]; a file-system failure is rethrown as failed at
  /// [failedEnd], with the failing path or [path].
  Future<T> _on<T>(
    TransferEnd failedEnd,
    String path,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on FileSystemException catch (e) {
      throw TransferException(failedEnd, e.path ?? path, e);
    }
  }

  @override
  Future<void> copyEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  }) async {
    final skipped = await _copyAll(
      sourcePaths,
      destinationPath,
      strategy,
      progress,
    );
    for (final path in skipped) {
      AppLogger.e('Not copied (special file or broken link): $path');
    }
    _finish(progress);
  }

  /// Shows 100% when [progress] ran to the end.
  void _finish(CopyProgress? progress) {
    if (progress != null && !progress.isCancelled) progress.report(1, 1);
  }

  /// Copies without the final 100%; returns what couldn't be copied.
  Future<List<String>> _copyAll(
    List<String> sourcePaths,
    String destinationPath,
    ConflictResolutionStrategy strategy,
    CopyProgress? progress,
  ) async {
    // Items that will really be copied: not onto themselves, and not
    // over an existing name when skipping.
    final toCopy = <String>[];
    for (final srcPath in sourcePaths) {
      final destPath = p.join(destinationPath, p.basename(srcPath));

      // Copying into the folder the item is already in.
      if (p.normalize(srcPath) == p.normalize(destPath)) continue;

      if (strategy == ConflictResolutionStrategy.skip &&
          await _exists(destPath)) {
        continue;
      }
      toCopy.add(srcPath);
    }

    // Bytes to copy, for the progress percentage, unless measured already.
    if (progress != null) {
      progress.totalBytes ??= await _totalBytes(toCopy, progress);
    }

    final skipped = <String>[];
    for (final srcPath in toCopy) {
      if (progress?.isCancelled ?? false) break;
      final destPath = p.join(destinationPath, p.basename(srcPath));
      final folders = <_CopiedFolder>[];
      if (!await _exists(destPath)) {
        await _copyItem(srcPath, destPath, progress, skipped, folders);
        if (!(progress?.isCancelled ?? false)) {
          await _keepFoldersMetadata(folders);
        }
        continue;
      }

      // Replace: copied beside the old item, then swapped in.
      _checkNotReplacingSource(srcPath, destPath);
      final partPath = _partPath(destPath);
      try {
        await _copyItem(srcPath, partPath, progress, skipped, folders);
      } catch (_) {
        await _deleteQuietly(partPath);
        rethrow;
      }
      if (progress?.isCancelled ?? false) {
        await _deleteQuietly(partPath);
        break;
      }
      try {
        await _replaceItem(partPath, destPath, progress);
      } catch (_) {
        await _deleteQuietly(partPath);
        rethrow;
      }
      // After the swap, so a failed swap can still delete the copy.
      await _keepFoldersMetadata(folders, from: partPath, to: destPath);
    }
    return skipped;
  }

  /// Copies a file, folder or link (as a link). Special files and broken
  /// links go to [skipped], folders to [folders]. [checked]: size-checked.
  Future<void> _copyItem(
    String srcPath,
    String destPath,
    CopyProgress? progress,
    List<String> skipped,
    List<_CopiedFolder> folders, {
    bool checked = false,
  }) async {
    final type = await _fs.type(srcPath, followLinks: false);
    if (type == FileSystemEntityType.file) {
      await _copyFile(_fs.file(srcPath), destPath, progress, checked: checked);
    } else if (type == FileSystemEntityType.directory) {
      await _copyDirectory(
        _fs.directory(srcPath),
        _fs.directory(destPath),
        progress,
        skipped,
        folders,
        checked: checked,
      );
    } else if (type == FileSystemEntityType.link) {
      await _copyLink(
        _fs.link(srcPath),
        destPath,
        progress,
        skipped,
        checked: checked,
      );
    } else {
      // Pipes, sockets, devices, or gone meanwhile.
      skipped.add(srcPath);
    }
  }

  Future<void> _copyDirectory(
    Directory source,
    Directory destination,
    CopyProgress? progress,
    List<String> skipped,
    List<_CopiedFolder> folders, {
    bool checked = false,
  }) async {
    if (!await destination.exists()) {
      await _on(
        TransferEnd.destination,
        destination.path,
        () => destination.create(recursive: true),
      );
    }

    // Links aren't followed, so they can't loop.
    final entries = await _on(
      TransferEnd.source,
      source.path,
      () => source.list(followLinks: false).toList(),
    );
    for (final entity in entries) {
      if (progress?.isCancelled ?? false) return;
      await _copyItem(
        entity.path,
        p.join(destination.path, p.basename(entity.path)),
        progress,
        skipped,
        folders,
        checked: checked,
      );
    }
    // Inner folders first, so dates are set after contents.
    folders.add((source: source, destPath: destination.path));
  }

  /// Recreates [link]. Without link support (FAT) a linked file is copied;
  /// folder and broken links go to [skipped].
  Future<void> _copyLink(
    Link link,
    String destPath,
    CopyProgress? progress,
    List<String> skipped, {
    bool checked = false,
  }) async {
    final target = await _on(TransferEnd.source, link.path, link.target);
    try {
      await _fs.link(destPath).create(target);
      return;
    } on FileSystemException catch (e) {
      final code = e.osError?.errorCode;
      if (code != Errno.notPermitted && code != Errno.notSupported) {
        throw TransferException(TransferEnd.destination, destPath, e);
      }
    }
    if (await _fs.type(link.path) == FileSystemEntityType.file) {
      await _copyFile(
        _fs.file(link.path),
        destPath,
        progress,
        checked: checked,
      );
    } else {
      skipped.add(link.path);
    }
  }

  /// Copies one file, removing a partial copy. With progress or [checked]
  /// it's copied in chunks and size-checked.
  Future<void> _copyFile(
    File source,
    String destPath,
    CopyProgress? progress, {
    bool checked = false,
  }) async {
    if (progress == null && !checked) {
      try {
        await source.copy(destPath);
        await _keepFileMetadata(source, destPath);
      } on FileSystemException catch (e) {
        // copy() names the source either way: if it reads, the
        // destination failed.
        final readable = await _canRead(source);
        throw TransferException(
          readable ? TransferEnd.destination : TransferEnd.source,
          readable ? destPath : source.path,
          e,
        );
      }
      return;
    }

    final input = await _on(TransferEnd.source, source.path, source.open);
    RandomAccessFile? output;
    var done = false;
    try {
      final expected = await _on(TransferEnd.source, source.path, input.length);
      final written = await _on(
        TransferEnd.destination,
        destPath,
        () => _fs.file(destPath).open(mode: FileMode.write),
      );
      output = written;
      var reachedEnd = false;
      while (!(progress?.isCancelled ?? false)) {
        final chunk = await _on(
          TransferEnd.source,
          source.path,
          () => input.read(_chunkBytes),
        );
        if (chunk.isEmpty) {
          reachedEnd = true;
          break;
        }
        // Throws at once when the disk is full.
        await _on(
          TransferEnd.destination,
          destPath,
          () => written.writeFrom(chunk),
        );
        progress?.addBytes(chunk.length);
      }
      if (reachedEnd) {
        final size = await _on(
          TransferEnd.destination,
          destPath,
          written.length,
        );
        if (size != expected) {
          throw TransferException(
            TransferEnd.destination,
            destPath,
            FileSystemException('Copy is incomplete', destPath),
          );
        }
        // A failed close may lose data: it fails the copy.
        output = null;
        await _on(TransferEnd.destination, destPath, written.close);
        await _keepFileMetadata(source, destPath);
        done = true;
      }
    } finally {
      await _closeQuietly(input);
      if (output != null) await _closeQuietly(output);
      if (!done) await _deleteQuietly(destPath);
    }
  }

  /// Gives the copy [source]'s date and permissions, as `cp -p` does.
  Future<void> _keepFileMetadata(File source, String destPath) async {
    try {
      final stat = await source.stat();
      await _fs.file(destPath).setLastModified(stat.modified);
      if (_fs is LocalFileSystem) {
        chmodPath(destPath, stat.mode & _permissionBits);
      }
    } on FileSystemException catch (e) {
      AppLogger.i('Copy of ${source.path} keeps its own date: $e');
    }
  }

  /// Gives [folders] their source's date and permissions; [from] is now [to].
  Future<void> _keepFoldersMetadata(
    List<_CopiedFolder> folders, {
    String? from,
    String? to,
  }) async {
    // Uses libc, which in-memory file systems (tests) don't have.
    if (_fs is! LocalFileSystem) return;
    for (final folder in folders) {
      final destPath =
          from == null || to == null || from == to
              ? folder.destPath
              : p.join(to, p.relative(folder.destPath, from: from));
      try {
        final stat = await folder.source.stat();
        setModifiedPath(destPath, stat.modified);
        chmodPath(destPath, stat.mode & _permissionBits);
      } on FileSystemException catch (e) {
        AppLogger.i('Copy of ${folder.source.path} keeps its own date: $e');
      }
    }
  }

  /// Replaces the item at [destPath] with [newPath], so one of the two
  /// is always there. A file goes straight over the old one; otherwise the
  /// old item is renamed aside first and deleted last; if it can't all go,
  /// [destPath] is added to [progress]'s `oldNotRemoved` for the user.
  Future<void> _replaceItem(
    String newPath,
    String destPath,
    CopyProgress? progress,
  ) async {
    Future<void> rename(String from, String to) => _on(
      TransferEnd.destination,
      destPath,
      () async => (await _entityAt(from)).rename(to),
    );
    final hasFolder = {
      await _fs.type(newPath, followLinks: false),
      await _fs.type(destPath, followLinks: false),
    }.contains(FileSystemEntityType.directory);
    if (!hasFolder) {
      await rename(newPath, destPath);
      return;
    }

    final asidePath = _hiddenBeside(destPath, 'old');
    await rename(destPath, asidePath);
    try {
      await rename(newPath, destPath);
    } catch (_) {
      await _renameQuietly(asidePath, destPath);
      rethrow;
    }
    try {
      await _deleteAt(TransferEnd.destination, asidePath);
    } on TransferException catch (e) {
      // Replaced; what's left of the old item is reported, not renamed.
      AppLogger.e('Old $destPath left at $asidePath', error: e);
      progress?.oldNotRemoved.add(destPath);
    }
  }

  /// Replacing [destPath] would delete [srcPath] if it's inside it.
  void _checkNotReplacingSource(String srcPath, String destPath) {
    if (p.isWithin(destPath, srcPath)) {
      throw ReplacesSourceException(destination: destPath, source: srcPath);
    }
  }

  /// Hidden name beside [destPath] for its replacement.
  String _partPath(String destPath) => _hiddenBeside(destPath, 'part');

  /// Hidden, unused name beside [path], tagged [tag].
  String _hiddenBeside(String path, String tag) => p.join(
    p.dirname(path),
    '.${p.basename(path)}.$tag-${DateTime.now().microsecondsSinceEpoch}',
  );

  /// Anything at [path], broken links included.
  Future<bool> _exists(String path) async =>
      await _fs.type(path, followLinks: false) != FileSystemEntityType.notFound;

  Future<FileSystemEntity> _entityAt(String path) async {
    final type = await _fs.type(path, followLinks: false);
    if (type == FileSystemEntityType.directory) return _fs.directory(path);
    if (type == FileSystemEntityType.link) return _fs.link(path);
    return _fs.file(path);
  }

  /// Deletes [path] (a link, not its target); errors name [end].
  Future<void> _deleteAt(TransferEnd end, String path) =>
      _on(end, path, () async {
        final type = await _fs.type(path, followLinks: false);
        if (type == FileSystemEntityType.notFound) return;
        if (type == FileSystemEntityType.directory) {
          await _fs.directory(path).delete(recursive: true);
        } else if (type == FileSystemEntityType.link) {
          await _fs.link(path).delete();
        } else {
          await _fs.file(path).delete();
        }
      });

  Future<bool> _canRead(File file) async {
    try {
      await (await file.open()).close();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _closeQuietly(RandomAccessFile file) async {
    try {
      await file.close();
    } on FileSystemException {
      // Already failing.
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await _deleteAt(TransferEnd.destination, path);
    } on TransferException {
      // Already failing; nothing more to do.
    }
  }

  Future<void> _renameQuietly(String from, String to) async {
    try {
      await (await _entityAt(from)).rename(to);
    } on FileSystemException catch (e) {
      AppLogger.e('Couldn\'t put $from back at $to', error: e);
    }
  }

  /// Total size of the files in [paths], counting folders' contents; stops
  /// early when [progress] is cancelled.
  Future<int> _totalBytes(List<String> paths, [CopyProgress? progress]) async {
    var total = 0;
    bool cancelled() => progress?.isCancelled ?? false;
    for (final path in paths) {
      if (cancelled()) break;
      try {
        final type = _fs.typeSync(path, followLinks: false);
        if (type == FileSystemEntityType.file) {
          total += _fs.file(path).lengthSync();
        } else if (type == FileSystemEntityType.directory) {
          await for (final entity in _fs
              .directory(path)
              .list(recursive: true, followLinks: false)
              .handleError((_) {})) {
            if (cancelled()) break;
            if (entity is File) {
              try {
                total += await entity.length();
              } catch (_) {}
            }
          }
        }
      } catch (_) {
        // Unreadable: not counted.
      }
    }
    return total;
  }

  @override
  Future<void> moveEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  }) async {
    // Originals copied to another storage; deleted after one sync, so a
    // drive pulled out early can't lose them.
    final copiedOriginals = <String>[];
    try {
      for (final path in sourcePaths) {
        if (progress?.isCancelled ?? false) return;
        if (await _moveOne(path, destinationPath, strategy, progress)) {
          copiedOriginals.add(path);
        }
      }
    } finally {
      await _deleteOriginals(copiedOriginals, destinationPath);
    }
    _finish(progress);
  }

  /// Moves [path] into [destinationPath]; true if it was copied to another
  /// storage, so the original still has to go.
  Future<bool> _moveOne(
    String path,
    String destinationPath,
    ConflictResolutionStrategy strategy,
    CopyProgress? progress,
  ) async {
    final newPath = p.join(destinationPath, p.basename(path));

    // Skip if the source and destination paths are the same.
    if (p.normalize(path) == p.normalize(newPath)) return false;

    final replacing = await _exists(newPath);
    if (replacing) {
      if (strategy == ConflictResolutionStrategy.skip) return false;
      _checkNotReplacingSource(path, newPath);
    }

    // A replaced item stays until its replacement is in place.
    final target = replacing ? _partPath(newPath) : newPath;
    final entity = await _entityAt(path);
    final folders = <_CopiedFolder>[];
    var crossDevice = false;
    try {
      await entity.rename(target);
    } on FileSystemException catch (e) {
      if (e.osError?.errorCode != Errno.crossDevice) {
        throw _renameFailure(e, path, destinationPath);
      }
      crossDevice = true;
    }

    if (crossDevice) {
      // Another storage: copy, then delete the original, as KDE does.
      // A failed or cancelled copy is removed; the original stays.
      final skipped = <String>[];
      try {
        if (progress != null) {
          progress.totalBytes ??= await _totalBytes([path], progress);
        }
        await _copyItem(
          path,
          target,
          progress,
          skipped,
          folders,
          checked: true,
        );
        if (skipped.isNotEmpty) {
          throw TransferException(
            TransferEnd.source,
            skipped.first,
            FileSystemException("Can't be copied", skipped.first),
          );
        }
      } catch (_) {
        await _deleteQuietly(target);
        rethrow;
      }
      if (progress?.isCancelled ?? false) {
        await _deleteQuietly(target);
        return false;
      }
    }

    if (replacing) {
      try {
        await _replaceItem(target, newPath, progress);
      } catch (_) {
        // Undo: the copy goes, or the moved item returns.
        if (crossDevice) {
          await _deleteQuietly(target);
        } else {
          await _renameQuietly(target, path);
        }
        rethrow;
      }
    }

    if (crossDevice) {
      // Last, so a failed replace can still delete the copy.
      await _keepFoldersMetadata(folders, from: target, to: newPath);
    }
    return crossDevice;
  }

  /// Deletes [originals] once their copies in [destinationPath] are on its
  /// disk.
  Future<void> _deleteOriginals(
    List<String> originals,
    String destinationPath,
  ) async {
    if (originals.isEmpty) return;
    await _syncStorage(destinationPath);
    for (final path in originals) {
      await _deleteAt(TransferEnd.source, path);
    }
  }

  /// Waits until everything written to [path]'s storage is on its disk.
  Future<void> _syncStorage(String path) async {
    // Uses libc, which in-memory file systems (tests) don't have.
    if (_fs is! LocalFileSystem) return;
    if (!await _syncFileSystem(path)) {
      throw TransferException(
        TransferEnd.destination,
        path,
        FileSystemException('Not written to disk', path),
      );
    }
  }

  /// A failed rename needs write access to both folders: the one that
  /// lacks it is the failed end.
  TransferException _renameFailure(
    FileSystemException error,
    String source,
    String destinationPath,
  ) {
    final sourceFolderWritable = _probe.canWrite(p.dirname(source));
    return sourceFolderWritable
        ? TransferException(TransferEnd.destination, destinationPath, error)
        : TransferException(TransferEnd.source, source, error);
  }

  @override
  Future<FileStat> getFileDetails(String path) async {
    final entity =
        _fs.file(path).existsSync() ? _fs.file(path) : _fs.directory(path);
    return entity.statSync();
  }

  @override
  Future<bool> entityExists(String path) async {
    final fileExists = await _fs.file(path).exists();
    if (fileExists) return true;

    final dirExists = await _fs.directory(path).exists();
    return dirExists;
  }
}

/// [syncFileSystemOf] in an isolate: a slow USB drive can take a while.
Future<bool> _syncFileSystem(String path) =>
    Isolate.run(() => syncFileSystemOf(path));
