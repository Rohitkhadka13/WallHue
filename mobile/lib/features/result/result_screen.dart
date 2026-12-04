import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/result/result_bloc.dart';
import '../../core/theme.dart';
import '../../models/project.dart';
import '../../repositories/project_repository.dart';
import '../../services/result_export_service.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.render, required this.original});

  final RenderJob render;
  final ui.Image original;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ResultBloc(
        repository: context.read<ProjectRepository>(),
        exportService: context.read<ResultExportService>(),
        render: render,
      )..add(const ResultStarted()),
      child: _ResultView(render: render, original: original),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.render, required this.original});

  final RenderJob render;
  final ui.Image original;

  static const _canvasBackground = Color(0xFF171513);

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ResultBloc, ResultState>(
      listenWhen: (previous, current) => previous.notice != current.notice,
      listener: (context, state) {
        final notice = state.notice;
        if (notice != null) {
          context.read<ResultBloc>().add(const ResultNoticeShown());
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(notice)));
        }
      },
      builder: (context, state) {
        final bloc = context.read<ResultBloc>();
        return Scaffold(
          backgroundColor: _canvasBackground,
          appBar: AppBar(
            backgroundColor: _canvasBackground,
            foregroundColor: Colors.white,
            title: const Text(
              'Your wall',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: const Color(0xFF26221E),
                            child: GestureDetector(
                              onLongPressStart: (_) =>
                                  bloc.add(const ResultCompareStarted()),
                              onLongPressEnd: (_) =>
                                  bloc.add(const ResultCompareEnded()),
                              onLongPressCancel: () =>
                                  bloc.add(const ResultCompareEnded()),
                              child: _buildImage(context, state),
                            ),
                          ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: _chip(
                              state.showOriginal
                                  ? 'Before'
                                  : 'Hold the photo to compare',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _buildPanel(context, state),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildImage(BuildContext context, ResultState state) {
    if (state.showOriginal) {
      return RawImage(
        image: original,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      );
    }

    switch (state.status) {
      case ResultStatus.loading:
        return const Center(
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: Colors.white70,
          ),
        );
      case ResultStatus.missing:
        return _brokenImage();
      case ResultStatus.failure:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: Colors.white54),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  state.error ?? 'Could not load this render.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => context.read<ResultBloc>().add(
                  const ResultRetryRequested(),
                ),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      case ResultStatus.ready:
        final bytes = state.bytes;
        if (bytes == null) return _brokenImage();
        return Image.memory(
          bytes,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );
    }
  }

  Widget _buildPanel(BuildContext context, ResultState state) {
    final bloc = context.read<ResultBloc>();
    final canExport = state.canExport && state.operation == null;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _caption,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Saved on the server at full resolution.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: canExport
                        ? () => bloc.add(const ResultSaveRequested())
                        : null,
                    icon: const Icon(Icons.download_outlined, size: 20),
                    label: Text(
                      state.operation == ResultOperation.saving
                          ? 'Saving…'
                          : 'Save',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: canExport
                        ? () => bloc.add(const ResultShareRequested())
                        : null,
                    icon: const Icon(Icons.ios_share, size: 20),
                    label: Text(
                      state.operation == ResultOperation.sharing
                          ? 'Sharing…'
                          : 'Share',
                    ),
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Try another color'),
            ),
          ],
        ),
      ),
    );
  }

  String get _caption {
    final color = render.params['color'];
    if (color is String && color.isNotEmpty) {
      return 'Fresh coat · $color';
    }
    return 'Fresh coat';
  }

  Widget _brokenImage() {
    return const Center(
      child: Icon(Icons.broken_image_outlined, color: Colors.white54),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
