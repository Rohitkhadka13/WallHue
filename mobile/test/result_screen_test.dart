import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ai_home_decor/core/theme.dart';
import 'package:ai_home_decor/features/result/result_screen.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/services/result_export_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2x2 clay-colored PNG, enough for Image.memory to decode.
final _resultPng = base64Decode(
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
  _FakeProjectRepository({this.bytes, this.error})
    : super(ApiClient(tokenStore: _MemoryTokenStore()));

  final Uint8List? bytes;
  final Object? error;
  int downloads = 0;

  @override
  Future<Uint8List> downloadImage(String path) async {
    downloads++;
    if (error != null) throw error!;
    return bytes!;
  }
}

class _FakeExportService implements ResultExportService {
  @override
  Future<void> saveToGallery(Uint8List bytes) async {}

  @override
  Future<void> share(Uint8List bytes) async {}
}

Future<ui.Image> _onePixelImage() {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    Uint8List.fromList(const [201, 111, 74, 255]),
    1,
    1,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

const _render = RenderJob(
  id: 'render-1',
  projectId: 'project-1',
  kind: 'color',
  status: 'done',
  params: {'color': '#C96F4A'},
  resultUrl: '/api/media/projects/project-1/renders/render-1.jpg',
);

void main() {
  testWidgets('result loads the protected image through the repository', (
    tester,
  ) async {
    final repository = _FakeProjectRepository(bytes: _resultPng);
    final original = (await tester.runAsync(_onePixelImage))!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ProjectRepository>.value(value: repository),
            RepositoryProvider<ResultExportService>.value(
              value: _FakeExportService(),
            ),
          ],
          child: ResultScreen(render: _render, original: original),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(repository.downloads, 1);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<MemoryImage>());
    expect((image.image as MemoryImage).bytes, _resultPng);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
  });

  testWidgets('result offers a retry when the protected image fails', (
    tester,
  ) async {
    final repository = _FakeProjectRepository(
      error: ClientException('Could not load the render.'),
    );
    final original = (await tester.runAsync(_onePixelImage))!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ProjectRepository>.value(value: repository),
            RepositoryProvider<ResultExportService>.value(
              value: _FakeExportService(),
            ),
          ],
          child: ResultScreen(render: _render, original: original),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
