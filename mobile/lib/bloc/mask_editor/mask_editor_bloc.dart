import 'dart:ui' as ui;

import 'package:ai_home_decor/core/mask_rendering.dart';
import 'package:ai_home_decor/models/mask_stroke.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'mask_editor_event.dart';
part 'mask_editor_state.dart';

/// Owns brush strokes, mask rendering, and the upload flow.
class MaskEditorBloc extends Bloc<MaskEditorEvent, MaskEditorState> {
  MaskEditorBloc({
    required ProjectRepository repository,
    required Project project,
    required ui.Image photo,
  }) : _repository = repository,
       super(MaskEditorState(project: project, photo: photo)) {
    on<MaskStrokeStarted>(_onStrokeStarted);
    on<MaskStrokeExtended>(_onStrokeExtended);
    on<MaskStrokeEnded>(_onStrokeEnded);
    on<MaskDotAdded>(_onDotAdded);
    on<MaskUndoRequested>(_onUndo);
    on<MaskClearRequested>(_onClear);
    on<MaskBrushChanged>(_onBrushChanged);
    on<MaskEraserChanged>(_onEraserChanged);
    on<MaskSaveRequested>(_onSave);
    on<MaskNoticeShown>(_onNoticeShown);
    on<MaskPreparationHandled>(_onPreparationHandled);
  }

  final ProjectRepository _repository;
  bool _drawing = false;

  void _onStrokeStarted(
    MaskStrokeStarted event,
    Emitter<MaskEditorState> emit,
  ) {
    _drawing = true;
    emit(
      state.copyWith(
        strokes: [
          ...state.strokes,
          MaskStroke(
            points: [event.point],
            width: state.brush,
            eraser: state.eraser,
          ),
        ],
        clearNotice: true,
      ),
    );
  }

  void _onStrokeExtended(
    MaskStrokeExtended event,
    Emitter<MaskEditorState> emit,
  ) {
    if (!_drawing || state.strokes.isEmpty) return;
    final stroke = state.strokes.last;
    if ((event.point - stroke.lastPoint).distance < 0.004) return;

    final updated = [...state.strokes];
    updated[updated.length - 1] = stroke.addPoint(event.point);
    emit(state.copyWith(strokes: updated));
  }

  void _onStrokeEnded(MaskStrokeEnded event, Emitter<MaskEditorState> emit) {
    _drawing = false;
  }

  void _onDotAdded(MaskDotAdded event, Emitter<MaskEditorState> emit) {
    emit(
      state.copyWith(
        strokes: [
          ...state.strokes,
          MaskStroke(
            points: [event.point],
            width: state.brush,
            eraser: state.eraser,
          ),
        ],
        clearNotice: true,
      ),
    );
  }

  void _onUndo(MaskUndoRequested event, Emitter<MaskEditorState> emit) {
    if (state.strokes.isEmpty) return;
    _drawing = false;
    emit(
      state.copyWith(
        strokes: state.strokes.sublist(0, state.strokes.length - 1),
      ),
    );
  }

  void _onClear(MaskClearRequested event, Emitter<MaskEditorState> emit) {
    if (state.strokes.isEmpty) return;
    _drawing = false;
    emit(state.copyWith(strokes: const []));
  }

  void _onBrushChanged(MaskBrushChanged event, Emitter<MaskEditorState> emit) {
    emit(state.copyWith(brush: event.brush.clamp(0.025, 0.16)));
  }

  void _onEraserChanged(
    MaskEraserChanged event,
    Emitter<MaskEditorState> emit,
  ) {
    emit(state.copyWith(eraser: event.eraser));
  }

  Future<void> _onSave(
    MaskSaveRequested event,
    Emitter<MaskEditorState> emit,
  ) async {
    if (state.saving) return;
    if (state.strokes.isEmpty ||
        state.strokes.every((stroke) => stroke.eraser)) {
      emit(state.copyWith(notice: 'Brush over a wall first.'));
      return;
    }

    emit(state.copyWith(saving: true, clearNotice: true, clearPrepared: true));

    try {
      final mask = await renderMaskPng(state.photo, state.strokes);
      final project = await _repository.uploadMask(
        state.project.id,
        mask.pngBytes,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          saving: false,
          prepared: MaskPreparation(project: project, mask: mask.image),
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(saving: false, notice: apiErrorMessage(error)));
    }
  }

  void _onNoticeShown(MaskNoticeShown event, Emitter<MaskEditorState> emit) {
    if (state.notice != null) emit(state.copyWith(clearNotice: true));
  }

  void _onPreparationHandled(
    MaskPreparationHandled event,
    Emitter<MaskEditorState> emit,
  ) {
    if (state.prepared != null) {
      emit(state.copyWith(clearPrepared: true));
    }
  }
}
