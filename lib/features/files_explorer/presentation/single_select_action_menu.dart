import 'package:ellipsized_text/ellipsized_text.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

class SingleSelectActionsMenu extends StatelessWidget {
  final String path;
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closeSingleSelectActionsSheet;

  const SingleSelectActionsMenu({
    super.key,
    required this.path,
    required this.controller,
    required this.state,
    required this.closeSingleSelectActionsSheet,
  });

  @override
  Widget build(BuildContext context) {
    final fileItem = FileItem(
      name: p.basename(path),
      type: p.extension(path).isEmpty ? 'dir' : p.extension(path),
      modified: DateTime.now(),
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
            child: Row(
              children: [
                ImageIcon(
                  AssetImage(fileItem.iconPath),
                  size: 20,
                  color: colorScheme.onSurfaceVariant,
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: EllipsizedText(
                    fileItem.name,
                    type: EllipsisType.middle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),

                MechanixIconButton.standard(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    closeSingleSelectActionsSheet();
                    state.selectedPathsNotifier.value = {};
                  },
                ),
              ],
            ),
          ),

          const MechanixDivider(),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.copy), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.copyTo,
            onTap: () {
              closeSingleSelectActionsSheet();
              state.handleCopy();
              state.selectedPathsNotifier.value = {};
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.move), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.moveTo,
            onTap: () {
              closeSingleSelectActionsSheet();
              state.handleMove();
              state.selectedPathsNotifier.value = {};
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.rename), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.rename,
            onTap: () {
              closeSingleSelectActionsSheet();
              state.showRenameSheet(initialName: fileItem.name);
              state.selectedPathsNotifier.value = {};
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.createFolder), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.newFolderWithSingleItem,
            onTap: () {
              closeSingleSelectActionsSheet();
              state.handleCreateFolderWithItems(path);
              state.selectedPathsNotifier.value = {};
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.info), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.fileInfo,
            onTap: () {
              closeSingleSelectActionsSheet();
              context.read<FilesBloc>().add(FetchFileDetails(path));
              state.showInfo(path);
              state.selectedPathsNotifier.value = {};
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.delete), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.moveToTrash,
            onTap: () {
              closeSingleSelectActionsSheet();
              state.handleMoveToTrash();
              state.selectedPathsNotifier.value = {};
            },
            enabled: state.selectedPathsNotifier.value.isNotEmpty,
          ),
        ],
      ),
    );
  }
}

void showSingleSelectActionsSheet(
  BuildContext context, {
  required String path,
  required FileManagerController controller,
  required FileExplorerPageState state,
}) {
  state.selectedPathsNotifier.value = {path};

  MechanixBottomSheet.showModal<void>(
    context: context,
    useRootNavigator: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) {
      return SingleSelectActionsMenu(
        path: path,
        controller: controller,
        state: state,
        closeSingleSelectActionsSheet: () {
          Navigator.pop(context);
        },
      );
    },
  );
}
