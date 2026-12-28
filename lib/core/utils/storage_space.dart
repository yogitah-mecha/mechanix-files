import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:isolate';

import 'package:file/local.dart';
import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/file_system_utils.dart';
import 'package:path/path.dart' as p;

export 'package:mechanix_files/core/utils/file_system_utils.dart'
    show canWritePath;

/// Size and free space of the filesystem holding a path.
class StorageSpace {
  final int total;
  final int free;

  const StorageSpace({required this.total, required this.free});

  /// Share in use, 0–1.
  double get usage => total <= 0 ? 0 : (total - free) / total;
}

/// One line of the mount table.
class MountEntry {
  final String mountPoint;

  /// Filesystem type, e.g. ext4, vfat, fuseblk, fuse.gvfsd-fuse.
  final String type;

  const MountEntry(this.mountPoint, this.type);
}

/// The mounts in [text], as `/proc/self/mounts` lists them.
List<MountEntry> parseMounts(String text) {
  // Spaces and the like come as octal escapes.
  String unescape(String field) => field.replaceAllMapped(
    RegExp(r'\\([0-7]{3})'),
    (match) => String.fromCharCode(int.parse(match[1]!, radix: 8)),
  );

  return [
    for (final line in const LineSplitter().convert(text))
      if (line.split(' ') case [_, final mountPoint, final type, ...])
        MountEntry(unescape(mountPoint), type),
  ];
}

/// The mount holding [path]: the deepest mount point, the last on ties.
MountEntry? mountOf(String path, List<MountEntry> mounts) {
  MountEntry? found;
  for (final mount in mounts) {
    final matches =
        path == mount.mountPoint || p.isWithin(mount.mountPoint, path);
    if (matches &&
        (found == null || mount.mountPoint.length >= found.mountPoint.length)) {
      found = mount;
    }
  }
  return found;
}

const _networkTypes = {
  'nfs',
  'nfs4',
  'cifs',
  'smb3',
  'smbfs',
  'ncpfs',
  '9p',
  'afs',
  'ceph',
  'glusterfs',
  'davfs',
  'autofs',
};

/// Network and FUSE mounts (gvfs phones, sshfs), which can hang, as in KDE.
/// fuseblk is a local exFAT/NTFS drive.
bool isSlowMount(MountEntry mount) =>
    _networkTypes.contains(mount.type) ||
    (mount.type.startsWith('fuse') && mount.type != 'fuseblk');

/// The mount table; empty if it can't be read.
Future<List<MountEntry>> readMounts() async {
  try {
    return parseMounts(await io.File('/proc/self/mounts').readAsString());
  } catch (e) {
    AppLogger.e('Reading the mount table', error: e);
    return const [];
  }
}

/// The mount holding [path], with symlinks resolved.
Future<MountEntry?> mountEntryOf(String path, List<MountEntry> mounts) async {
  var resolved = p.normalize(p.absolute(path));
  try {
    resolved = await io.File(resolved).resolveSymbolicLinks();
  } catch (_) {
    // Missing or unreadable: the path as given.
  }
  return mountOf(resolved, mounts);
}

/// Whether [path] is on a slow mount (a phone, a network share).
Future<bool> isOnSlowMount(String path) async {
  final mount = await mountEntryOf(path, await readMounts());
  return mount != null && isSlowMount(mount);
}

/// Whether this user may write in [path]. True on an in-memory file system
/// (tests): the kernel only sees the real disk.
bool isWritable(String path) =>
    AppFileSystem.instance is! LocalFileSystem || canWritePath(path);

/// Whether [paths] can be removed from their folders, as Dolphin checks.
/// Slow storage isn't asked (it can hang); the move reports errors.
Future<bool> canMoveFrom(Iterable<String> paths) async {
  final mounts = await readMounts();
  for (final folder in paths.map(p.dirname).toSet()) {
    final mount = await mountEntryOf(folder, mounts);
    if (mount != null && isSlowMount(mount)) continue;
    if (!isWritable(folder)) return false;
  }
  return true;
}

/// Space of the filesystem holding [path], via `statvfs` as in KDE; null on
/// a slow mount or no answer within 3 seconds.
Future<StorageSpace?> storageSpaceOf(String path) async {
  final mount = await mountEntryOf(path, await readMounts());
  if (mount == null || isSlowMount(mount)) return null;
  final mountPoint = mount.mountPoint;
  try {
    // Own isolate: a stuck drive can't freeze the app.
    final sizes = await Isolate.run(
      () => statvfsOf(mountPoint),
    ).timeout(const Duration(seconds: 3));
    if (sizes == null || sizes.total <= 0) return null;
    return StorageSpace(total: sizes.total, free: sizes.free);
  } on TimeoutException {
    AppLogger.e('Free space of $mountPoint: no answer');
    return null;
  } catch (e) {
    AppLogger.e('Reading free space of $mountPoint', error: e);
    return null;
  }
}

/// What file operations ask the system about storages; faked in tests.
class StorageProbe {
  const StorageProbe();

  Future<StorageSpace?> spaceOf(String path) => storageSpaceOf(path);

  /// The mount point holding each of [paths]; equal means one storage.
  Future<List<String?>> storagesOf(List<String> paths) async {
    final mounts = await readMounts();
    return [
      for (final path in paths) (await mountEntryOf(path, mounts))?.mountPoint,
    ];
  }

  bool canWrite(String path) => isWritable(path);
}

/// Why a file operation failed, from its error.
enum FileErrorKind {
  /// ENOSPC: the storage is full.
  noSpace,

  /// EACCES / EPERM / EROFS: not allowed, or read-only.
  noPermission,

  other;

  /// From the error code of an [io.FileSystemException] or [ErrorWithCode].
  static FileErrorKind of(Object error) => fromCode(switch (error) {
    io.FileSystemException(:final osError) => osError?.errorCode,
    ErrorWithCode(:final errorCode) => errorCode,
    _ => null,
  });

  static FileErrorKind fromCode(int? code) => switch (code) {
    Errno.noSpace => noSpace,
    Errno.notPermitted || Errno.accessDenied || Errno.readOnly => noPermission,
    _ => other,
  };
}

/// An error carrying its system error number.
abstract interface class ErrorWithCode {
  int? get errorCode;
}
