part of 'result_bloc.dart';

@immutable
sealed class ResultEvent extends Equatable {
  const ResultEvent();

  @override
  List<Object?> get props => const [];
}

final class ResultStarted extends ResultEvent {
  const ResultStarted();
}

final class ResultRetryRequested extends ResultEvent {
  const ResultRetryRequested();
}

final class ResultCompareStarted extends ResultEvent {
  const ResultCompareStarted();
}

final class ResultCompareEnded extends ResultEvent {
  const ResultCompareEnded();
}

final class ResultSaveRequested extends ResultEvent {
  const ResultSaveRequested();
}

final class ResultShareRequested extends ResultEvent {
  const ResultShareRequested();
}

final class ResultNoticeShown extends ResultEvent {
  const ResultNoticeShown();
}
