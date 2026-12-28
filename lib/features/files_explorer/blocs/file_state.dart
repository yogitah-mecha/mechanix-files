import 'package:equatable/equatable.dart';
import 'package:file/file.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';

class FilesState extends Equatable {
  final bool loading;
  final String? error;

  /// Details of a failed copy or move, set with [error].
  final FileOperationError? operationError;

  final bool isCopyMode;
  final List<String> copiedPaths;
  final List<String> conflictingPaths;
  final String conflictDestinationPath;

  final bool isMoveMode;
  final List<String> movedPaths;

  /// Items the current paste has copied or moved, for "N items copied".
  final int pastedCount;

  /// The current paste was cancelled while replacing.
  final bool pasteCancelled;

  final String currentSortBy;
  final bool isAscending;

  final FileStat? fileDetails;
  final bool showHiddenFiles;
  final int currentPage;
  final bool hasMorePages;

  const FilesState({
    this.loading = false,
    this.error,
    this.operationError,

    this.isCopyMode = false,
    this.copiedPaths = const [],
    this.conflictingPaths = const [],
    required this.conflictDestinationPath,

    this.isMoveMode = false,
    this.movedPaths = const [],
    this.pastedCount = 0,
    this.pasteCancelled = false,

    this.currentSortBy = '',
    this.isAscending = false,
    this.fileDetails,
    this.showHiddenFiles = false,
    this.currentPage = 1,
    this.hasMorePages = true,
  });

  FilesState copyWith({
    bool? loading,

    /// Pass null to clear the error; leave out to keep it.
    Object? error = _keepError,

    /// Kept with the error, cleared with it.
    FileOperationError? operationError,

    bool? isCopyMode,
    List<String>? copiedPaths,
    List<String>? conflictingPaths,
    String? conflictDestinationPath,

    bool? isMoveMode,
    List<String>? movedPaths,
    int? pastedCount,
    bool? pasteCancelled,

    String? currentSortBy,
    bool? isAscending,
    FileStat? fileDetails,
    bool? showHiddenFiles,
    int? currentPage,
    bool? hasMorePages,
  }) {
    return FilesState(
      loading: loading ?? this.loading,
      error: identical(error, _keepError) ? this.error : error as String?,
      operationError:
          operationError ??
          (identical(error, _keepError) ? this.operationError : null),
      isCopyMode: isCopyMode ?? this.isCopyMode,
      copiedPaths: copiedPaths ?? this.copiedPaths,
      isMoveMode: isMoveMode ?? this.isMoveMode,
      movedPaths: movedPaths ?? this.movedPaths,
      pastedCount: pastedCount ?? this.pastedCount,
      pasteCancelled: pasteCancelled ?? this.pasteCancelled,
      currentSortBy: currentSortBy ?? this.currentSortBy,
      isAscending: isAscending ?? this.isAscending,
      fileDetails: fileDetails ?? this.fileDetails,
      showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
      conflictingPaths: conflictingPaths ?? this.conflictingPaths,
      conflictDestinationPath:
          conflictDestinationPath ?? this.conflictDestinationPath,
      currentPage: currentPage ?? this.currentPage,
      hasMorePages: hasMorePages ?? this.hasMorePages,
    );
  }

  @override
  List<Object?> get props => [
    loading,
    isCopyMode,
    copiedPaths,
    error,
    operationError,
    isMoveMode,
    movedPaths,
    pastedCount,
    pasteCancelled,
    currentSortBy,
    fileDetails,
    conflictingPaths,
    conflictDestinationPath,
    currentPage,
    hasMorePages,
    isAscending,
    showHiddenFiles,
  ];
}

/// Default for [FilesState.copyWith]'s error, so `error: null` clears it.
const _keepError = _KeepError();

class _KeepError {
  const _KeepError();
}
