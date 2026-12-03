import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

class MultiselectActionsMenu extends StatelessWidget {
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closeMultiselectActionsSheet;

  const MultiselectActionsMenu({
    super.key,
    required this.controller,
    required this.state,
    required this.closeMultiselectActionsSheet,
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
              onPressed: () => closeMultiselectActionsSheet(),
            ),
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.checkCircle), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.selectAll,
            onTap: () {
              closeMultiselectActionsSheet();
              state.handleSelectAll();
            },
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.copy), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.copyTo,
            onTap: () {
              closeMultiselectActionsSheet();
              state.handleCopy();
            },
            enabled: state.selectedPathsNotifier.value.isNotEmpty,
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.move), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.moveTo,
            onTap: () {
              closeMultiselectActionsSheet();
              state.handleMove();
            },
            enabled: state.selectedPathsNotifier.value.isNotEmpty,
          ),

          MechanixListTile(
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.delete), size: 24),
            ],
            labelText: AppLocalizations.of(context)!.moveToTrash,
            onTap: () {
              closeMultiselectActionsSheet();
              state.handleMoveToTrash();
            },
            enabled: state.selectedPathsNotifier.value.isNotEmpty,
          ),
        ],
      ),
    );
  }
}
