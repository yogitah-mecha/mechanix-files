import 'dart:async';

import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/presentation/conflict_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

class FileConflict {
  final String path;
  final String fileName;
  final String destination;

  const FileConflict({
    required this.path,
    required this.fileName,
    required this.destination,
  });
}

class PasteHandler {
  static Future<void> handlePaste({
    required BuildContext context,
    required FilesState state,
    required FileManagerController controller,
    required VoidCallback reload,
    String? moveFilepath,

    /// Called instead of the default "N items moved" snackbar after a
    /// successful move, e.g. to offer VIEW.
    void Function(int movedCount)? onMoved,
  }) async {
    final bloc = context.read<FilesBloc>();
    final targetPath = controller.getPathNotifier.value;

    /// ---------------- Single item FLOW ----------------
    if (moveFilepath != null && moveFilepath.isNotEmpty) {
      final completer = Completer<void>();

      totalMovedCount = 1;

      bloc.add(
        Move(
          sourcePaths: [moveFilepath],
          destinationPath: targetPath,
          completer: completer,
        ),
      );

      final outcome = await waitForPaste(bloc, completer);
      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The error listener shows "Couldn't move the items".
        totalMovedCount = null;
        return;
      }

      if (totalMovedCount != null && totalMovedCount! > 0) {
        if (onMoved != null) {
          onMoved(1);
        } else {
          showAppSnackbar(context, AppLocalizations.of(context)!.itemsMoved(1));
        }
      } else {
        showAppSnackbar(
          context,
          AppLocalizations.of(context)!.noItemsMoved,
        );
      }
      totalMovedCount = null;

      return;
    }

    /// ---------------- MOVE FLOW ----------------
    if (state.isMoveMode) {
      final movePathCount = state.movedPaths.length;
      final hasInvalidMove = state.movedPaths.any((sourcePath) {
        final normalizedSource = p.normalize(sourcePath);
        final normalizedTarget = p.normalize(targetPath);

        return normalizedSource == normalizedTarget ||
            p.dirname(normalizedSource) == normalizedTarget ||
            p.isWithin(normalizedSource, normalizedTarget);
      });

      if (hasInvalidMove) {
        await Future.delayed(const Duration(milliseconds: 200));

        if (!context.mounted) return;
        await showInvalidMoveSheet(
          context: context,
          movePathCount: movePathCount,
        );
        return;
      }

      totalMovedCount = movePathCount;
      final completer = Completer<void>();
      bloc.add(
        Move(
          sourcePaths: state.movedPaths,
          destinationPath: targetPath,
          completer: completer,
        ),
      );

      final outcome = await waitForPaste(bloc, completer);
      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The cut items stay ready to paste, to try again.
        totalMovedCount = null;
        return;
      }

      bloc.add(CancelMoveMode());
      reload();

      if (onMoved != null) {
        onMoved(movePathCount);
      } else {
        showAppSnackbar(
          context,
          AppLocalizations.of(context)!.itemsMoved(movePathCount),
        );
      }

