import 'dart:async';
import 'dart:io' as io;

import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:file/file.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/folder_size.dart';
import 'package:mechanix_files/core/utils/mime_database.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Shows the details of [path] in a bottom sheet.
Future<void> showFileDetailsSheet(BuildContext context, String path) {
  final bloc = context.read<FilesBloc>()..add(FetchFileDetails(path));

  return MechanixBottomSheet.showModal<void>(
    context: context,
    showDragHandle: true,
    builder:
        (_) => BlocProvider.value(
          value: bloc,
          child: FileDetailsDialog(path: path),
        ),
  );
}

/// Details of a file or folder: name, size, type, dates, location and
/// permissions.
class FileDetailsDialog extends StatefulWidget {
  final String path;

  const FileDetailsDialog({super.key, required this.path});

  @override
  State<FileDetailsDialog> createState() => _FileDetailsDialogState();
}

class _FileDetailsDialogState extends State<FileDetailsDialog> {
  /// Creation time, which [FileStat] does not provide.
  late final Future<DateTime?> _created = _loadCreated(widget.path);

  /// Total size of a folder's contents (null for files); stopped on close.
  late final _folderSizeTask = FolderSizeTask(widget.path);
  late final Future<int?> _folderSize = _folderSizeTask.result;

  @override
  void dispose() {
    _folderSizeTask.cancel();
    super.dispose();
  }

  /// Type label, worked out once per opening.
  String? _type;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FilesBloc, FilesState>(
      builder: (context, state) {
        final details = state.fileDetails;
        if (details == null) return const SizedBox(height: 120);

        return FutureBuilder(
          future: _created,
          builder: (context, created) {
            return FutureBuilder(
              future: _folderSize,
              builder: (context, folderSize) {
                return _buildContent(
                  context,
                  details,
                  created.data,
                  folderSize,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    FileStat details,
    DateTime? created,
    AsyncSnapshot<int?> folderSize,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final path = widget.path;
    final isDir = details.type == FileSystemEntityType.directory;
    final fileItem = FileItem(
      name: p.basename(path),
      type: isDir ? 'dir' : p.extension(path).toLowerCase(),
    );

    // A folder's total is worked out in the background.
    final String size;
    if (!isDir) {
      size = formatBytesDecimal(details.size);
    } else if (folderSize.connectionState != ConnectionState.done) {
      size = l10n.calculating;
    } else {
      size = formatBytesDecimal(folderSize.data ?? 0);
    }
    final type = _type ??= fileTypeLabel(l10n, path, isDirectory: isDir);

    // Scrolls when the screen is too short for every row.
    return SafeArea(
      top: false,
      // Drag to scroll with touch and mouse.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              /// HEADER: icon, name, "2.4 MB · PDF document"
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    ImageIcon(
                      AssetImage(fileItem.iconPath),
                      size: 24,
                      color: colorScheme.onSurface,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MiddleEllipsisText(
                            fileItem.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            '$size · $type',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const MechanixDivider(space: 1),
              const SizedBox(height: 8),

              DetailRow(title: l10n.size, value: size),
              DetailRow(title: l10n.type, value: type),
              DetailRow(
                title: l10n.modified,
                value: _formatDate(details.modified),
              ),
              if (created != null)
                DetailRow(title: l10n.created, value: _formatDate(created)),
              LocationRow(folder: p.dirname(path)),
              DetailRow(
                title: l10n.permissions,
                value: _permissionsLabel(l10n, details.mode),
              ),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the details sheet: label on the left, value on the right.
class DetailRow extends StatelessWidget {
  final String title;
  final String value;

  const DetailRow({super.key, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "QuickTime video", "Ogg Vorbis audio", "Folder", ...
String fileTypeLabel(
  AppLocalizations l10n,
  String path, {
  required bool isDirectory,
}) {
  if (isDirectory) return l10n.folderType;

  final systemLabel = MimeDatabase.instance.describe(path, l10n.localeName);
  if (systemLabel != null) return systemLabel;

  final ext = p.extension(path).toLowerCase();
  if (ext.isEmpty) return l10n.plainFileType;
  final name = ext.substring(1).toUpperCase();

  if (imageFileTypes.contains(ext)) return l10n.imageFileType(name);
  if (audioFileTypes.contains(ext)) return l10n.audioFileType(name);
  if (videoFileTypes.contains(ext)) return l10n.videoFileType(name);
  if (const ['.xlsx', '.xls', '.ods', '.csv'].contains(ext)) {
    return l10n.spreadsheetFileType(name);
  }
  if (const ['.zip', '.rar', '.7z', '.tar', '.gz', '.xz'].contains(ext)) {
    return l10n.archiveFileType(name);
  }
  if (const [
    '.pdf',
    '.doc',
    '.docx',
    '.odt',
    '.rtf',
    '.txt',
    '.md',
  ].contains(ext)) {
    return l10n.documentFileType(name);
  }
  return l10n.otherFileType(name);
}

String _formatDate(DateTime date) => DateFormat('dd MMM yyyy').format(date);

/// Owner read and write permission, from the file mode.
String _permissionsLabel(AppLocalizations l10n, int mode) {
  final canRead = (mode & 0x100) != 0;
  final canWrite = (mode & 0x80) != 0;
  if (canRead && canWrite) return l10n.readAndWrite;
  if (canRead) return l10n.readOnly;
  if (canWrite) return l10n.writeOnly;
  return l10n.noAccess;
}

/// When [path] was created (birth time from `stat`), or null where the
/// filesystem does not record it.
Future<DateTime?> _loadCreated(String path) async {
  try {
    final result = await io.Process.run('stat', ['-c', '%W', path]);
    final seconds = int.tryParse((result.stdout as String).trim());
    if (result.exitCode == 0 && seconds != null && seconds > 0) {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }
  } catch (_) {
    // No stat: the row is left out.
  }
  return null;
}

/// The item's folder path, on two lines cut in the middle; long press copies.
class LocationRow extends StatelessWidget {
  final String folder;

  const LocationRow({super.key, required this.folder});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: folder));
    if (!context.mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    // Shows at the top, above this sheet.
    showAppSnackbar(context, AppLocalizations.of(context)!.locationCopied);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final valueStyle = theme.textTheme.bodyLarge?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );

    // Hand cursor: it can be pressed.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _copy(context),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          // Label aligned with the path's first line.
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.location,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                // No-break spaces: lines break at "/" only.
                child: MiddleEllipsisText(
                  folder.replaceAll(' ', '\u00A0'),
                  style: valueStyle,
                  keepExtension: false,
                  maxLines: 2,
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
