import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Preview app bar: back, file name and Open with. [beforeOpenWith]
/// runs first, e.g. to pause playback.
PreferredSizeWidget buildPreviewAppBar({
  required BuildContext context,
  required String path,
  Color? backgroundColor,
  Future<void> Function()? beforeOpenWith,
}) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;

  return MechanixAppBar.small(
    automaticallyImplyLeading: false,
    backgroundColor: backgroundColor ?? Colors.transparent,
    leading: MechanixIconButton.standard(
      key: const ValueKey('preview_back_button'),
      icon: ImageIcon(
        const AssetImage(FileIcons.back),
        color: colorScheme.onSurface,
      ),
      onPressed: () => Navigator.pop(context),
    ),
    title: Text(
      p.basename(path),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
    ),
    actions: [
      MechanixIconButton.standard(
        key: const ValueKey('preview_open_with_button'),
        type: IconButtonType.rounded,
        icon: ImageIcon(
          const AssetImage(FileIcons.openWith),
          color: colorScheme.onSurface,
        ),
        onPressed: () => _openWith(context, path, beforeOpenWith),
      ),
    ],
  );
}

/// The portal's app chooser; the preview stays open behind it.
Future<void> _openWith(
  BuildContext context,
  String path,
  Future<void> Function()? beforeOpenWith,
) async {
  await beforeOpenWith?.call();
  final result = await OpenWithService.openWith(path);
  if (result == OpenWithResult.failed && context.mounted) {
    showAppSnackbar(context, AppLocalizations.of(context)!.noOtherAppCanOpen);
  }
}
