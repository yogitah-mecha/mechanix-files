import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// The app bar of a file preview: back, the file name, and the copy and
/// info actions.
PreferredSizeWidget buildPreviewAppBar({
  required BuildContext context,
  required String path,
  required BuildContext rootContext,
  FileExplorerPageState? state,
  Color? backgroundColor,
}) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;

  return MechanixAppBar.small(
    automaticallyImplyLeading: false,
    backgroundColor: backgroundColor ?? Colors.transparent,
    leading: MechanixIconButton.standard(
      key: const ValueKey('preview_back_button'),
      type: IconButtonType.rounded,
      icon: const ImageIcon(AssetImage(FileIcons.back)),
      onPressed: () => Navigator.pop(context),
    ),
    title: Text(
      p.basename(path),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
    ),
    actions: [
      /// COPY
      MechanixIconButton.standard(
        key: const ValueKey('preview_copy_button'),
        type: IconButtonType.rounded,
        icon: const ImageIcon(AssetImage(FileIcons.copy)),
        onPressed: () {
          rootContext.read<FilesBloc>().add(StartCopyMode([path]));
          state?.selectedPathsNotifier.value = {};
          Navigator.popUntil(context, (route) => route.isFirst);
        },
      ),

      /// INFO
      MechanixIconButton.standard(
        key: const ValueKey('preview_info_button'),
        type: IconButtonType.rounded,
        icon: const ImageIcon(AssetImage(FileIcons.info)),
        onPressed: () {
          rootContext.read<FilesBloc>().add(FetchFileDetails(path));

          MechanixBottomSheet.showModal<void>(
            context: rootContext,
            builder: (sheetContext) {
              return FileDetailsDialog(
                path: path,
                onClose: () => Navigator.pop(sheetContext),
              );
            },
          );
        },
      ),
    ],
  );
}
