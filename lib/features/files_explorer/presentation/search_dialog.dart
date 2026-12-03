import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

class SearchOverlayController {
  OverlayEntry? _searchOverlayEntry;

  final FocusNode _focusNode = FocusNode();

  final ValueNotifier<bool> isTextInputOpened = ValueNotifier(false);

  SearchOverlayController() {
    _focusNode.addListener(focusChange);
  }

  bool get isVisible => _searchOverlayEntry != null;

  void show(
    BuildContext context, {
    required ValueNotifier<String> searchQuery,
    required VoidCallback onClear,
    required Function(String) onSearch,
  }) {
    final overlay = Overlay.of(context);
    final controllerText = TextEditingController(text: searchQuery.value);
    final state = context.findAncestorStateOfType<FileExplorerPageState>();

    hide();

    _searchOverlayEntry = OverlayEntry(
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;

        return Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            color: colorScheme.surfaceContainerLow,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    /// Header
                    Align(
                      alignment: Alignment.centerRight,
                      child: MechanixIconButton.standard(
                        icon: const ImageIcon(AssetImage(FileIcons.arrowDown)),
                        onPressed: () {
                          controllerText.clear();
                          searchQuery.value = '';
                          onClear();
                          state?.clearSearch();
                        },
                      ),
                    ),

                    const SizedBox(height: 8),

                    MechanixSearchBar(
                      controller: controllerText,
                      focusNode: _focusNode,
                      hintText: AppLocalizations.of(context)!.searchHint,
                      leading: const ImageIcon(
                        AssetImage(FileIcons.search),
                        size: 24,
                      ),
                      trailing: [
                        MechanixIconButton.standard(
                          icon: const ImageIcon(AssetImage(FileIcons.clear)),
                          onPressed: () {
                            controllerText.clear();
                            searchQuery.value = '';
                            onSearch('');
                          },
                        ),
                      ],
                      textInputAction: TextInputAction.search,
                      onChanged: (query) {
                        searchQuery.value = query;
                        onSearch(query);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_searchOverlayEntry!);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (_focusNode.canRequestFocus) {
          _focusNode.requestFocus();
        }
      });
    });
  }

  void hide() {
    _searchOverlayEntry?.remove();
    _searchOverlayEntry = null;

    _focusNode.unfocus();
  }

  void dispose() {
    hide();

    _focusNode.removeListener(focusChange);
    _focusNode.dispose();

    isTextInputOpened.dispose();
  }

  Future<void> focusChange() async {
    isTextInputOpened.value = _focusNode.hasFocus;
  }
}
