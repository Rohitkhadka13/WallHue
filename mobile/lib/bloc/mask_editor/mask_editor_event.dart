part of 'mask_editor_bloc.dart';

@immutable
sealed class MaskEditorEvent extends Equatable {
  const MaskEditorEvent();

  @override
  List<Object?> get props => const [];
}

/// Points are image fractions (0..1), not pixels.
final class MaskStrokeStarted extends MaskEditorEvent {
  const MaskStrokeStarted(this.point);

  final ui.Offset point;

  @override
  List<Object?> get props => [point];
}

final class MaskStrokeExtended extends MaskEditorEvent {
  const MaskStrokeExtended(this.point);

  final ui.Offset point;

  @override
  List<Object?> get props => [point];
}

final class MaskStrokeEnded extends MaskEditorEvent {
  const MaskStrokeEnded();
}

final class MaskDotAdded extends MaskEditorEvent {
  const MaskDotAdded(this.point);

  final ui.Offset point;

  @override
  List<Object?> get props => [point];
}

final class MaskUndoRequested extends MaskEditorEvent {
  const MaskUndoRequested();
}

final class MaskClearRequested extends MaskEditorEvent {
  const MaskClearRequested();
}

final class MaskBrushChanged extends MaskEditorEvent {
  const MaskBrushChanged(this.brush);

  final double brush;

  @override
  List<Object?> get props => [brush];
}

final class MaskEraserChanged extends MaskEditorEvent {
  const MaskEraserChanged(this.eraser);

  final bool eraser;

  @override
  List<Object?> get props => [eraser];
}

final class MaskSaveRequested extends MaskEditorEvent {
  const MaskSaveRequested();
}

final class MaskNoticeShown extends MaskEditorEvent {
  const MaskNoticeShown();
}

final class MaskPreparationHandled extends MaskEditorEvent {
  const MaskPreparationHandled();
}
