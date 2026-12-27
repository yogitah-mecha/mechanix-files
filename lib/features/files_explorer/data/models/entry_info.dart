import 'package:file/file.dart';

/// One item's info, read once per load so sorting and rows skip the disk.
class EntryInfo {
  /// As listed: a link is a link.
  final FileSystemEntityType type;

  /// Bytes; for a link, its target's.
  final int size;
  final DateTime modified;
  final DateTime accessed;

  const EntryInfo({
    required this.type,
    required this.size,
    required this.modified,
    required this.accessed,
  });
}
