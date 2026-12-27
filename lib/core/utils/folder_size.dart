import 'dart:io' as io;
import 'dart:isolate';

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';

/// Size of folder [path] (null if not a folder), counted in an isolate.
/// [cancel] stops it.
class FolderSizeTask {
  FolderSizeTask(String path) {
    result = _run(path);
  }

  late final Future<int?> result;

  Isolate? _isolate;
  var _cancelled = false;

  Future<int?> _run(String path) async {
    final fs = AppFileSystem.instance;
    if (!await fs.isDirectory(path)) return null;
    // In-memory file systems (tests) can't be reached from an isolate.
    if (fs is! LocalFileSystem) return _sizeWith(fs, path);
    if (_cancelled) return null;

    final port = ReceivePort();
    try {
      // The exit message also ends the wait when killed.
      _isolate = await Isolate.spawn(
        _measure,
        (path, port.sendPort),
        onExit: port.sendPort,
      );
      if (_cancelled) _isolate!.kill(priority: Isolate.immediate);
      final size = await port.first;
      return size is int ? size : null;
    } finally {
      port.close();
    }
  }

  void cancel() {
    _cancelled = true;
    _isolate?.kill(priority: Isolate.immediate);
  }

  static void _measure((String, SendPort) job) {
    final (path, reply) = job;
    reply.send(_sizeOf(path));
  }

  /// Size of the files under [dir]; no symlinks, unreadable items skipped.
  static int _sizeOf(String dir) {
    var size = 0;
    final pending = [dir];
    while (pending.isNotEmpty) {
      final List<io.FileSystemEntity> children;
      try {
        children = io.Directory(
          pending.removeLast(),
        ).listSync(followLinks: false);
      } on io.FileSystemException {
        continue;
      }
      for (final child in children) {
        if (child is io.Directory) {
          pending.add(child.path);
        } else if (child is io.File) {
          try {
            size += child.lengthSync();
          } on io.FileSystemException {
            // Gone or unreadable: not counted.
          }
        }
      }
    }
    return size;
  }

  static Future<int> _sizeWith(FileSystem fs, String path) async {
    var size = 0;
    await for (final entity in fs
        .directory(path)
        .list(recursive: true, followLinks: false)
        .handleError((_) {})) {
      if (entity is File) size += await entity.length();
    }
    return size;
  }
}

/// [FolderSizeTask] when nothing needs to stop it.
Future<int?> loadFolderSize(String path) => FolderSizeTask(path).result;
