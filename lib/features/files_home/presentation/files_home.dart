import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/paste_menu.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/files_home/presentation/bottom_bar_widgets.dart';
import 'package:mechanix_files/features/recents/presentation/recent_files.dart';
import 'package:mechanix_files/features/trash/presentation/trash.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:widgets/widgets.dart';

class FileHomePage extends StatefulWidget {
  final String title;
  final List<FileItem> path;

  const FileHomePage({super.key, this.title = "", this.path = const []});

  @override
  FileHomePageState createState() => FileHomePageState();
}

class FileHomePageState extends State<FileHomePage> {
  final downloadsDir = AppPaths.downloadsDir;
  final documentsDir = AppPaths.documentsDir;
  final homeDir = AppPaths.homeDir;
  final recentDir = AppPaths.recentDir;

  @override
  void initState() {
    super.initState();
    _handleAutoNavigation();
  }

  void _handleAutoNavigation() {
    if (widget.path.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => FileExplorerPage(
                startPath: "/${widget.path.map((e) => e.name).join("/")}",
                path: widget.path,
              ),
        ),
      );
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      FilesBloc,
      FilesState,
      ({
        bool isCopyMode,
        bool isMoveMode,
        List<String> copiedPaths,
        List<String> movePaths,
      })
    >(
      selector:
          (state) => (
            isCopyMode: state.isCopyMode,
            isMoveMode: state.isMoveMode,
            copiedPaths: state.copiedPaths,
            movePaths: state.movedPaths,
          ),
      builder: (context, selectionState) {
        final isPickingDestination =
            selectionState.isCopyMode || selectionState.isMoveMode;
        final title =
            isPickingDestination
                ? (selectionState.isCopyMode
                    ? AppLocalizations.of(
                      context,
                    )!.copyItems(selectionState.copiedPaths.length)
                    : AppLocalizations.of(
                      context,
                    )!.moveItems(selectionState.movePaths.length))
                : AppLocalizations.of(context)!.filesHomeTitle;

        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        return Scaffold(
          backgroundColor: colorScheme.surfaceContainerLowest,
          appBar: MechanixAppBar.small(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.transparent,
            title: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            actions: [
              if (isPickingDestination)
                HomePasteDestinationActions(
                  onMenu: () {
                    MechanixBottomSheet.showModal<void>(
                      context: context,
                      builder:
                          (sheetContext) => PasteActionsMenu(
                            controller: FileManagerController(),
                            closePasteActionsSheet:
                                () => Navigator.pop(sheetContext),
                            isHomePage: true,
                          ),
                    );
                  },
                ),
            ],
          ),

          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const MechanixDivider(space: 1),

                  MechanixList(
                    children: [
                      _LocationTile(
                        icon: FileIcons.home,
                        label: l10n.homeDirectory,
                        onTap: () => onTap(context, homeDir, l10n.homeDirectory),
                      ),
                      _LocationTile(
                        icon: FileIcons.recent,
                        label: l10n.recent,
                        onTap: () => onTap(context, recentDir, l10n.recent),
                      ),
                      _LocationTile(
                        icon: FileIcons.downloads,
                        label: l10n.downloads,
                        onTap:
                            () => onTap(context, downloadsDir, l10n.downloads),
                      ),
                      _LocationTile(
                        icon: FileIcons.homeDocuments,
                        label: l10n.documents,
                        onTap:
                            () => onTap(context, documentsDir, l10n.documents),
                      ),
                      _LocationTile(
                        icon: FileIcons.delete,
                        label: l10n.trash,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TrashPage(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  const MechanixDivider(space: 1),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      l10n.hardDriveTitle,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),

                  MechanixList(
                    children: [
                      _LocationTile(
                        icon: FileIcons.hardDrive,
                        label: l10n.root,
                        onTap: () => onTap(context, "/", l10n.root),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void onTap(BuildContext context, String path, String title) {
    if (path == recentDir) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RecentFilesExplorerPage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => FileExplorerPage(startPath: path)),
      );
    }
  }
}

List<FileItem> pathToSegments(String fullPath) {
  // Remove leading/trailing slashes, then split
  final segments =
      fullPath.split('/').where((segment) => segment.isNotEmpty).toList();

  return segments.map((name) {
    return FileItem(name: name, type: 'dir', children: null);
  }).toList();
}

/// A row of the Locations page: an icon, the name and a chevron.
class _LocationTile extends StatelessWidget {
  final String icon;
  final String label;
  final VoidCallback onTap;

  const _LocationTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MechanixListTile(
      minHeight: 56,
      gap: 16,
      leadingIconColor: colorScheme.onSurfaceVariant,
      leadingWidgets: [ImageIcon(AssetImage(icon), size: 24)],
      label: Text(
        label,
        style: theme.textTheme.titleMedium?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      trailingWidgets: [
        Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
      ],
      onTap: onTap,
    );
  }
}
