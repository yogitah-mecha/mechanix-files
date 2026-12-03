import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:photo_view/photo_view.dart';

class ImagePreview extends StatelessWidget {
  final String imagePath;
  final FileExplorerPageState? state;

  const ImagePreview({super.key, required this.imagePath, this.state});
  bool get isSvg => imagePath.toLowerCase().endsWith('.svg');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,

      /// APP BAR
      appBar: buildPreviewAppBar(
        context: context,
        path: imagePath,
        state: state,
        rootContext: context,
      ),

      /// IMAGE VIEWER
      body:
          isSvg
              ? _SvgViewer(imagePath: imagePath)
              : _RasterViewer(imagePath: imagePath),
    );
  }
}

class _RasterViewer extends StatelessWidget {
  final String imagePath;

  const _RasterViewer({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    final file = AppFileSystem.instance.file(imagePath);
    if (!file.existsSync() || file.lengthSync() == 0) {
      return Center(
        child: Text(
          'Image file is empty',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final bytes = file.readAsBytesSync();
    return Center(
      child: PhotoView(
        imageProvider: MemoryImage(bytes),
        backgroundDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
        ),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 2,
      ),
    );
  }
}

class _SvgViewer extends StatelessWidget {
  final String imagePath;

  const _SvgViewer({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    final file = AppFileSystem.instance.file(imagePath);
    if (!file.existsSync() || file.lengthSync() == 0) {
      return Center(
        child: Text(
          'Image file is empty',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final bytes = file.readAsBytesSync();
    return Center(
      child: PhotoView.customChild(
        backgroundDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
        ),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 2,
        child: SvgPicture.memory(
          bytes,
          fit: BoxFit.contain,
          placeholderBuilder: (_) => const CircularProgressIndicator(),
        ),
      ),
    );
  }
}
