part of 'studio_bloc.dart';

enum StudioStatus { initial, loading, ready, failure }

@immutable
class StudioState extends Equatable {
  const StudioState({
    this.status = StudioStatus.initial,
    this.project,
    this.photo,
    this.mask,
    this.color = const ui.Color(0xFFC96F4A),
    this.strength = 1.0,
    this.rendering = false,
    this.error,
    this.notice,
    this.rendered,
  });

  final StudioStatus status;
  final Project? project;
  final ui.Image? photo;
  final ui.Image? mask;
  final ui.Color color;
  final double strength;
  final bool rendering;
  final String? error;

  /// One-shot snackbar text. Cleared by [StudioNoticeShown].
  final String? notice;

  /// One-shot result ready for navigation. Cleared by
  /// [StudioRenderedHandled].
  final RenderJob? rendered;

  bool get isReady =>
      status == StudioStatus.ready && photo != null && mask != null;

  StudioState copyWith({
    StudioStatus? status,
    Project? project,
    ui.Image? photo,
    ui.Image? mask,
    ui.Color? color,
    double? strength,
    bool? rendering,
    String? error,
    String? notice,
    RenderJob? rendered,
    bool clearError = false,
    bool clearNotice = false,
    bool clearRendered = false,
  }) {
    return StudioState(
      status: status ?? this.status,
      project: project ?? this.project,
      photo: photo ?? this.photo,
      mask: mask ?? this.mask,
      color: color ?? this.color,
      strength: strength ?? this.strength,
      rendering: rendering ?? this.rendering,
      error: clearError ? null : (error ?? this.error),
      notice: clearNotice ? null : (notice ?? this.notice),
      rendered: clearRendered ? null : (rendered ?? this.rendered),
    );
  }

  @override
  List<Object?> get props => [
    status,
    project?.id,
    photo,
    mask,
    color,
    strength,
    rendering,
    error,
    notice,
    rendered?.id,
  ];
}
