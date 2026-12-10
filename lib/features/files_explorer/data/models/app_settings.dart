/// User settings stored in shared preferences.
class AppSettings {
  final bool showHiddenFiles;

  const AppSettings({required this.showHiddenFiles});

  @override
  String toString() => 'AppSettings(showHiddenFiles: $showHiddenFiles)';

  AppSettings copyWith({bool? showHiddenFiles}) {
    return AppSettings(
      showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
    );
  }
}