      totalMovedCount = null;
      return;
    }

    /// ---------------- COPY FLOW ----------------
    /// Pastes the copied items here, with a "Copying N items · 45%" snackbar
    /// and CANCEL while it runs.
    if (state.isCopyMode) {
      final l10n = AppLocalizations.of(context)!;

      // A folder can't be copied into itself or one of its subfolders: the
      // copy would keep copying its own output until the disk is full.
      final target = p.normalize(targetPath);
      final copiesIntoItself = state.copiedPaths.any((sourcePath) {
        final source = p.normalize(sourcePath);
        return source == target || p.isWithin(source, target);
      });
      if (copiesIntoItself) {
        // The copied items stay ready to paste somewhere else.
        showAppSnackbar(context, l10n.cannotCopyIntoItself);
        return;
      }

      final completer = Completer<void>();
      final copyPathCount = state.copiedPaths.length;
      totalCopiedCount = copyPathCount;

      final progress = CopyProgress();
      final label = ValueNotifier(l10n.copyingItems(copyPathCount, 0));
      progress.fraction.addListener(() {
        label.value = l10n.copyingItems(
          copyPathCount,
          (progress.fraction.value * 100).round(),
        );
      });

      // Only for copies that take a moment, so quick ones don't flash.
      MechanixSnackbarController? bar;
      final showTimer = Timer(const Duration(milliseconds: 300), () {
        if (!context.mounted) return;
        bar = showProgressSnackbar(
          context,
          label,
          actionLabel: l10n.cancel.toUpperCase(),
          onAction: progress.cancel,
        );
      });

      bloc.add(
        Copy(
          sourcePaths: state.copiedPaths,
          destinationPath: targetPath,
          controller: controller,
          completer: completer,
          progress: progress,
        ),
      );

      // Done or cancelled; with name conflicts the copy listener asks
      // about them and shows the result instead.
      final outcome = await waitForPaste(bloc, completer);

      showTimer.cancel();
      bar?.close();
      final cancelled = progress.isCancelled;
      progress.dispose();
      label.dispose();

      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The copied items stay ready to paste, to try again.
        totalCopiedCount = null;
        reload();
        return;
      }

      bloc.add(CancelCopyMode());
      reload();

      showAppSnackbar(
        context,
        cancelled ? l10n.copyCancelled : l10n.itemsCopied(copyPathCount),
      );

      totalCopiedCount = null;
      return;
    }
  }

  static Future<void> showInvalidMoveSheet({
    required BuildContext context,
    required int movePathCount,
  }) async {
    await MechanixBottomSheet.showModal<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: 16,
            top: 32,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.cannotMoveFileOverItself,
                  style: Theme.of(context).textTheme.titleMedium,
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: MechanixButton.outline(
                        size: ButtonSize.medium,
                        widthSizing: ButtonLayoutSizing.fill,
                        label: AppLocalizations.of(context)!.cancel,
                        onPressed: () {
                          context.read<FilesBloc>().add(CancelMoveMode());

                          Navigator.pop(sheetContext);
                        },
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: MechanixButton.filled(
                        size: ButtonSize.medium,
                        widthSizing: ButtonLayoutSizing.fill,
                        label: movePathCount > 1
                                ? AppLocalizations.of(context)!.skipAll
                                : AppLocalizations.of(context)!.skip,
                        onPressed: () {
                          Navigator.pop(sheetContext);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> handleConflictsSequentially(
    BuildContext context,
    List<FileConflict> conflicts,
  ) async {
    final filesBloc = context.read<FilesBloc>();

    // Set by "Apply to all" (or Close, which skips the rest).
    ConflictResolutionStrategy? forRest;

    for (var i = 0; i < conflicts.length; i++) {
      final conflict = conflicts[i];
      if (!context.mounted) return;

      var strategy = forRest;
      if (strategy == null) {
        final choice = await showConflictSheet(
          context,
          fileName: conflict.fileName,
          remaining: conflicts.length - i,
        );
        if (choice == null) {
          strategy = forRest = ConflictResolutionStrategy.skip;
        } else {
          strategy = choice.strategy;
          if (choice.applyToAll) forRest = strategy;
        }
      }

      if (strategy == ConflictResolutionStrategy.skip &&
          totalMovedCount != null &&
          totalMovedCount! > 0) {
        totalMovedCount = totalMovedCount! - 1;
      }

      filesBloc.add(
        ContinueMoveWithConflictResolution(
          sourcePaths: [conflict.path],
          destinationPath: conflict.destination,
          strategy: strategy,
        ),
      );

      try {
        await filesBloc.stream
            .firstWhere(
              (s) =>
                  (!s.conflictingPaths.contains(conflict.path) && !s.loading) ||
                  (!s.isMoveMode),
            )
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        AppLogger.i(
          'Warning: waiting for conflict resolution timed out for ${conflict.fileName}: $e',
        );
      }
    }
  }
}

/// Asks about the first of [conflictingPaths] (copy) and resolves it, or all of
/// them with "Apply to all".
Future<void> resolveCopyConflicts({
  required BuildContext context,
  required List<String> conflictingPaths,
  required String destinationPath,
  required FileManagerController controller,
}) async {
  if (conflictingPaths.isEmpty) return;
  final bloc = context.read<FilesBloc>();

  final choice = await showConflictSheet(
    context,
    fileName: p.basename(conflictingPaths.first),
    remaining: conflictingPaths.length,
  );

  final strategy = choice?.strategy ?? ConflictResolutionStrategy.skip;
  final paths =
      choice == null || choice.applyToAll
          ? conflictingPaths
          : [conflictingPaths.first];

  if (strategy == ConflictResolutionStrategy.skip && totalCopiedCount != null) {
    totalCopiedCount = (totalCopiedCount! - paths.length).clamp(0, 1 << 30);
  }

  bloc.add(
    ContinueCopyWithConflictResolution(
      sourcePaths: paths,
      destinationPath: destinationPath,
      strategy: strategy,
      controller: controller,
    ),
  );
}

/// How a copy or move sent to the bloc ended.
enum PasteOutcome {
  /// Finished (or cancelled) without asking anything.
  done,

  /// Some names already exist: the conflict listener asks about them and
  /// shows the result.
  conflicts,

  /// The bloc reported an error.
  failed,
}

/// Waits until the operation behind [completer] finishes, hits name conflicts,
/// or fails.
Future<PasteOutcome> waitForPaste(FilesBloc bloc, Completer<void> completer) {
  return Future.any([
    completer.future.then((_) => PasteOutcome.done),
    bloc.stream
        .firstWhere(
          (s) =>
              s.error != null ||
              (!s.loading && s.conflictingPaths.isNotEmpty),
        )
        .then(
          (s) => s.error != null ? PasteOutcome.failed : PasteOutcome.conflicts,
        ),
  ]);
}
