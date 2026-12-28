# 📁 Mechanix Files

Mechanix Files is the file manager for the Mecha Comet, made in Flutter for
Flutter eLinux. Browse, search, organise and preview your files, on the
device, on USB drives and on connected phones.

## 📦 Install Guide

### 📝 Pre-requisites

- [Flutter-Elinux SDK](https://github.com/flutter-elinux/flutter-elinux)
- [Dart SDK](https://dart.dev/get-dart)

### 🚀 Steps to run Files App

1. Clone the repository:

    ```sh
    git clone https://github.com/mecha-org/mechanix-files
    cd mechanix-files
    ```

2. Install Flutter dependencies:

    ```sh
    flutter-elinux pub get
    ```

3. Build and run:

    ```sh
    flutter-elinux build elinux
    flutter-elinux run
    ```

## 🔑 Key Features

- **Browse**: Home with storage usage, Recent files, and your folders;
  show or hide hidden files; sort by name, date, type or size.
- **USB drives and phones**: Mount, open and eject USB drives (UDisks2);
  browse connected phones.
- **Organise**: New folder, rename, copy, cut and paste, Move to, and
  New folder with the selected items. Name clashes ask to Replace or
  Skip, one by one or for all.
- **Safe copy and move**: Progress with Cancel. Free space and write
  access are checked first. A move to another drive copies, waits until
  the copy is on the disk, then deletes the original. Replace keeps the
  old item until the new one is complete.
- **Zip**: Compress items into a zip and extract zips, with progress.
- **Search**: Search by name, with tags to filter by file type.
- **Trash**: Move to trash, restore, delete permanently, or empty the trash.
- **Previews**: Text and code (with syntax highlighting, search and
  editing), images (crop and rotate), audio, video, PDF and Word (DOCX).
- **Open with**: Open a file in another app, or in its default app.
- **Details**: Size, dates, location and permissions of a file or folder.

## ⚙️ Options

- **Open a folder or file at start**: set `MECHANIX_FILES_OPEN_PATH` to an
  absolute path or a `file://` URI. A file opens in its folder, then in
  the preview.

    ```sh
    MECHANIX_FILES_OPEN_PATH=/home/mecha/Documents ./build/elinux/x64/release/bundle/mechanix_files
    ```

## 🧪 Development

- **Unit tests**:

    ```sh
    flutter-elinux test
    ```

- **Integration tests** (run the app with an in-memory file system):

    ```sh
    flutter-elinux test integration_test/<name>_test.dart
    ```

## 🗂️ Project Structure

```text
lib/
  core/            constants, services, utils
  features/
    files_home/    home page, storage and USB drives
    files_explorer/ folder view, copy/move, zip, details
    previews/      text, image, audio, video, PDF and DOCX previews
    recents/       recent files
    search/        search page and tags
    trash/         trash
  l10n/            strings
test/              unit tests
integration_test/  integration tests
```
