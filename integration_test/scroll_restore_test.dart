import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart';
import 'package:mechanix_files/features/files_home/presentation/files_home.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:mechanix_files/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MemoryFileSystem fs;

  setUp(() {
    fs = MemoryFileSystem();
    fs.directory(AppPaths.homeDir).createSync(recursive: true);
    fs.directory(AppPaths.downloadsDir).createSync(recursive: true);
    fs.directory(AppPaths.trashFilesDir).createSync(recursive: true);
    // Enough folders to scroll.
    for (var i = 0; i < 30; i++) {
      final name = 'folder_${i.toString().padLeft(2, '0')}';
      fs
          .directory('${AppPaths.documentsDir}/$name')
          .createSync(recursive: true);
    }
    AppFileSystem.instance = fs;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('going back to a folder keeps its scroll position', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(FileHomePage));
    final l10n = AppLocalizations.of(context)!;

    await tester.tap(find.text(l10n.documents));
    await tester.pumpAndSettle();

    final list = find.descendant(
      of: find.byType(ExplorerListSection),
      matching: find.byType(ListView),
    );
    double offset() => tester.widget<ListView>(list).controller!.offset;

    await tester.drag(list, const Offset(0, -500));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(0));

    // Open a folder now on screen; it's empty.
    final rows = find.descendant(
      of: find.byType(ExplorerListSection),
      matching: find.byType(MiddleEllipsisText),
    );
    await tester.tap(rows.hitTestable().first);
    await tester.pumpAndSettle();
    expect(list, findsNothing);

    await tester.tap(find.byKey(const ValueKey('explorer_back_button')));
    await tester.pumpAndSettle();

    expect(offset(), moreOrLessEquals(before, epsilon: 1));
  });
}
