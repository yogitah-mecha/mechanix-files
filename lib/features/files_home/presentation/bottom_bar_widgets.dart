import 'package:mechanix_files/core/constants/icons.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

/// App bar actions on the Locations page while a copy or move waits for a
/// destination: paste (disabled here, a location must be opened first) and
/// the paste menu.
class HomePasteDestinationActions extends StatelessWidget {
  final VoidCallback onMenu;

  const HomePasteDestinationActions({super.key, required this.onMenu});

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const ValueKey('home_paste_destination_actions'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const MechanixIconButton.standard(
          type: IconButtonType.rounded,
          icon: ImageIcon(AssetImage(FileIcons.check)),
          onPressed: null,
        ),
        MechanixIconButton.standard(
          key: const ValueKey('home_menu_button'),
          type: IconButtonType.rounded,
          icon: const ImageIcon(AssetImage(FileIcons.moreVert)),
          onPressed: onMenu,
        ),
      ],
    );
  }
}
