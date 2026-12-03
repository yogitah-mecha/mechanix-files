import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/folder_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/multiselect_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/paste_menu.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

class BottomPanel extends StatelessWidget {
  final ExplorerBottomPanel activePanel;
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closePanel;
  final String? infoPath;
  final String? selectedItemPath;

  const BottomPanel({
    super.key,
    required this.activePanel,
    required this.controller,
    required this.state,
    required this.closePanel,
    this.infoPath,
    this.selectedItemPath,
  });

  @override
  Widget build(BuildContext context) {
    switch (activePanel) {
      case ExplorerBottomPanel.menu:
        return FolderActionsMenu(
          key: const ValueKey('menu'),
          controller: controller,
          state: state,
          closeFolderActionsSheet: closePanel,
        );

      case ExplorerBottomPanel.info:
        return infoPath != null
            ? FileDetailsDialog(
              key: const ValueKey('info'),
              path: infoPath!,
              onClose: closePanel,
            )
            : const SizedBox.shrink();

      case ExplorerBottomPanel.selectMenu:
        return MultiselectActionsMenu(
          key: const ValueKey('selectMenu'),
          controller: controller,
          state: state,
          closeMultiselectActionsSheet: closePanel,
        );

      case ExplorerBottomPanel.pasteMenu:
        return PasteActionsMenu(
          key: const ValueKey('pasteMenu'),
          controller: controller,
          state: state,
          closePasteActionsSheet: closePanel,
        );

      case ExplorerBottomPanel.none:
        return const SizedBox.shrink();
    }
  }
}

/// The explorer app bar's leading button: close in selection mode,
/// otherwise back (up a folder, or home from a location's top folder).
class ExplorerAppBarLeading extends StatelessWidget {
  final FileExplorerPageState state;

  const ExplorerAppBarLeading({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: state.selectionModeNotifier,
      builder: (context, selecting, _) {
        if (selecting) {
          return MechanixIconButton.standard(
            key: const ValueKey('explorer_close_selection_button'),
            type: IconButtonType.rounded,
            icon: const Icon(Icons.close),
            onPressed: state.clearSelection,
          );
        }

        return MechanixIconButton.standard(
          key: const ValueKey('explorer_back_button'),
          type: IconButtonType.rounded,
          icon: const ImageIcon(AssetImage(FileIcons.back)),
          onPressed: () {
            if (state.isHomePageDir) {
              state.homeNavigation();
            } else {
              state.handleBack();
            }
          },
        );
      },
    );
  }
}

/// The explorer app bar's actions for the current mode: browsing (search,
/// menu), selecting (select all, copy, move, menu) or picking a paste
/// destination (paste here, menu).
class ExplorerAppBarActions extends StatelessWidget {
  final FileExplorerPageState state;
  final bool isDestinationMode;

  const ExplorerAppBarActions({
    super.key,
    required this.state,
    required this.isDestinationMode,
  });

  @override
  Widget build(BuildContext context) {
    final menuButton = MechanixIconButton.standard(
      key: const ValueKey('explorer_menu_button'),
      type: IconButtonType.rounded,
      icon: const ImageIcon(AssetImage(FileIcons.moreVert)),
      onPressed: state.openMenu,
    );

    if (isDestinationMode) {
      return Row(
        key: const ValueKey('paste_destination_actions'),
        mainAxisSize: MainAxisSize.min,
        children: [
          MechanixIconButton.standard(
            key: const ValueKey('explorer_paste_button'),
            type: IconButtonType.rounded,
            icon: const ImageIcon(AssetImage(FileIcons.check)),
            onPressed: () {
              state.handlePaste();
              state.modeNotifier.value = ExplorerMode.browsing;
            },
          ),
          menuButton,
        ],
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: state.selectionModeNotifier,
      builder: (context, selecting, _) {
        if (!selecting) {
          return Row(
            key: const ValueKey('normal_actions'),
            mainAxisSize: MainAxisSize.min,
            children: [
              MechanixIconButton.standard(
                key: const ValueKey('explorer_search_button'),
                type: IconButtonType.rounded,
                icon: const ImageIcon(AssetImage(FileIcons.search)),
                onPressed: state.onSearchPressed,
              ),
              menuButton,
            ],
          );
        }

        return ValueListenableBuilder<Set<String>>(
          valueListenable: state.selectedPathsNotifier,
          builder: (context, selectedPaths, _) {
            final hasSelection = selectedPaths.isNotEmpty;

            return Row(
              key: const ValueKey('selection_actions'),
              mainAxisSize: MainAxisSize.min,
              children: [
                MechanixIconButton.standard(
                  type: IconButtonType.rounded,
                  icon: const ImageIcon(AssetImage(FileIcons.checkCircle)),
                  onPressed: state.handleSelectAll,
                ),
                MechanixIconButton.standard(
                  type: IconButtonType.rounded,
                  icon: const ImageIcon(AssetImage(FileIcons.copy)),
                  onPressed: hasSelection ? state.handleCopy : null,
                ),
                MechanixIconButton.standard(
                  type: IconButtonType.rounded,
                  icon: const ImageIcon(AssetImage(FileIcons.move)),
                  onPressed: hasSelection ? state.handleMove : null,
                ),
                menuButton,
              ],
            );
          },
        );
      },
    );
  }
}
