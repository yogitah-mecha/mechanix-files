import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

/// Shows [text] in a Mechanix snackbar at the top of the screen, as the Clock
/// and Music apps do.
void showAppSnackbar(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final hasAction = actionLabel != null && onAction != null;

  _appSnackbar(
    context,
    message: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
    actionLabel: actionLabel,
    onAction: onAction,
    // An action makes MechanixSnackbar persist by default; hide it anyway.
    persist: false,
  ).show(context, duration: Duration(seconds: hasAction ? 4 : 2));
}

/// Shows a snackbar whose text follows [text] (e.g. "Copying 12 items ·
/// 45%") and stays until closed with the returned controller.
MechanixSnackbarController showProgressSnackbar(
  BuildContext context,
  ValueListenable<String> text, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  return _appSnackbar(
    context,
    message: ValueListenableBuilder<String>(
      valueListenable: text,
      builder:
          (context, value, _) =>
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    actionLabel: actionLabel,
    onAction: onAction,
    persist: true,
  ).show(context);
}

/// The app's snackbar look: a 48px flat grey bar with the message and
/// action on one line.
MechanixSnackbar _appSnackbar(
  BuildContext context, {
  required Widget message,
  String? actionLabel,
  VoidCallback? onAction,
  required bool persist,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final hasAction = actionLabel != null && onAction != null;

  return MechanixSnackbar(
    position: MechanixSnackbarPosition.top,
    message: SizedBox(
      height: 48,
      child: Align(alignment: AlignmentDirectional.centerStart, child: message),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    action:
        hasAction
            ? MechanixSnackbarAction(label: actionLabel, onPressed: onAction)
            : null,
    // Message and action on one line, as in the design.
    layout: SnackbarLayout.inline,
    // Flat grey bar with no outline.
    backgroundColor: colorScheme.surfaceContainerHighest,
    foregroundColor: colorScheme.onSurface,
    borderColor: Colors.transparent,
    borderRadius: BorderRadius.circular(0),
    persist: persist,
  );
}
