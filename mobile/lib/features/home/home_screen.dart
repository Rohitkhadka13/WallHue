import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/projects/projects_bloc.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../models/project.dart';
import '../../repositories/project_repository.dart';
import '../../services/photo_picker_service.dart';
import '../mask_editor/mask_editor_screen.dart';
import '../studio/studio_screen.dart';
import 'widgets/account_sheet.dart';
import 'widgets/project_card.dart';
import 'widgets/source_sheet.dart';

/// Home route; all project/media work happens inside [ProjectsBloc].
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ProjectsBloc(
        repository: context.read<ProjectRepository>(),
        photoPicker: context.read<PhotoPickerService>(),
      )..add(const ProjectsStarted()),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ProjectsBloc, ProjectsState>(
      listenWhen: (previous, current) =>
          previous.notice != current.notice ||
          previous.photoResult != current.photoResult,
      listener: _onStateChanged,
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: clay,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(width: 12, height: 12),
                ),
                SizedBox(width: 9),
                Text('Wallhue'),
              ],
            ),
            actions: [
              IconButton(
                onPressed: state.isBusy
                    ? null
                    : () => showAccountSheet(context),
                icon: const Icon(Icons.account_circle_outlined),
                tooltip: 'Account',
              ),
              IconButton(
                onPressed: state.isBusy ? null : () => _refresh(context),
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: state.isBusy ? null : () => _startUpload(context),
            backgroundColor: ink,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('New room'),
          ),
          body: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () => _refresh(context),
                child: _buildBody(context, state),
              ),
              if (state.operation != null)
                _BusyOverlay(label: state.operation!),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onStateChanged(
    BuildContext context,
    ProjectsState state,
  ) async {
    final bloc = context.read<ProjectsBloc>();

    final notice = state.notice;
    if (notice != null) {
      bloc.add(const ProjectsNoticeShown());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    }

    final result = state.photoResult;
    if (result != null) {
      // Clear the one-shot request before navigating so the listener cannot
      // open the editor a second time while this route is on top.
      bloc.add(const ProjectPhotoHandled());
      await _openEditor(context, result);
      if (context.mounted) bloc.add(const ProjectsRefreshed());
    }
  }

  Future<void> _openEditor(
    BuildContext context,
    ProjectPhotoResult result,
  ) async {
    final Widget screen;
    if (result.project.hasMask) {
      screen = StudioScreen(project: result.project, photo: result.photo);
    } else {
      screen = MaskEditorScreen(project: result.project, photo: result.photo);
    }
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _startUpload(BuildContext context) async {
    final source = await showRoomSourceSheet(context);
    if (source == null || !context.mounted) return;
    // The bloc opens the camera/gallery and reports picker failures.
    context.read<ProjectsBloc>().add(ProjectUploadRequested(source: source));
  }

  Future<void> _openProject(BuildContext context, Project project) async {
    if (project.hasMask) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => StudioScreen(project: project)),
      );
      if (context.mounted) {
        context.read<ProjectsBloc>().add(const ProjectsRefreshed());
      }
      return;
    }
    context.read<ProjectsBloc>().add(ProjectPhotoRequested(project));
  }

  Future<void> _confirmDelete(BuildContext context, Project project) async {
    HapticFeedback.mediumImpact();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this room?'),
        content: const Text(
          'The photo, mask, and renders will be removed from the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      context.read<ProjectsBloc>().add(ProjectDeleteRequested(project));
    }
  }

  /// Waits for the refresh to settle so `RefreshIndicator` keeps its spinner
  /// visible until the new list (or error) arrives.
  Future<void> _refresh(BuildContext context) {
    final bloc = context.read<ProjectsBloc>();
    final done = bloc.stream.firstWhere(
      (state) =>
          !state.isRefreshing &&
          (state.status == ProjectsStatus.ready ||
              state.status == ProjectsStatus.failure),
    );
    bloc.add(const ProjectsRefreshed());
    return done;
  }

  Widget _buildBody(BuildContext context, ProjectsState state) {
    if (state.projects.isEmpty &&
        (state.status == ProjectsStatus.initial ||
            state.status == ProjectsStatus.loading)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.status == ProjectsStatus.failure) {
      return _buildError(context, state);
    }
    if (state.projects.isEmpty) {
      return _buildEmpty(context);
    }
    return _buildGrid(context, state);
  }

  Widget _buildEmpty(BuildContext context) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: hairline),
                  ),
                  child: const Icon(
                    Icons.chair_outlined,
                    size: 40,
                    color: clay,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Start with your room',
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Take a photo of a wall you want to change. Paint over the '
                  'wall, pick a color, and see it before you buy a single can.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, height: 1.5),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => _startUpload(context),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                  label: const Text('Choose a photo'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context, ProjectsState state) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 96),
      children: [
        const Icon(Icons.cloud_off_outlined, size: 40, color: muted),
        const SizedBox(height: 16),
        Text(
          'Cannot reach the studio',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          state.error ?? 'Something went wrong.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.5),
        ),
        const SizedBox(height: 20),
        Center(
          child: OutlinedButton(
            onPressed: () => _refresh(context),
            child: const Text('Try again'),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Start the backend with:\n'
          'uvicorn app.main:app --host 0.0.0.0 --port 8000',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: muted, height: 1.6),
        ),
        const SizedBox(height: 8),
        Text(
          'Server: ${state.baseUrl ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: muted),
        ),
      ],
    );
  }

  Widget _buildGrid(BuildContext context, ProjectsState state) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your rooms',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Repaint walls. Keep the light.',
                  style: TextStyle(color: muted),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final project = state.projects[index];
              return ProjectCard(
                project: project,
                imageUrl: absoluteMediaUrl(
                  state.baseUrl ?? '',
                  project.thumbUrl,
                ),
                headers: state.imageHeaders,
                dateLabel: _formatDate(project.createdAt),
                onTap: () => _openProject(context, project),
                onLongPress: () => _confirmDelete(context, project),
              );
            }, childCount: state.projects.length),
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) =>
      '${date.day} ${_months[date.month - 1]} ${date.year}';
}

class _BusyOverlay extends StatelessWidget {
  const _BusyOverlay({required this.label});

  final String label;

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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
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
