part of 'projects_bloc.dart';

enum ProjectsStatus { initial, loading, ready, failure }

/// Decoded project photo waiting for the editor route.
///
/// Cleared by [ProjectPhotoHandled] before navigation so the listener cannot
/// open the editor twice.
class ProjectPhotoResult extends Equatable {
  const ProjectPhotoResult({required this.project, required this.photo});

  final Project project;
  final ui.Image photo;

  @override
  List<Object?> get props => [project.id, photo];
}

@immutable
class ProjectsState extends Equatable {
  const ProjectsState({
    this.status = ProjectsStatus.initial,
    this.projects = const [],
    this.imageHeaders = const {},
    this.baseUrl,
    this.error,
    this.operation,
    this.notice,
    this.photoResult,
    this.isRefreshing = false,
  });

  final ProjectsStatus status;
  final List<Project> projects;
  final Map<String, String> imageHeaders;
  final String? baseUrl;
  final String? error;

  /// Label for the full-screen operation overlay, or null when idle.
  final String? operation;

  /// One-shot snackbar text. Cleared by [ProjectsNoticeShown].
  final String? notice;

  /// One-shot navigation request for the mask/studio editor.
  final ProjectPhotoResult? photoResult;

  final bool isRefreshing;

  bool get isBusy => operation != null;

  ProjectsState copyWith({
    ProjectsStatus? status,
    List<Project>? projects,
    Map<String, String>? imageHeaders,
    String? baseUrl,
    String? error,
    String? operation,
    String? notice,
    ProjectPhotoResult? photoResult,
    bool? isRefreshing,
    bool clearError = false,
    bool clearOperation = false,
    bool clearNotice = false,
    bool clearPhotoResult = false,
  }) {
    return ProjectsState(
      status: status ?? this.status,
      projects: projects ?? this.projects,
      imageHeaders: imageHeaders ?? this.imageHeaders,
      baseUrl: baseUrl ?? this.baseUrl,
      error: clearError ? null : (error ?? this.error),
      operation: clearOperation ? null : (operation ?? this.operation),
      notice: clearNotice ? null : (notice ?? this.notice),
      photoResult: clearPhotoResult ? null : (photoResult ?? this.photoResult),
      isRefreshing: isRefreshing ?? this.isRefreshing,
    );
  }

  @override
  List<Object?> get props => [
    status,
    projects,
    imageHeaders,
    baseUrl,
    error,
    operation,
    notice,
    photoResult,
    isRefreshing,
  ];
}
