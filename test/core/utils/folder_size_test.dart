import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/folder_size.dart';

void main() {
  tearDown(() => AppFileSystem.instance = const LocalFileSystem());

  test('adds up the files in a folder; a file has none', () async {
    final fs = MemoryFileSystem();
    fs.file('/dir/a.bin')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(5, 0));
    fs.file('/dir/sub/b.bin')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(7, 0));
    AppFileSystem.instance = fs;

    expect(await FolderSizeTask('/dir').result, 12);
    expect(await loadFolderSize('/dir/a.bin'), isNull);
  });

  test('measures a real folder in the background, and can stop', () async {
    final dir = (const LocalFileSystem()).systemTempDirectory.createTempSync(
      'folder_size',
    );
    addTearDown(() => dir.deleteSync(recursive: true));
    dir.childFile('a.bin').writeAsBytesSync(List.filled(9, 0));

    expect(await FolderSizeTask(dir.path).result, 9);

    final stopped = FolderSizeTask(dir.path)..cancel();
    expect(await stopped.result, isNull);
  });
}
