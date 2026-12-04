part of 'mask_editor_bloc.dart';

/// Uploaded mask plus the updated project, ready for the studio route.
class MaskPreparation extends Equatable {
  const MaskPreparation({required this.project, required this.mask});

  final Project project;
  final ui.Image mask;

  @override
  List<Object?> get props => [project.id, mask];
}

@immutable
class MaskEditorState extends Equatable {
  const MaskEditorState({
    required this.project,
    required this.photo,
    this.strokes = const [],
    this.eraser = false,
    this.brush = 0.07,
    this.saving = false,
    this.notice,
    this.prepared,
  });

  final Project project;
  final ui.Image photo;
  final List<MaskStroke> strokes;
  final bool eraser;
  final double brush;
  final bool saving;

  /// One-shot snackbar text. Cleared by [MaskNoticeShown].
  final String? notice;

  /// One-shot request to open the studio. Cleared by
  /// [MaskPreparationHandled].
  final MaskPreparation? prepared;

  bool get hasStrokes => strokes.isNotEmpty;

  MaskEditorState copyWith({
    List<MaskStroke>? strokes,
    bool? eraser,
    double? brush,
    bool? saving,
    String? notice,
    MaskPreparation? prepared,
    bool clearNotice = false,
    bool clearPrepared = false,
  }) {
    return MaskEditorState(
      project: project,
      photo: photo,
      strokes: strokes ?? this.strokes,
      eraser: eraser ?? this.eraser,
      brush: brush ?? this.brush,
      saving: saving ?? this.saving,
      notice: clearNotice ? null : (notice ?? this.notice),
      prepared: clearPrepared ? null : (prepared ?? this.prepared),
    );
  }

  @override
  List<Object?> get props => [
    project.id,
    photo,
    strokes,
    eraser,
    brush,
    saving,
    notice,
    prepared,
  ];
}
