import 'dart:convert';

import 'package:ai_home_decor/bloc/mask_editor/mask_editor_bloc.dart';
import 'package:ai_home_decor/core/image_utils.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2x2 PNG; the mask renderer can rasterize it without a device.
final _photoPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGM8me/FwMDA'
  'xMDAwMDAAAASwQGGpMofZwAAAABJRU5ErkJggg==',
);

class _MemoryTokenStore extends TokenStore {
  @override
  Future<String?> readAccess() async => null;
  @override
  Future<String?> readRefresh() async => null;
  @override
  Future<void> save({required String access, required String refresh}) async {}
  @override
  Future<void> clear() async {}
}

class _FakeProjectRepository extends ProjectRepository {
  _FakeProjectRepository() : super(ApiClient(tokenStore: _MemoryTokenStore()));

  List<int>? uploadedMask;
  String? uploadedProjectId;

  @override
  Future<Project> uploadMask(String projectId, List<int> pngBytes) async {
    uploadedProjectId = projectId;
    uploadedMask = pngBytes;
    return Project(
      id: projectId,
      width: 2,
      height: 2,
      photoUrl: '/api/media/projects/$projectId/photo.jpg',
      thumbUrl: '/api/media/projects/$projectId/thumb.jpg',
      maskUrl: '/api/media/projects/$projectId/mask.png',
      createdAt: DateTime(2026, 11, 28),
    );
  }
}

final _project = Project(
  id: 'project-1',
  width: 2,
  height: 2,
  photoUrl: '/api/media/projects/project-1/photo.jpg',
  thumbUrl: '/api/media/projects/project-1/thumb.jpg',
  createdAt: DateTime(2026, 11, 28),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'strokes accumulate, undo, and switch tools without the screen',
    () async {
      final photo = await decodeUiImage(_photoPng);
      final bloc = MaskEditorBloc(
        repository: _FakeProjectRepository(),
        project: _project,
        photo: photo,
      );
      addTearDown(bloc.close);

      final started = bloc.stream.firstWhere(
        (state) => state.strokes.length == 1,
      );
      bloc.add(const MaskStrokeStarted(Offset(0.2, 0.3)));
      expect((await started).strokes.single.points, [const Offset(0.2, 0.3)]);

      final extended = bloc.stream.firstWhere(
        (state) => state.strokes.single.points.length == 2,
      );
      bloc.add(const MaskStrokeExtended(Offset(0.4, 0.5)));
      final drawn = await extended;
      expect(drawn.strokes.single.points.last, const Offset(0.4, 0.5));

      final erased = bloc.stream.firstWhere((state) => state.eraser);
      bloc.add(const MaskEraserChanged(true));
      expect((await erased).eraser, isTrue);

      final brushed = bloc.stream.firstWhere((state) => state.brush == 0.1);
      bloc.add(const MaskBrushChanged(0.1));
      expect((await brushed).brush, 0.1);

      final undone = bloc.stream.firstWhere((state) => state.strokes.isEmpty);
      bloc.add(const MaskUndoRequested());
      expect((await undone).strokes, isEmpty);
    },
  );

  test(
    'saving rasterizes the mask and uploads it through the repository',
    () async {
      final repository = _FakeProjectRepository();
      final photo = await decodeUiImage(_photoPng);
      final bloc = MaskEditorBloc(
        repository: repository,
        project: _project,
        photo: photo,
      );
      addTearDown(bloc.close);

      final dot = bloc.stream.firstWhere((state) => state.hasStrokes);
      bloc.add(const MaskDotAdded(Offset(0.5, 0.5)));
      await dot;

      final saved = bloc.stream.firstWhere((state) => state.prepared != null);
      bloc.add(const MaskSaveRequested());
      final state = await saved;

      expect(state.saving, isFalse);
      expect(repository.uploadedProjectId, 'project-1');
      expect(repository.uploadedMask, isNotEmpty);
      expect(state.prepared!.project.maskUrl, isNotNull);
      expect(state.prepared!.mask.width, 2);

      final cleared = bloc.stream.firstWhere((state) => state.prepared == null);
      bloc.add(const MaskPreparationHandled());
      expect((await cleared).prepared, isNull);
    },
  );
}
