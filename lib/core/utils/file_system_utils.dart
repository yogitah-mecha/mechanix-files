import 'dart:convert';
import 'dart:ffi';

// libc calls dart:io lacks; each isolate looks them up on first use.

typedef _AccessNative = Int32 Function(Pointer<Uint8>, Int32);
typedef _AccessDart = int Function(Pointer<Uint8>, int);
typedef _ChmodNative = Int32 Function(Pointer<Uint8>, Uint32);
typedef _ChmodDart = int Function(Pointer<Uint8>, int);
typedef _UtimensatNative =
    Int32 Function(Int32, Pointer<Uint8>, Pointer<Int64>, Int32);
typedef _UtimensatDart = int Function(int, Pointer<Uint8>, Pointer<Int64>, int);
typedef _StatvfsNative = Int32 Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _StatvfsDart = int Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _MallocNative = Pointer<Uint8> Function(IntPtr);
typedef _MallocDart = Pointer<Uint8> Function(int);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

final _libc = DynamicLibrary.process();
final _access = _libc.lookupFunction<_AccessNative, _AccessDart>('access');
final _chmod = _libc.lookupFunction<_ChmodNative, _ChmodDart>('chmod');
final _utimensat = _libc.lookupFunction<_UtimensatNative, _UtimensatDart>(
  'utimensat',
);
final _statvfs = _libc.lookupFunction<_StatvfsNative, _StatvfsDart>('statvfs');
final _malloc = _libc.lookupFunction<_MallocNative, _MallocDart>('malloc');
final _free = _libc.lookupFunction<_FreeNative, _FreeDart>('free');

const _writeAccess = 2; // W_OK
const _currentFolder = -100; // AT_FDCWD
const _leaveAsIs = (1 << 30) - 2; // UTIME_OMIT

/// Structs below are laid out for 64-bit Linux.
bool get _is64Bit => sizeOf<IntPtr>() == 8;

/// Runs [call] with [path] as a C string; [fallback] if out of memory.
T _withPath<T>(String path, T fallback, T Function(Pointer<Uint8>) call) {
  final name = utf8.encode(path);
  final buffer = _malloc(name.length + 1);
  if (buffer.address == 0) return fallback;
  try {
    buffer.asTypedList(name.length + 1)
      ..setAll(0, name)
      ..[name.length] = 0;
    return call(buffer);
  } finally {
    _free(buffer);
  }
}

/// Whether this user may write in [path] (`access`, as KDE checks).
bool canWritePath(String path) =>
    _withPath(path, true, (name) => _access(name, _writeAccess) == 0);

/// Sets [path]'s permission bits; false if unsupported (FAT) or denied.
bool chmodPath(String path, int mode) =>
    _withPath(path, false, (name) => _chmod(name, mode) == 0);

/// Sets [path]'s modified date (dart:io can't for folders); false if not.
bool setModifiedPath(String path, DateTime modified) {
  if (!_is64Bit) return false;
  final times = _malloc(32).cast<Int64>();
  if (times.address == 0) return false;
  try {
    final micros = modified.microsecondsSinceEpoch;
    times
      ..[0] = 0
      ..[1] = _leaveAsIs
      ..[2] = micros ~/ 1000000
      ..[3] = (micros % 1000000) * 1000;
    return _withPath(
      path,
      false,
      (name) => _utimensat(_currentFolder, name, times, 0) == 0,
    );
  } finally {
    _free(times.cast());
  }
}

/// `struct statvfs` (112 bytes): 8-byte f_bsize, f_frsize, f_blocks…
const _statvfsBytes = 256;
const _fragmentSizeField = 1;
const _blocksField = 2;
const _availableField = 4;

/// Total and free bytes of [path]'s filesystem, as `df` shows; null if unknown.
({int total, int free})? statvfsOf(String path) {
  if (!_is64Bit) return null;
  final result = _malloc(_statvfsBytes);
  if (result.address == 0) return null;
  try {
    final ok = _withPath(path, false, (name) => _statvfs(name, result) == 0);
    if (!ok) return null;
    final fields = result.cast<Uint64>();
    final fragmentSize = fields[_fragmentSizeField];
    return (
      total: fields[_blocksField] * fragmentSize,
      free: fields[_availableField] * fragmentSize,
    );
  } finally {
    _free(result);
  }
}
