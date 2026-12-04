import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/services/result_export_service.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'result_event.dart';
part 'result_state.dart';

/// Loads the protected render and runs save/share through the export service.
class ResultBloc extends Bloc<ResultEvent, ResultState> {
  ResultBloc({
    required ProjectRepository repository,
    required ResultExportService exportService,
    required RenderJob render,
  }) : _repository = repository,
       _exportService = exportService,
       _render = render,
       super(
         ResultState(
           status: render.resultUrl == null
               ? ResultStatus.missing
               : ResultStatus.loading,
         ),
       ) {
    on<ResultStarted>(_onStarted);
    on<ResultRetryRequested>(_onRetry);
    on<ResultCompareStarted>(_onCompareStarted);
    on<ResultCompareEnded>(_onCompareEnded);
    on<ResultSaveRequested>(_onSave);
    on<ResultShareRequested>(_onShare);
    on<ResultNoticeShown>(_onNoticeShown);
  }

  final ProjectRepository _repository;
  final ResultExportService _exportService;
  final RenderJob _render;

  Future<void> _onStarted(
    ResultStarted event,
    Emitter<ResultState> emit,
  ) async {
    await _load(emit);
  }

  Future<void> _onRetry(
    ResultRetryRequested event,
    Emitter<ResultState> emit,
  ) async {
    await _load(emit);
  }

  Future<void> _load(Emitter<ResultState> emit) async {
    final url = _render.resultUrl;
    if (url == null) {
      emit(state.copyWith(status: ResultStatus.missing, clearError: true));
      return;
    }

    emit(state.copyWith(status: ResultStatus.loading, clearError: true));
    try {
      final bytes = await _repository.downloadImage(url);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: ResultStatus.ready,
          bytes: bytes,
          clearError: true,
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(status: ResultStatus.failure, error: _messageFor(error)),
      );
    }
  }

  void _onCompareStarted(
    ResultCompareStarted event,
    Emitter<ResultState> emit,
  ) {
    emit(state.copyWith(showOriginal: true));
  }

  void _onCompareEnded(ResultCompareEnded event, Emitter<ResultState> emit) {
    emit(state.copyWith(showOriginal: false));
  }

  Future<void> _onSave(
    ResultSaveRequested event,
    Emitter<ResultState> emit,
  ) async {
    if (state.operation != null) return;
    emit(state.copyWith(operation: ResultOperation.saving, clearNotice: true));

    try {
      final bytes = await _ensureBytes(emit);
      await _exportService.saveToGallery(bytes);
      if (isClosed) return;
      emit(
        state.copyWith(clearOperation: true, notice: 'Saved to your gallery.'),
      );
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(clearOperation: true, notice: _messageFor(error)));
    }
  }

  Future<void> _onShare(
    ResultShareRequested event,
    Emitter<ResultState> emit,
  ) async {
    if (state.operation != null) return;
    emit(state.copyWith(operation: ResultOperation.sharing, clearNotice: true));

    try {
      final bytes = await _ensureBytes(emit);
      await _exportService.share(bytes);
      if (isClosed) return;
      emit(state.copyWith(clearOperation: true));
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(clearOperation: true, notice: _messageFor(error)));
    }
  }

  Future<Uint8List> _ensureBytes(Emitter<ResultState> emit) async {
    final cached = state.bytes;
    if (cached != null) return cached;

    final url = _render.resultUrl;
    if (url == null) throw const ExportException('This render has no image.');
    final bytes = await _repository.downloadImage(url);
    if (!isClosed) {
      emit(
        state.copyWith(
          status: ResultStatus.ready,
          bytes: bytes,
          clearError: true,
        ),
      );
    }
    return bytes;
  }

  void _onNoticeShown(ResultNoticeShown event, Emitter<ResultState> emit) {
    if (state.notice != null) emit(state.copyWith(clearNotice: true));
  }

  String _messageFor(Object error) {
    if (error is ExportException) return error.message;
    return apiErrorMessage(error);
  }
}
