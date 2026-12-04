part of 'result_bloc.dart';

enum ResultStatus { loading, ready, failure, missing }

enum ResultOperation { saving, sharing }

@immutable
class ResultState extends Equatable {
  const ResultState({
    this.status = ResultStatus.loading,
    this.bytes,
    this.error,
    this.showOriginal = false,
    this.operation,
    this.notice,
  });

  final ResultStatus status;
  final Uint8List? bytes;
  final String? error;
  final bool showOriginal;
  final ResultOperation? operation;

  /// One-shot snackbar text. Cleared by [ResultNoticeShown].
  final String? notice;

  bool get canExport => status == ResultStatus.ready && bytes != null;

  ResultState copyWith({
    ResultStatus? status,
    Uint8List? bytes,
    String? error,
    bool? showOriginal,
    ResultOperation? operation,
    String? notice,
    bool clearError = false,
    bool clearOperation = false,
    bool clearNotice = false,
  }) {
    return ResultState(
      status: status ?? this.status,
      bytes: bytes ?? this.bytes,
      error: clearError ? null : (error ?? this.error),
      showOriginal: showOriginal ?? this.showOriginal,
      operation: clearOperation ? null : (operation ?? this.operation),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }

  @override
  List<Object?> get props => [
    status,
    bytes,
    error,
    showOriginal,
    operation,
    notice,
  ];
}
