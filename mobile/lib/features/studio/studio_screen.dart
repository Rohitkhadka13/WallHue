import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../bloc/studio/studio_bloc.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../models/project.dart';
import '../../repositories/project_repository.dart';
import '../result/result_screen.dart';
import 'wall_preview_painter.dart';

class StudioScreen extends StatelessWidget {
  const StudioScreen({super.key, required this.project, this.photo, this.mask});

  final Project project;

  /// Provided by the mask editor for an instant start; otherwise loaded.
  final ui.Image? photo;
  final ui.Image? mask;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          StudioBloc(repository: context.read<ProjectRepository>())..add(
            StudioStarted(
              project: project,
              photo: photo,
              mask: mask,
              color: wallPalette[3].color,
            ),
          ),
      child: const _StudioView(),
    );
  }
}

class _StudioView extends StatelessWidget {
  const _StudioView();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<StudioBloc, StudioState>(
      listenWhen: (previous, current) =>
          previous.notice != current.notice ||
          previous.rendered != current.rendered,
      listener: _onStateChanged,
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Studio'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: hairline),
                    ),
                    child: const Text(
                      'Live preview',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Stack(
            children: [
              if (state.status == StudioStatus.loading)
                const Center(child: CircularProgressIndicator())
              else if (state.status == StudioStatus.failure)
                _buildLoadError(context, state)
              else if (state.isReady)
                _buildEditor(context, state)
              else
                const SizedBox.shrink(),
              if (state.rendering) const _RenderingOverlay(),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onStateChanged(BuildContext context, StudioState state) async {
    final bloc = context.read<StudioBloc>();

    final notice = state.notice;
    if (notice != null) {
      bloc.add(const StudioNoticeShown());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    }

    final rendered = state.rendered;
    if (rendered != null) {
      final photo = state.photo;
      bloc.add(const StudioRenderedHandled());
      if (photo != null) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ResultScreen(render: rendered, original: photo),
          ),
        );
      }
    }
  }

  Widget _buildLoadError(BuildContext context, StudioState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.image_not_supported_outlined, color: muted),
            const SizedBox(height: 16),
            Text(
              state.error ?? 'Could not open this room.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, height: 1.5),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () =>
                  context.read<StudioBloc>().add(const StudioRetryRequested()),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor(BuildContext context, StudioState state) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: ColoredBox(
                color: const Color(0xFFE9E2D6),
                child: CustomPaint(
                  painter: WallPreviewPainter(
                    photo: state.photo!,
                    mask: state.mask!,
                    color: state.color,
                    strength: state.strength,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        ),
        _buildPanel(context, state),
      ],
    );
  }

  Widget _buildPanel(BuildContext context, StudioState state) {
    final bloc = context.read<StudioBloc>();
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text(
                  'Wall color',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _pickCustomColor(context, state.color),
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Custom'),
                ),
              ],
            ),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: wallPalette.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final entry = wallPalette[index];
                  final selected =
                      state.color.toARGB32() == entry.color.toARGB32();
                  return GestureDetector(
                    onTap: () => bloc.add(StudioColorSelected(entry.color)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: entry.color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? ink : hairline,
                              width: selected ? 2.5 : 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: selected
                              ? Icon(
                                  Icons.check,
                                  size: 18,
                                  color: contrastOn(entry.color),
                                )
                              : null,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          entry.name,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected ? ink : muted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Text(
                  'Intensity',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  '${(state.strength * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ],
            ),
            Slider(
              value: state.strength,
              onChanged: (value) => bloc.add(StudioStrengthChanged(value)),
            ),
            const SizedBox(height: 2),
            FilledButton.icon(
              onPressed: state.rendering
                  ? null
                  : () => bloc.add(const StudioRenderRequested()),
              icon: const Icon(Icons.auto_awesome, size: 20),
              label: const Text('Render full quality'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCustomColor(BuildContext context, Color current) async {
    var draft = current;
    final chosen = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom wall color'),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        content: SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: current,
              onColorChanged: (value) => draft = value,
              colorPickerWidth: 280,
              enableAlpha: false,
              portraitOnly: true,
              hexInputBar: true,
              labelTypes: const [],
              pickerAreaHeightPercent: 0.7,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft),
            child: const Text('Use color'),
          ),
        ],
      ),
    );
    if (chosen != null && context.mounted) {
      context.read<StudioBloc>().add(StudioColorSelected(chosen));
    }
  }
}

class _RenderingOverlay extends StatelessWidget {
  const _RenderingOverlay();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          const ModalBarrier(dismissible: false, color: Color(0x66000000)),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Rendering your walls…',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'A few seconds for a full-size image.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
