# Changelog

All notable changes to Mechanix Files are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Locations page with storage usage, USB drives (mount, open, eject) and
  connected phones.
- Clipboard copy and cut, Move to, New folder with the selected items, and
  Open with (in menus and in the preview app bar).
- Sort by name, date, type or size.
- Search page with file type tags and recent searches.
- Image preview with crop and rotate, saved as a copy.
- PDF preview with page navigation, search and a password sheet.
- Code and text preview with view and edit modes, syntax highlighting and
  fast search.
- ZIP extraction, and ZIP compression with progress, cancel and undo.
- Trash: delete permanently, empty trash and restore.
- Error sheets for files, storage, copy and move (no space, no permission,
  damaged or unsupported files).
- File details: two-line location; long press copies it.
- Registered MIME types, so the app can open supported files by default.
- Integration tests for actions, previews and scroll position.

### Changed

- New UI built on the mechanix.dart widgets, theme and colour scheme.
- Redesigned audio, video and DOCX previews.
- Recent files use explorer-style rows with a long-press menu.
- Copy and move work like KDE: write access, removable sources and free
  space are checked first, and errors name the failing end (source or
  destination).
- A move to another storage copies, waits until the copy is on the disk
  (one sync), then deletes the originals.
- Replace keeps the old item until the new one is complete, and reports
  any part of the old item that couldn't be deleted.
- Replace during a copy shows progress and Cancel.
- Folders load in the background with a loading spinner; free space and
  folder sizes are measured off the main thread.
- Copied files and folders keep their modified dates and permissions.

### Fixed

- Data loss when a move to another storage failed partway or was
  cancelled.
- A stopped move could leave name conflicts that a later copy asked about
  and replaced.
- Going back to a folder jumped to the top of the list.
- A false "removed" USB message at startup.
- MP3 cover art not showing.

## [1.0.0] - 2026-08-19

### Added

- File browsing, Recent files and search.
- Create, rename, copy, move and delete files and folders, with name
  conflict handling.
- Previews for images, audio, video, PDF, DOCX and text.
- Trash.
- Multiple selection and Select all.
- Open a folder or file at start with `MECHANIX_FILES_OPEN_PATH`.
- Desktop entry and app icon.
- Show the frame rate with `SHOW_FPS=true`.
- Localised and pluralised copy and move messages.

### Changed

- Package renamed from `files` to `mechanix_files`.
- Upgraded the `pdfrx` dependency.

### Fixed

- Moving an item onto its own path, and copy conflict resolution.
- Select all, search counts and scroll position.
- Renaming when moving items into a new folder.
- Copy action for files opened from Recent.
- No page transition when opening a given path.