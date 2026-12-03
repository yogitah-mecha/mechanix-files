import 'package:flutter/widgets.dart';
import 'package:widgets/widgets.dart';

/// Shows [text] in a Mechanix snackbar at the top of the screen, as the
/// Clock and Music apps do.
void showAppSnackbar(BuildContext context, String text) {
  MechanixSnackbar.text(
    position: MechanixSnackbarPosition.top,
    text: text,
  ).show(context, duration: const Duration(seconds: 2));
}
