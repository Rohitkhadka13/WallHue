import 'dart:convert';

import 'package:ai_home_decor/bloc/studio/studio_bloc.dart';
import 'package:ai_home_decor/core/image_utils.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _imagePng = base64Decode(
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

  String? renderedColor;
  double? renderedStrength;

  @override
  Future<RenderJob> createRender(
    String projectId, {
    required String color,
    required double strength,
  }) async {
    renderedColor = color;
    renderedStrength = strength;
    return RenderJob(
      id: 'render-1',
      projectId: projectId,
      kind: 'color',
      status: 'done',
      params: {'color': color, 'strength': strength},
      resultUrl: '/api/media/projects/$projectId/renders/render-1.jpg',
    );
  }
}

final _project = Project(
  id: 'project-1',
  width: 2,
  height: 2,
  photoUrl: '/api/media/projects/project-1/photo.jpg',
  thumbUrl: '/api/media/projects/project-1/thumb.jpg',
  maskUrl: '/api/media/projects/project-1/mask.png',
  createdAt: DateTime(2026, 11, 28),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads supplied images, tracks color/strength, then renders', () async {
    final repository = _FakeProjectRepository();
    final photo = await decodeUiImage(_imagePng);
    final mask = await decodeUiImage(_imagePng);
    final bloc = StudioBloc(repository: repository);
    addTearDown(bloc.close);

    final ready = bloc.stream.firstWhere((state) => state.isReady);
    bloc.add(
      StudioStarted(
        project: _project,
        photo: photo,
        mask: mask,
        color: const Color(0xFFC96F4A),
      ),
    );
    final loaded = await ready;
    expect(loaded.project!.id, 'project-1');
    expect(loaded.photo, photo);
    expect(loaded.mask, mask);

    const teal = Color(0xFF3E6F6B);
    final colored = bloc.stream.firstWhere((state) => state.color == teal);
    bloc.add(const StudioColorSelected(teal));
    await colored;

    final resized = bloc.stream.firstWhere((state) => state.strength == 0.5);
    bloc.add(const StudioStrengthChanged(0.5));
    await resized;

    final rendered = bloc.stream.firstWhere((state) => state.rendered != null);
    bloc.add(const StudioRenderRequested());
    final result = await rendered;

    expect(repository.renderedColor, '#3E6F6B');
    expect(repository.renderedStrength, 0.5);
    expect(result.rendered!.projectId, 'project-1');

    final cleared = bloc.stream.firstWhere((state) => state.rendered == null);
    bloc.add(const StudioRenderedHandled());
    expect((await cleared).rendered, isNull);
  });
}
