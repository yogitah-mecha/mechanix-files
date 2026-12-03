import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class FolderActionsMenu extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: MechanixIconButton.standard(
              icon: const Icon(Icons.close),
              onPressed: () => closeFolderActionsSheet(),
            ),
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.checkCircle), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.select,
            onTap: () {
              closeFolderActionsSheet();
              state.enableSelect();
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.createFolder), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.newFolder,
            onTap: () async {
              final folderName = await state.createFolder();
              closeFolderActionsSheet();

              if (!context.mounted) return;
              state.showRenameSheet(initialName: folderName);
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
            labelText:
                controller.showHiddenFiles
                    ? AppLocalizations.of(context)!.hideFiles
                    : AppLocalizations.of(context)!.showFiles,
            onTap: () {
              closeFolderActionsSheet();
              state.toggleHiddenFiles();
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.info), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.fileInfo,
            onTap: () {
              final path = controller.getCurrentPath;

              context.read<FilesBloc>().add(FetchFileDetails(path));

              state.showInfo(path);
            },
          ),
        ],
      ),
    );
  }
}
