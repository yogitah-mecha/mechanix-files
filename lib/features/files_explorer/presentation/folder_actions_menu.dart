import 'dart:ui';

import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Opens the current folder's menu in a bottom sheet.
Future<void> showFolderActionsSheet(
  BuildContext context, {
  required FileManagerController controller,
  required FileExplorerPageState state,
}) {
  return MechanixBottomSheet.showModal<void>(
    context: context,
    showDragHandle: true,
    builder:
        (sheetContext) => FolderActionsMenu(
          controller: controller,
          state: state,
          closeFolderActionsSheet: () => Navigator.of(sheetContext).pop(),
        ),
  );
}

/// Folder menu: a header with the folder's name, item count and size and an
/// info and share buttons, then Select, New folder and Show/Hide hidden files.
class FolderActionsMenu extends StatefulWidget {
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closeFolderActionsSheet;

  const FolderActionsMenu({
    super.key,
    required this.controller,
    required this.state,
    required this.closeFolderActionsSheet,
  });

  @override
  State<FolderActionsMenu> createState() => _FolderActionsMenuState();
}

class _FolderActionsMenuState extends State<FolderActionsMenu> {
  late final String _path = widget.controller.getCurrentPath;

  /// Total size of the folder, worked out in the background.
  late final Future<int?> _size = loadFolderSize(_path);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;
    final state = widget.state;
    final close = widget.closeFolderActionsSheet;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          /// Header: name, "28 items · 800 MB", info
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        p.basename(_path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FutureBuilder<int?>(
                        future: _size,
                        builder: (context, size) {
                          final sizeText =
                              size.connectionState == ConnectionState.done
                                  ? formatBytesDecimal(size.data ?? 0)
                                  : l10n.calculating;
                          return Text(
                            l10n.itemCountWithSize(
                              controller.filteredEntities.length,
                              sizeText,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                MechanixIconButton.standard(
                  key: const ValueKey('folder_menu_info'),
                  icon: ImageIcon(
                    const AssetImage(FileIcons.info),
                    color: colorScheme.onSurface,
                    size: 24,
                  ),
                  onPressed: () {
                    close();
                    state.showInfo(_path);
                  },
                ),
                // TODO: share the folder once sharing is supported.
                // MechanixIconButton.standard(
                //   key: const ValueKey('folder_menu_share'),
                //   icon: Icon(
                //     Icons.ios_share,
                //     color: colorScheme.onSurface,
                //     size: 24,
                //   ),                //
                //   onPressed: () {},
                // ),
              ],
            ),
          ),

          /// Line between the header and the menu items
          MechanixDivider(space: 1, thickness: 1, color: colorScheme.outline),
          // The items scroll when the sheet is shorter than the menu; the
          // header stays in place.
          Flexible(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),

                    MechanixListTile(
                      leadingWidgets: const [
                        ImageIcon(AssetImage(FileIcons.checkCircle), size: 24),
                      ],
                      label: Text(
                        l10n.select,
                        style: theme.textTheme.titleMedium,
                      ),
                      gap: 12,
                      onTap: () {
                        close();
                        state.enableSelect();
                      },
                    ),

                    /// Paste options, only while items wait to be copied or moved here
                    BlocBuilder<FilesBloc, FilesState>(
                      buildWhen:
                          (a, b) =>
                              a.isCopyMode != b.isCopyMode ||
                              a.isMoveMode != b.isMoveMode ||
                              a.copiedPaths != b.copiedPaths ||
                              a.movedPaths != b.movedPaths,
                      builder: (context, filesState) {
                        if (!filesState.isCopyMode && !filesState.isMoveMode) {
                          return const SizedBox.shrink();
                        }

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MechanixListTile(
                              key: const ValueKey('folder_menu_paste'),
                              leadingWidgets: const [
                                ImageIcon(
                                  AssetImage(FileIcons.paste),
                                  size: 24,
                                ),
                              ],
                              label: Text(
                                l10n.paste,
                                style: theme.textTheme.titleMedium,
                              ),
                              gap: 12,
                              onTap: () {
                                close();
                                state.handlePaste();
                                state.modeNotifier.value =
                                    ExplorerMode.browsing;
                              },
                            ),
                          ],
                        );
                      },
                    ),

                    MechanixListTile(
                      leadingWidgets: const [
                        ImageIcon(AssetImage(FileIcons.createFolder), size: 24),
                      ],
                      label: Text(
                        l10n.newFolder,
                        style: theme.textTheme.titleMedium,
                      ),
                      gap: 12,
                      onTap: () {
                        close();
                        state.showNewFolderSheet();
                      },
                    ),

                    MechanixListTile(
                      leadingWidgets: [
                        ImageIcon(
                          AssetImage(
                            controller.showHiddenFiles
                                ? FileIcons.eye
                                : FileIcons.eyeSlash,
                          ),
                          size: 24,
                        ),
                      ],
                      label: Text(
                        controller.showHiddenFiles
                            ? l10n.hideFiles
                            : l10n.showFiles,
                        style: theme.textTheme.titleMedium,
                      ),
                      gap: 12,
                      onTap: () {
                        close();
                        state.toggleHiddenFiles();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
