part of 'studio_bloc.dart';

@immutable
sealed class StudioEvent extends Equatable {
  const StudioEvent();

  @override
  List<Object?> get props => const [];
}

/// Starts the editor; [photo] and [mask] skip the download when already loaded.
final class StudioStarted extends StudioEvent {
  const StudioStarted({
    required this.project,
    this.photo,
    this.mask,
    this.color = const ui.Color(0xFFC96F4A),
    this.strength = 1.0,
  });

  final Project project;
  final ui.Image? photo;
  final ui.Image? mask;
  final ui.Color color;
  final double strength;

  @override
  List<Object?> get props => [project.id, photo, mask, color, strength];
}

final class StudioRetryRequested extends StudioEvent {
  const StudioRetryRequested();
}

final class StudioColorSelected extends StudioEvent {
  const StudioColorSelected(this.color);

  final ui.Color color;

  @override
  List<Object?> get props => [color];
}

final class StudioStrengthChanged extends StudioEvent {
  const StudioStrengthChanged(this.strength);

  final double strength;

  @override
  List<Object?> get props => [strength];
}

final class StudioRenderRequested extends StudioEvent {
  const StudioRenderRequested();
}

final class StudioRenderedHandled extends StudioEvent {
  const StudioRenderedHandled();
}

final class StudioNoticeShown extends StudioEvent {
  const StudioNoticeShown();
}
