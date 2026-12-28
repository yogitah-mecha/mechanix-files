import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';

void main() {
  late MemoryFileSystem fs;
  late FileManagerController controller;

  List<String> shown() => [
    for (final entity in controller.paginatedEntities.value) entity.basename,
  ];

  setUp(() {
    fs = MemoryFileSystem();
    AppFileSystem.instance = fs;
    controller = FileManagerController();
  });

  tearDown(() {
    controller.dispose();
    AppFileSystem.instance = const LocalFileSystem();
  });

  test('sorts by date from the info read when loading', () async {
    final now = DateTime(2026, 12, 1);
    for (final (name, daysAgo) in [('old', 3), ('new', 1), ('mid', 2)]) {
      fs.file('/home/$name.txt')
        ..createSync(recursive: true)
        ..setLastModifiedSync(now.subtract(Duration(days: daysAgo)));
    }
    controller.syncSettings(
      showHidden: false,
      sortBy: SortBy.modTime.name,
      ascending: false,
    );

    await controller.openDirectory(fs.directory('/home'));

    expect(shown(), ['new.txt', 'mid.txt', 'old.txt']);
    expect(
      controller.infoOf('/home/new.txt')?.modified,
      now.subtract(const Duration(days: 1)),
    );
  });

  test('sorts by size, folders first', () async {
    fs.directory('/home/folder').createSync(recursive: true);
    fs.file('/home/big.bin').writeAsBytesSync(List.filled(30, 0));
    fs.file('/home/small.bin').writeAsBytesSync(List.filled(10, 0));
    controller.syncSettings(
      showHidden: false,
      sortBy: SortBy.size.name,
      ascending: true,
    );

    await controller.openDirectory(fs.directory('/home'));

    expect(shown(), ['folder', 'small.bin', 'big.bin']);
    expect(controller.infoOf('/home/big.bin')?.size, 30);
  });

  test('only the latest of overlapping loads is shown', () async {
    fs.file('/a/from_a.txt').createSync(recursive: true);
    fs.file('/b/from_b.txt').createSync(recursive: true);

    final first = controller.openDirectory(fs.directory('/a'));
    await controller.openDirectory(fs.directory('/b'));
    await first;

    expect(controller.getCurrentPath, '/b');
    expect(shown(), ['from_b.txt']);
  });

  test('another folder shows loading, not the previous folder', () async {
    fs.file('/a/from_a.txt').createSync(recursive: true);
    fs.file('/b/from_b.txt').createSync(recursive: true);
    await controller.openDirectory(fs.directory('/a'));

    final opening = controller.openDirectory(fs.directory('/b'));
    expect(controller.loading.value, isTrue);
    expect(shown(), isEmpty);
    await opening;

    expect(controller.loading.value, isFalse);
    expect(shown(), ['from_b.txt']);
  });

  test('a reload keeps the folder shown', () async {
    fs.file('/a/x.txt').createSync(recursive: true);
    await controller.openDirectory(fs.directory('/a'));
    var showedLoading = false;
    controller.loading.addListener(
      () => showedLoading |= controller.loading.value,
    );

    await controller.reload();

    expect(showedLoading, isFalse);
    expect(shown(), ['x.txt']);
  });

  test('loads after dispose are dropped', () async {
    fs.directory('/home').createSync();
    final closed = FileManagerController()..dispose();

    await closed.openDirectory(fs.directory('/home'));
    await closed.reload();
  });
}
