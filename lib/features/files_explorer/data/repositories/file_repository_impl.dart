import 'dart:async';
import 'package:file/file.dart';
import 'package:mechanix_files/core/constants/app_constants.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:path/path.dart' as p;

class FileRepositoryImpl implements FileRepository {
  final FileSystem _fs;

  FileRepositoryImpl({FileSystem? fs}) : _fs = fs ?? AppFileSystem.instance;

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
  Future<void> copyEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  }) async {
    // Items that will really be copied: not onto themselves, and not
    // over an existing name when skipping.
    final toCopy = <String>[];
    for (final srcPath in sourcePaths) {
      final destPath = p.join(destinationPath, p.basename(srcPath));

      // Copying into the folder the item is already in.
      if (p.normalize(srcPath) == p.normalize(destPath)) continue;

      if (strategy == ConflictResolutionStrategy.skip &&
          (await _fs.file(destPath).exists() ||
              await _fs.directory(destPath).exists())) {
        continue;
      }
      toCopy.add(srcPath);
    }

    // Bytes to copy, for the progress percentage.
    final total = progress == null ? 0 : await _totalBytes(toCopy);
    var done = 0;
    void advance(int bytes) {
      done += bytes;
      progress?.report(done, total);
    }

    for (final srcPath in toCopy) {
      if (progress?.isCancelled ?? false) return;
      final name = p.basename(srcPath);
      final destPath = p.join(destinationPath, name);

      final type = _fs.file(srcPath).statSync().type;

      final exists =
          await _fs.file(destPath).exists() ||
          await _fs.directory(destPath).exists();

      if (exists) {
        if (strategy == ConflictResolutionStrategy.replace) {
          // Delete existing before overwriting
          await _fs.directory(destPath).exists()
              ? await _fs.directory(destPath).delete(recursive: true)
              : await _fs.file(destPath).delete();
        }
      }

      if (type == FileSystemEntityType.file) {
        await _copyFile(_fs.file(srcPath), destPath, progress, advance);
      } else if (type == FileSystemEntityType.directory) {
        await _copyDirectory(
          _fs.directory(srcPath),
          _fs.directory(destPath),
          progress,
          advance,
        );
      } else {
        AppLogger.e('Unknown or unsupported entity: $srcPath');
      }
    }
    if (!(progress?.isCancelled ?? true)) progress?.report(total, total);
  }

  Future<void> _copyDirectory(
    Directory source,
    Directory destination, [
    CopyProgress? progress,
    void Function(int bytes)? advance,
  ]) async {
    if (!destination.existsSync()) {
      destination.createSync(recursive: true);
    }

    await for (var entity in source.list(recursive: false)) {
      if (progress?.isCancelled ?? false) return;
      final newPath = p.join(destination.path, p.basename(entity.path));

      if (entity is File) {
        await _copyFile(entity, newPath, progress, advance);
      } else if (entity is Directory) {
        await _copyDirectory(entity, _fs.directory(newPath), progress, advance);
      }
    }
  }

  /// Copies one file.
  Future<void> _copyFile(
    File source,
    String destPath,
    CopyProgress? progress,
    void Function(int bytes)? advance,
  ) async {
    if (progress == null) {
      await source.copy(destPath);
      return;
    }

    final sink = _fs.file(destPath).openWrite();
    var cancelled = false;
    try {
      await for (final chunk in source.openRead()) {
        if (progress.isCancelled) {
          cancelled = true;
          break;
        }
        sink.add(chunk);
        advance?.call(chunk.length);
      }
    } finally {
      await sink.close();
    }

    if (cancelled) {
      try {
        await _fs.file(destPath).delete();
      } catch (_) {
        // Already gone.
      }
    }
  }

  /// Total size of the files in [paths], counting folders' contents.
  Future<int> _totalBytes(List<String> paths) async {
    var total = 0;
    for (final path in paths) {
      try {
        final type = _fs.typeSync(path, followLinks: false);
        if (type == FileSystemEntityType.file) {
          total += _fs.file(path).lengthSync();
        } else if (type == FileSystemEntityType.directory) {
          await for (final entity in _fs
              .directory(path)
              .list(recursive: true, followLinks: false)
              .handleError((_) {})) {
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
  }) async {
    for (final path in sourcePaths) {
      final name = p.basename(path);
      final newPath = p.join(destinationPath, name);

      // Skip if the source and destination paths are the same.
      if (p.normalize(path) == p.normalize(newPath)) {
        continue;
      }

      final isFile = await _fs.file(path).exists();
      final entity = isFile ? _fs.file(path) : _fs.directory(path);

      final destFile = _fs.file(newPath);
      final destDir = _fs.directory(newPath);

      final destExists = await destFile.exists() || await destDir.exists();

      if (destExists) {
        switch (strategy) {
          case ConflictResolutionStrategy.skip:
            continue;
          case ConflictResolutionStrategy.replace:
            if (await destDir.exists()) {
              await destDir.delete(recursive: true);
            } else if (await destFile.exists()) {
              await destFile.delete();
            }
            break;
        }
      }

      await entity.rename(newPath);
    }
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

  /// Recursively searches for files and directories matching a query string,
  /// starting from a given root path, up to a limited depth.
  ///
  /// This method performs a **breadth-first search (BFS)** using a queue to avoid
  /// deep recursion. It only searches up to [maxDepth] levels below [rootPath].
  ///
  /// - [rootPath]: The directory path to start searching from.
  /// - [query]: The search term (case-insensitive).
  ///
  /// Returns a [List] of [FileSystemEntity] objects (files or directories)
  /// whose names contain the query string.
  @override
  Future<List<FileSystemEntity>> searchFiles(
    String rootPath,
    String query,
  ) async {
    final dir = _fs.directory(rootPath);
    final q = query.toLowerCase();
    final results = <FileSystemEntity>[];

    if (!await dir.exists()) return results;

    final queue = <MapEntry<Directory, int>>[MapEntry(dir, 0)];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final currentDir = current.key;
      final depth = current.value;

      if (depth > AppConstants.searchMaxDepth) continue;

      try {
        await for (final entity in currentDir.list(followLinks: false)) {
          final name = p.basename(entity.path);

          if (name.startsWith('.')) continue;

          if (name.toLowerCase().contains(q)) {
            results.add(entity);
          }

          if (entity is Directory) {
            queue.add(MapEntry(entity, depth + 1));
          }
        }
      } catch (e, st) {
        AppLogger.e("Error while listing ${currentDir.path}: $e\n$st");
      }
    }
    return results;
  }
}
