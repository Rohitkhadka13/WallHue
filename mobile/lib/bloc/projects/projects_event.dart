part of 'projects_bloc.dart';

@immutable
sealed class ProjectsEvent extends Equatable {
  const ProjectsEvent();

  @override
  List<Object?> get props => const [];
}

final class ProjectsStarted extends ProjectsEvent {
  const ProjectsStarted();
}

final class ProjectsRefreshed extends ProjectsEvent {
  const ProjectsRefreshed();
}

/// Gallery/camera choice; the bloc handles picking.
final class ProjectUploadRequested extends ProjectsEvent {
  const ProjectUploadRequested({required this.source});

  final RoomPhotoSource source;

  @override
  List<Object?> get props => [source];
}

/// Reopens a saved room without a mask; the bloc fetches and decodes its photo.
final class ProjectPhotoRequested extends ProjectsEvent {
  const ProjectPhotoRequested(this.project);

  final Project project;

  @override
  List<Object?> get props => [project.id];
}

final class ProjectDeleteRequested extends ProjectsEvent {
  const ProjectDeleteRequested(this.project);

  final Project project;

  @override
  List<Object?> get props => [project.id];
}

final class ProjectsNoticeShown extends ProjectsEvent {
  const ProjectsNoticeShown();
}

final class ProjectPhotoHandled extends ProjectsEvent {
  const ProjectPhotoHandled();
}
