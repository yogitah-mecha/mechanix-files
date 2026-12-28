import 'dart:ffi';

import 'package:ffi/ffi.dart';

// libc calls dart:io lacks.

@Native<Int32 Function(Pointer<Utf8>, Int32)>(symbol: 'access')
external int _access(Pointer<Utf8> path, int mode);

@Native<Int32 Function(Pointer<Utf8>, Uint32)>(symbol: 'chmod')
external int _chmod(Pointer<Utf8> path, int mode);

@Native<Int32 Function(Int32, Pointer<Utf8>, Pointer<Int64>, Int32)>(
  symbol: 'utimensat',
)
external int _utimensat(
  int folder,
  Pointer<Utf8> path,
  Pointer<Int64> times,
  int flags,
);

@Native<Int32 Function(Pointer<Utf8>, Pointer<Uint64>)>(symbol: 'statvfs')
external int _statvfs(Pointer<Utf8> path, Pointer<Uint64> result);

@Native<Int32 Function(Pointer<Utf8>, Int32)>(symbol: 'open')
external int _open(Pointer<Utf8> path, int flags);

@Native<Int32 Function(Int32)>(symbol: 'syncfs')
external int _syncfs(int fd);

@Native<Int32 Function(Int32)>(symbol: 'close')
external int _close(int fd);

const _writeAccess = 2; // W_OK
const _currentFolder = -100; // AT_FDCWD
const _leaveAsIs = (1 << 30) - 2; // UTIME_OMIT
const _readOnlyNoInherit = 0x80000; // O_RDONLY | O_CLOEXEC

/// Structs below are laid out for 64-bit Linux.
bool get _is64Bit => sizeOf<IntPtr>() == 8;

/// Whether this user may write in [path] (`access`, as KDE checks).
bool canWritePath(String path) => using(
  (arena) => _access(path.toNativeUtf8(allocator: arena), _writeAccess) == 0,
);

/// Sets [path]'s permission bits; false if unsupported (FAT) or denied.
bool chmodPath(String path, int mode) =>
    using((arena) => _chmod(path.toNativeUtf8(allocator: arena), mode) == 0);

/// Sets [path]'s modified date (dart:io can't for folders); false if not.
bool setModifiedPath(String path, DateTime modified) {
  if (!_is64Bit) return false;
  return using((arena) {
    // Two `struct timespec`: access time left as is, then modified time.
    final micros = modified.microsecondsSinceEpoch;
    final times =
        arena<Int64>(4)
          ..[0] = 0
          ..[1] = _leaveAsIs
          ..[2] = micros ~/ 1000000
          ..[3] = (micros % 1000000) * 1000;
    final name = path.toNativeUtf8(allocator: arena);
    return _utimensat(_currentFolder, name, times, 0) == 0;
  });
}

/// `struct statvfs` (112 bytes): 8-byte f_bsize, f_frsize, f_blocks…
const _statvfsFields = 32;
const _fragmentSizeField = 1;
const _blocksField = 2;
const _availableField = 4;

/// Total and free bytes of [path]'s filesystem, as `df` shows; null if unknown.
({int total, int free})? statvfsOf(String path) {
  if (!_is64Bit) return null;
  return using<({int total, int free})?>((arena) {
    final fields = arena<Uint64>(_statvfsFields);
    if (_statvfs(path.toNativeUtf8(allocator: arena), fields) != 0) {
      return null;
    }
    final fragmentSize = fields[_fragmentSizeField];
    return (
      total: fields[_blocksField] * fragmentSize,
      free: fields[_availableField] * fragmentSize,
    );
  });
}

/// Writes everything waiting for [path]'s filesystem to its disk
/// (`syncfs`); false if that failed. Blocks until done.
bool syncFileSystemOf(String path) {
  final fd = using(
    (arena) => _open(path.toNativeUtf8(allocator: arena), _readOnlyNoInherit),
  );
  if (fd < 0) return false;
  try {
    return _syncfs(fd) == 0;
  } finally {
    _close(fd);
  }
}
