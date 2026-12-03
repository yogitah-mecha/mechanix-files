import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:widgets/widgets.dart';

import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';

class PdfPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;
  final BuildContext rootContext;

  const PdfPreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<PdfPreview> createState() => _PdfPreviewState();
}

class _PdfPreviewState extends State<PdfPreview> {
  final PdfViewerController _controller = PdfViewerController();
  bool showError = false;

  @override
  void initState() {
    super.initState();

    Pdfrx.pdfiumModulePath = AppPaths.pdfiumModulePath;
  }

  Future<String?> showPasswordSheet() async {
    final TextEditingController controllerText = TextEditingController();
    final FocusNode focusNode = FocusNode();

    return MechanixBottomSheet.showModal<String>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            final l10n = AppLocalizations.of(ctx)!;
            final theme = Theme.of(ctx);
            final colorScheme = theme.colorScheme;
            final isEmpty = controllerText.text.trim().isEmpty;

            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.enterPdfPassword,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                        MechanixIconButton.standard(
                          type: IconButtonType.rounded,
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx, null),
                        ),
                      ],
                    ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                      child: MechanixTextField.outlined(
                        key: const ValueKey('pdf_password_field'),
                        controller: controllerText,
                        focusNode: focusNode,
                        autofocus: true,
                        obscureText: true,
                        hintText: l10n.enterPassword,
                        errorText:
                            showError && isEmpty ? l10n.passwordError : null,
                        textInputAction: TextInputAction.done,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                        suffixIcon: MechanixIconButton.standard(
                          type: IconButtonType.rounded,
                          icon: const ImageIcon(AssetImage(FileIcons.clear)),
                          onPressed: () {
                            controllerText.clear();
                            setState(() => showError = true);
                          },
                        ),
                        onChanged: (_) => setState(() => showError = true),
                        onSubmitted: (_) {
                          Navigator.pop(ctx, controllerText.text.trim());
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: buildPreviewAppBar(
        context: context,
        path: widget.filePath,
        state: widget.state,
        rootContext: widget.rootContext,
      ),
      body: PdfViewer.file(
        widget.filePath,
        controller: _controller,

        passwordProvider: () async {
          final result = await showPasswordSheet();

          if (result == null) {
            if (mounted) Navigator.pop(context);
            return null;
          }

          return result;
        },

        firstAttemptByEmptyPassword: true,
        params: PdfViewerParams(
          backgroundColor: colorScheme.surfaceContainerLowest,
          errorBannerBuilder: (context, error, stack, document) {
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}
