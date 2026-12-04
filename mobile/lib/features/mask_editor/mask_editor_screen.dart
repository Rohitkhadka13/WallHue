import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/mask_editor/mask_editor_bloc.dart';
import '../../core/theme.dart';
import '../../models/project.dart';
import '../../repositories/project_repository.dart';
import '../studio/studio_screen.dart';
import 'mask_editor_painter.dart';

class MaskEditorScreen extends StatelessWidget {
  const MaskEditorScreen({
    super.key,
    required this.project,
    required this.photo,
  });

  final Project project;
  final ui.Image photo;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MaskEditorBloc(
        repository: context.read<ProjectRepository>(),
        project: project,
        photo: photo,
      ),
      child: const _MaskEditorView(),
    );
  }
}

class _MaskEditorView extends StatelessWidget {
  const _MaskEditorView();

  static const _canvasBackground = Color(0xFF171513);

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<MaskEditorBloc, MaskEditorState>(
      listenWhen: (previous, current) =>
          previous.notice != current.notice ||
          previous.prepared != current.prepared,
      listener: _onStateChanged,
      builder: (context, state) {
        final bloc = context.read<MaskEditorBloc>();
        return Scaffold(
          backgroundColor: _canvasBackground,
          appBar: AppBar(
            backgroundColor: _canvasBackground,
            foregroundColor: Colors.white,
            title: const Text(
              'Select the wall',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
            actions: [
              IconButton(
                onPressed: state.hasStrokes
                    ? () => bloc.add(const MaskUndoRequested())
                    : null,
                icon: const Icon(Icons.undo),
                tooltip: 'Undo',
              ),
              IconButton(
                onPressed: state.hasStrokes
                    ? () => _confirmClear(context)
                    : null,
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Clear mask',
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Stack(
            children: [
              SafeArea(
                top: false,
                child: Column(
                  children: [
                    Expanded(child: _buildCanvas(context, state)),
                    _buildToolbar(context, state),
                  ],
                ),
              ),
              if (state.saving) const _SavingOverlay(),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onStateChanged(
    BuildContext context,
    MaskEditorState state,
  ) async {
    final bloc = context.read<MaskEditorBloc>();

    final notice = state.notice;
    if (notice != null) {
      bloc.add(const MaskNoticeShown());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    }

    final prepared = state.prepared;
    if (prepared != null) {
      // Consume the request before pushing so returning from the studio does
      // not immediately open it again.
      bloc.add(const MaskPreparationHandled());
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => StudioScreen(
            project: prepared.project,
            photo: state.photo,
            mask: prepared.mask,
          ),
        ),
      );
    }
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the mask?'),
        content: const Text('This removes every brush stroke.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      context.read<MaskEditorBloc>().add(const MaskClearRequested());
    }
  }

  Offset _normalize(Offset local, Size display) {
    return Offset(
      (local.dx / display.width).clamp(0.0, 1.0),
      (local.dy / display.height).clamp(0.0, 1.0),
    );
  }

  Widget _buildCanvas(BuildContext context, MaskEditorState state) {
    final bloc = context.read<MaskEditorBloc>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSize = Size(
          math.max(1, constraints.maxWidth - 24),
          math.max(1, constraints.maxHeight - 20),
        );
        final imageSize = Size(
          state.photo.width.toDouble(),
          state.photo.height.toDouble(),
        );
        final fitted = applyBoxFit(BoxFit.contain, imageSize, maxSize);
        final display = fitted.destination;

        return Stack(
          children: [
            Center(
              child: SizedBox(
                width: display.width,
                height: display.height,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) => bloc.add(
                    MaskStrokeStarted(
                      _normalize(details.localPosition, display),
                    ),
                  ),
                  onPanUpdate: (details) => bloc.add(
                    MaskStrokeExtended(
                      _normalize(details.localPosition, display),
                    ),
                  ),
                  onPanEnd: (_) => bloc.add(const MaskStrokeEnded()),
                  onPanCancel: () => bloc.add(const MaskStrokeEnded()),
                  onTapUp: (details) => bloc.add(
                    MaskDotAdded(_normalize(details.localPosition, display)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: CustomPaint(
                      size: display,
                      painter: MaskEditorPainter(
                        photo: state.photo,
                        strokes: state.strokes,
                        accent: sage,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: const Text(
                    'Brush over the wall you want to repaint',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context, MaskEditorState state) {
    final bloc = context.read<MaskEditorBloc>();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: const BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _ToolButton(
                  icon: Icons.brush_outlined,
                  label: 'Brush',
                  selected: !state.eraser,
                  onTap: () => bloc.add(const MaskEraserChanged(false)),
                ),
                const SizedBox(width: 8),
                _ToolButton(
                  icon: Icons.auto_fix_normal,
                  label: 'Eraser',
                  selected: state.eraser,
                  onTap: () => bloc.add(const MaskEraserChanged(true)),
                ),
                const Spacer(),
                Text(
                  '${(state.brush * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.circle, size: 7, color: muted),
                Expanded(
                  child: Slider(
                    value: state.brush,
                    min: 0.025,
                    max: 0.16,
                    onChanged: (value) => bloc.add(MaskBrushChanged(value)),
                  ),
                ),
                const Icon(Icons.circle, size: 20, color: muted),
              ],
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: state.saving
                  ? null
                  : () => bloc.add(const MaskSaveRequested()),
              icon: const Icon(Icons.auto_awesome, size: 20),
              label: Text(state.saving ? 'Preparing…' : 'Preview colors'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavingOverlay extends StatelessWidget {
  const _SavingOverlay();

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
                    'Preparing your wall…',
                    style: TextStyle(fontWeight: FontWeight.w600),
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

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? ink : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? ink : hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: selected ? Colors.white : ink),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
