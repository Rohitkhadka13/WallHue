import 'dart:ui' as ui;

import 'package:ai_home_decor/core/image_utils.dart';
import 'package:ai_home_decor/core/palette.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'studio_event.dart';
part 'studio_state.dart';

/// Loads the photo/mask pair and turns color choices into renders.
class StudioBloc extends Bloc<StudioEvent, StudioState> {
  StudioBloc({required ProjectRepository repository})
    : _repository = repository,
      super(const StudioState()) {
    on<StudioStarted>(_onStarted);
    on<StudioRetryRequested>(_onRetry);
    on<StudioColorSelected>(_onColorSelected);
    on<StudioStrengthChanged>(_onStrengthChanged);
    on<StudioRenderRequested>(_onRender);
    on<StudioRenderedHandled>(_onRenderedHandled);
    on<StudioNoticeShown>(_onNoticeShown);
  }

  final ProjectRepository _repository;

  Future<void> _onStarted(
    StudioStarted event,
    Emitter<StudioState> emit,
  ) async {
    emit(
      state.copyWith(
        status: StudioStatus.loading,
        project: event.project,
        color: event.color,
        strength: event.strength,
        clearError: true,
        clearNotice: true,
        clearRendered: true,
      ),
    );
    await _load(
      project: event.project,
      photoOverride: event.photo,
      maskOverride: event.mask,
      emit: emit,
    );
  }

  Future<void> _onRetry(
    StudioRetryRequested event,
    Emitter<StudioState> emit,
  ) async {
    final project = state.project;
    if (project == null) return;
    emit(
      state.copyWith(
        status: StudioStatus.loading,
        clearError: true,
        clearNotice: true,
        clearRendered: true,
      ),
    );
    await _load(project: project, emit: emit);
  }

  Future<void> _load({
    required Project project,
    required Emitter<StudioState> emit,
    ui.Image? photoOverride,
    ui.Image? maskOverride,
  }) async {
    try {
      final maskUrl = project.maskUrl;
      if (maskUrl == null) {
        throw ClientException('Paint a wall mask before opening the studio.');
      }

      final photo = photoOverride ?? await _downloadImage(project.photoUrl);
      final mask = maskOverride ?? await _downloadImage(maskUrl);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: StudioStatus.ready,
          photo: photo,
          mask: mask,
          clearError: true,
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: StudioStatus.failure,
          error: apiErrorMessage(error),
        ),
      );
    }
  }

  Future<ui.Image> _downloadImage(String path) async {
    final bytes = await _repository.downloadImage(path);
    return decodeUiImage(bytes);
  }

  void _onColorSelected(StudioColorSelected event, Emitter<StudioState> emit) {
    emit(state.copyWith(color: event.color));
  }

  void _onStrengthChanged(
    StudioStrengthChanged event,
    Emitter<StudioState> emit,
  ) {
    emit(state.copyWith(strength: event.strength.clamp(0.0, 1.0)));
  }

  Future<void> _onRender(
    StudioRenderRequested event,
    Emitter<StudioState> emit,
  ) async {
    if (state.rendering) return;
    final project = state.project;
    final photo = state.photo;
    if (project == null || photo == null) return;

    emit(
      state.copyWith(rendering: true, clearNotice: true, clearRendered: true),
    );

    try {
      final render = await _repository.createRender(
        project.id,
        color: hexFromColor(state.color),
        strength: state.strength,
      );
      if (isClosed) return;
      emit(state.copyWith(rendering: false, rendered: render));
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(rendering: false, notice: apiErrorMessage(error)));
    }
  }

  void _onRenderedHandled(
    StudioRenderedHandled event,
    Emitter<StudioState> emit,
  ) {
    if (state.rendered != null) emit(state.copyWith(clearRendered: true));
  }

  void _onNoticeShown(StudioNoticeShown event, Emitter<StudioState> emit) {
    if (state.notice != null) emit(state.copyWith(clearNotice: true));
  }
}
