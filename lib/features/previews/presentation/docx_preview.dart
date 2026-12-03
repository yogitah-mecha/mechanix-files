import 'package:docx_viewer/docx_viewer.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:flutter/material.dart';

class DocxPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;
  final BuildContext rootContext;

  const DocxPreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<DocxPreview> createState() => _DocxPreviewState();
}

class _DocxPreviewState extends State<DocxPreview> {
  String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: buildPreviewAppBar(
        context: context,
        path: widget.filePath,
        state: widget.state,
        rootContext: widget.rootContext,
      ),

      body: Column(
        children: [
          if (errorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: colorScheme.errorContainer.withValues(alpha: 0.3),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: colorScheme.error),

                  const SizedBox(width: 8),

                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          Expanded(
            child: Container(
              color: colorScheme.surfaceContainerLowest,

              child: DocxView(
                filePath: widget.filePath,
                fontSize: 16,
                onError: (error) {
                  setState(() {
                    errorMessage = error.toString();
                  });
                  showAppSnackbar(context, error.toString());
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
