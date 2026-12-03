import 'package:file/file.dart';
import 'dart:ui';

import 'package:ellipsized_text/ellipsized_text.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/single_select_action_menu.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

class TrashListSection extends StatelessWidget {
  final FileManagerController controller;
  final ScrollController scrollController;

  const TrashListSection({
    super.key,
    required this.controller,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<FileExplorerPageState>();
    final isSearching = state?.isSearching ?? false;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ValueListenableBuilder<List<FileSystemEntity>>(
      valueListenable: controller.paginatedEntities,
      builder: (context, entities, _) {
        if (entities.isEmpty) {
          // Show message if folder is empty
          return Center(
            child: Text(
              isSearching
                  ? AppLocalizations.of(context)!.emptySearchResultsMessage
                  : AppLocalizations.of(context)!.emptyFolderMessage,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }

        // Move newly created folder to top
        if (controller.newFolderPath != null) {
          entities.sort((a, b) {
            if (a.path == controller.newFolderPath) return -1;
            if (b.path == controller.newFolderPath) return 1;
            return 0;
          });
        }

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
          ),
          child: ListView.builder(
            controller: scrollController,
            padding: const EdgeInsets.only(bottom: 80),
            itemCount: entities.length,
            itemBuilder: (context, index) {
              final entity = entities[index];
              final title = controller.getDisplayName(entity);
              final modified = entity.statSync().modified;

              return Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 1,
                ), // spacing between items
                child: GestureDetector(
                  onSecondaryTap: () {
                    showSingleSelectActionsSheet(
                      context,
                      path: entity.path,
                      controller: controller,
                      state: state!,
                    );
                  },
                  onLongPress: () {
                    showSingleSelectActionsSheet(
                      context,
                      path: entity.path,
                      controller: controller,
                      state: state!,
                    );
                  },
                  child: MechanixListTile(
                    minHeight: 64,
                    gap: 16,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    leadingIconColor: colorScheme.onSurfaceVariant,
                    leadingWidgets: [
                      ImageIcon(AssetImage(entity.iconPath), size: 24),
                    ],

                    /// Title + Date
                    label: EllipsizedText(
                      title,
                      type: EllipsisType.middle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                    supportingText: formatModifiedTime(context, modified),
                    trailingWidgets: [
                      if (FileManager.isDirectory(entity))
                        Icon(
                          Icons.chevron_right,
                          color: colorScheme.onSurfaceVariant,
                          size: 24,
                        ),
                    ],

                    onTap: () async {
                      if (FileManager.isDirectory(entity)) {
                        await controller.openDirectory(entity);
                        scrollController.jumpTo(0);
                      } else {
                        // TODO: open file
                      }
                    },
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
