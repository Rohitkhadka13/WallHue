import 'dart:ui' as ui;

import 'package:ai_home_decor/core/image_utils.dart';
import 'package:ai_home_decor/models/photo_source.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/services/photo_picker_service.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'projects_event.dart';
part 'projects_state.dart';

/// Owns the home project list and every project/media operation.
class ProjectsBloc extends Bloc<ProjectsEvent, ProjectsState> {
  ProjectsBloc({
    required ProjectRepository repository,
    required PhotoPickerService photoPicker,
  }) : _repository = repository,
       _photoPicker = photoPicker,
       super(const ProjectsState()) {
    on<ProjectsStarted>(_onStarted);
    on<ProjectsRefreshed>(_onRefreshed);
    on<ProjectUploadRequested>(_onUpload);
    on<ProjectPhotoRequested>(_onPhotoRequested);
    on<ProjectDeleteRequested>(_onDelete);
    on<ProjectsNoticeShown>(_onNoticeShown);
    on<ProjectPhotoHandled>(_onPhotoHandled);
  }

  final ProjectRepository _repository;
  final PhotoPickerService _photoPicker;

  Future<void> _onStarted(
    ProjectsStarted event,
    Emitter<ProjectsState> emit,
  ) async {
    emit(state.copyWith(status: ProjectsStatus.loading, clearError: true));
    await _load(emit);
  }

  Future<void> _onRefreshed(
    ProjectsRefreshed event,
    Emitter<ProjectsState> emit,
  ) async {
    emit(state.copyWith(isRefreshing: true, clearError: true));
    await _load(emit);
  }

  Future<void> _load(Emitter<ProjectsState> emit) async {
    try {
      final headers = await _repository.imageHeaders();
      final projects = await _repository.listProjects();
      if (isClosed) return;
      emit(
        state.copyWith(
          status: ProjectsStatus.ready,
          projects: projects,
          imageHeaders: headers,
          baseUrl: _repository.baseUrl,
          isRefreshing: false,
          clearError: true,
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: ProjectsStatus.failure,
          error: apiErrorMessage(error),
          baseUrl: _repository.baseUrl,
          isRefreshing: false,
        ),
      );
    }
  }

  Future<void> _onUpload(
    ProjectUploadRequested event,
    Emitter<ProjectsState> emit,
  ) async {
    if (state.operation != null) return;

    // The picker lives in a service, so the screen never touches the plugin.
    late final PickedPhoto? picked;
    try {
      picked = await _photoPicker.pick(event.source);
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          notice: event.source == RoomPhotoSource.camera
              ? 'Could not open the camera.'
              : 'Could not open the gallery.',
        ),
      );
      return;
    }
    if (picked == null || isClosed) return;

    emit(
      state.copyWith(
        operation: 'Uploading your room…',
        clearError: true,
        clearNotice: true,
      ),
    );

    late final Project project;
    late final ui.Image photo;
    try {
      // Decode before uploading so a corrupt file cannot create an orphan
      // project on the server.
      photo = await decodeUiImage(picked.bytes);
      project = await _repository.createProject(
        bytes: picked.bytes,
        filename: picked.filename,
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(clearOperation: true, notice: apiErrorMessage(error)),
      );
      return;
    }

    var projects = state.projects;
    var headers = state.imageHeaders;
    try {
      headers = await _repository.imageHeaders();
      projects = await _repository.listProjects();
    } catch (_) {
      // The upload succeeded; keep the new room visible even if the refresh
      // failed. The next pull-to-refresh will reconcile the list.
      projects = [
        project,
        ...state.projects.where((item) => item.id != project.id),
      ];
    }
    if (isClosed) return;
    emit(
      state.copyWith(
        status: ProjectsStatus.ready,
        projects: projects,
        imageHeaders: headers,
        baseUrl: _repository.baseUrl,
        clearOperation: true,
        photoResult: ProjectPhotoResult(project: project, photo: photo),
      ),
    );
  }

  Future<void> _onPhotoRequested(
    ProjectPhotoRequested event,
    Emitter<ProjectsState> emit,
  ) async {
    if (state.operation != null) return;
    emit(
      state.copyWith(
        operation: 'Opening your room…',
        clearNotice: true,
        clearPhotoResult: true,
      ),
    );

    try {
      final bytes = await _repository.downloadImage(event.project.photoUrl);
      final photo = await decodeUiImage(bytes);
      if (isClosed) return;
      emit(
        state.copyWith(
          clearOperation: true,
          photoResult: ProjectPhotoResult(project: event.project, photo: photo),
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(clearOperation: true, notice: apiErrorMessage(error)),
      );
    }
  }

  Future<void> _onDelete(
    ProjectDeleteRequested event,
    Emitter<ProjectsState> emit,
  ) async {
    if (state.operation != null) return;
    emit(
      state.copyWith(
        operation: 'Deleting room…',
        clearNotice: true,
        clearPhotoResult: true,
      ),
    );

    try {
      await _repository.deleteProject(event.project.id);
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(clearOperation: true, notice: apiErrorMessage(error)),
      );
      return;
    }

    var projects = state.projects
        .where((project) => project.id != event.project.id)
        .toList(growable: false);
    var headers = state.imageHeaders;
    try {
      headers = await _repository.imageHeaders();
      projects = await _repository.listProjects();
    } catch (_) {
      // The delete succeeded; keep the local removal and let the next refresh
      // reconcile the list.
    }
    if (isClosed) return;
    emit(
      state.copyWith(
        status: ProjectsStatus.ready,
        projects: projects,
        imageHeaders: headers,
        baseUrl: _repository.baseUrl,
        clearOperation: true,
        notice: 'Room deleted.',
      ),
    );
  }

  void _onNoticeShown(ProjectsNoticeShown event, Emitter<ProjectsState> emit) {
    if (state.notice != null) emit(state.copyWith(clearNotice: true));
  }

  void _onPhotoHandled(ProjectPhotoHandled event, Emitter<ProjectsState> emit) {
    if (state.photoResult != null) {
      emit(state.copyWith(clearPhotoResult: true));
    }
  }
}
