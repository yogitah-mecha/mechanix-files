import 'dart:async';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/error_sheet.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/previews/presentation/audio.dart';
import 'package:mechanix_files/features/previews/presentation/code_preview.dart';
import 'package:mechanix_files/features/previews/presentation/docx_preview.dart';
import 'package:mechanix_files/features/previews/presentation/image.dart';
import 'package:mechanix_files/features/previews/presentation/pdf_preview.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';
import 'package:mechanix_files/features/previews/presentation/video.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_event.dart';
import 'package:mechanix_files/features/recents/blocs/recent_files_bloc.dart';
import 'package:mechanix_files/features/recents/presentation/recent_files.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

double textWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: ui.TextDirection.ltr,
  )..layout();

  return painter.width;
}

/// The kinds of file the app previews itself.
enum _PreviewKind { text, audio, video, pdf, docx, image }

_PreviewKind? _previewKindOf(String path) {
  final type = p.extension(path).toLowerCase();
  if (textFileTypes.contains(type)) return _PreviewKind.text;
  if (audioFileTypes.contains(type)) return _PreviewKind.audio;
  if (videoFileTypes.contains(type)) return _PreviewKind.video;
  if (type == '.pdf') return _PreviewKind.pdf;
  if (docxFileTypes.contains(type)) return _PreviewKind.docx;
  if (imageFileTypes.contains(type)) return _PreviewKind.image;
  return null;
}

/// Whether the app has its own preview for the file at [path].
bool hasInAppPreview(String path) => _previewKindOf(path) != null;

/// The app's own preview for [path], or null; [state] is its folder's page.
WidgetBuilder? previewFor(
  BuildContext context,
  String path, {
  FileExplorerPageState? state,
}) => switch (_previewKindOf(path)) {
  _PreviewKind.text =>
    (_) => CodePreview(rootContext: context, filePath: path, state: state),
  _PreviewKind.audio => (_) => AudioPreview(filePath: path, state: state),
  _PreviewKind.video =>
    (_) => VideoPreview(filePath: path, rootContext: context, state: state),
  _PreviewKind.pdf =>
    (_) => PdfPreview(rootContext: context, filePath: path, state: state),
  _PreviewKind.docx =>
    (_) => DocxPreview(rootContext: context, filePath: path, state: state),
  _PreviewKind.image => (_) => ImagePreview(imagePath: path, state: state),
  null => null,
};

/// Files being opened; a second tap meanwhile is ignored.
final _opening = <String>{};

/// Runs [open] for [path] unless it's already being opened.
Future<void> _openOnce(String path, Future<void> Function() open) async {
  if (!_opening.add(path)) return;
  try {
    await open();
  } finally {
    _opening.remove(path);
  }
}

/// Opens a tapped file: in its default app if it has one (portal OpenFile,
/// `ask: false`), else in the app's own preview, else the "unsupported"
/// sheet. An unreadable file shows the "no permission" sheet.
Future<void> handleFileTap(
  BuildContext context,
  io.FileSystemEntity file,
  String fullPath,
  bool isSelectionMode,
  FileExplorerPageState? state,
  FileManagerController controller, {
  bool tryDefaultApp = true,
}) async {
  if (isSelectionMode) {
    state?.toggleSelection(fullPath);
    return;
  }
  await _openOnce(
    fullPath,
    () => _openTappedFile(
      context,
      fullPath,
      state,
      tryDefaultApp: tryDefaultApp,
    ),
  );
}

Future<void> _openTappedFile(
  BuildContext context,
  String fullPath,
  FileExplorerPageState? state, {
  required bool tryDefaultApp,
}) async {
  if (!await canOpenFile(context, fullPath) || !context.mounted) return;

  // Zips open the extract sheet.
  if (state != null && ZipExtractor.isZip(fullPath)) {
    await state.handleZipTap(fullPath);
    return;
  }

  // Default (or last chosen) app, without the app chooser.
  if (tryDefaultApp && await OpenWithService.openDefault(fullPath)) {
    if (context.mounted) {
      context.read<RecentFilesBloc>().add(AddToRecentFiles(fullPath));
    }
    return;
  }
  if (!context.mounted) return;
  await _openInPreview(context, fullPath, state: state);
}

/// Opens a file from Recent in the app's own preview.
Future<void> handleTap(
  BuildContext context,
  String fullPath,
  RecentFilesExplorerPageState? state,
) => _openOnce(fullPath, () async {
  if (!await canOpenFile(context, fullPath) || !context.mounted) return;
  await _openInPreview(context, fullPath);
});

/// Opens [path] in the app's preview (and Recent), or the unsupported sheet.
Future<void> _openInPreview(
  BuildContext context,
  String path, {
  FileExplorerPageState? state,
}) async {
  final preview = previewFor(context, path, state: state);
  if (preview == null) {
    await showUnsupportedFileSheet(context, path);
    return;
  }
  context.read<RecentFilesBloc>().add(AddToRecentFiles(path));
  unawaited(openPreview(context, path, preview));
}

/// False, after the no-permission sheet, if [path] can't be read; other
/// errors are left to the preview.
Future<bool> canOpenFile(BuildContext context, String path) async {
  // Opening a file on a phone goes over USB: its app reports this instead.
  if (await isOnSlowMount(path)) return true;
  try {
    final file = await AppFileSystem.instance.file(path).open();
    await file.close();
    return true;
  } on io.FileSystemException catch (e) {
    final code = e.osError?.errorCode;
    if (code != Errno.accessDenied && code != Errno.notPermitted) return true;
    if (context.mounted) {
      final l10n = AppLocalizations.of(context)!;
      await showErrorSheet(
        context,
        icon: ErrorSheetIcon.lock,
        title: l10n.cantOpenNamed(p.basename(path)),
        message: l10n.noPermissionMessage,
      );
    }
    return false;
  }
}

/// "Can't open x · Unsupported file type.", with OPEN WITH.
Future<void> showUnsupportedFileSheet(BuildContext context, String path) async {
  final l10n = AppLocalizations.of(context)!;
  final openWith = await showErrorSheet(
    context,
    icon: ErrorSheetIcon.error,
    title: l10n.cantOpenNamed(p.basename(path)),
    message: l10n.unsupportedFileTypeErrorMessage,
    actionLabel: l10n.openWith,
  );
  if (!openWith) return;
  final result = await OpenWithService.openWith(path);
  if (result == OpenWithResult.failed && context.mounted) {
    showAppSnackbar(context, l10n.cannotOpenFile);
  }
}
