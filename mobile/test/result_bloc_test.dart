import 'dart:typed_data';

import 'package:ai_home_decor/bloc/result/result_bloc.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/services/result_export_service.dart';
import 'package:flutter_test/flutter_test.dart';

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

  Object? error;
  int downloads = 0;
  final Uint8List bytes = Uint8List.fromList(const [1, 2, 3, 4]);

  @override
  Future<Uint8List> downloadImage(String path) async {
    downloads++;
    if (error != null) throw error!;
    return bytes;
  }
}

class _FakeExportService implements ResultExportService {
  int saves = 0;
  int shares = 0;
  Uint8List? savedBytes;
  Uint8List? sharedBytes;

  @override
  Future<void> saveToGallery(Uint8List bytes) async {
    saves++;
    savedBytes = bytes;
  }

  @override
  Future<void> share(Uint8List bytes) async {
    shares++;
    sharedBytes = bytes;
  }
}

const _render = RenderJob(
  id: 'render-1',
  projectId: 'project-1',
  kind: 'color',
  status: 'done',
  params: {'color': '#C96F4A'},
  resultUrl: '/api/media/projects/project-1/renders/render-1.jpg',
);

ResultBloc _bloc(
  _FakeProjectRepository repository,
  _FakeExportService service,
) {
  return ResultBloc(
    repository: repository,
    exportService: service,
    render: _render,
  );
}

void main() {
  test(
    'loads the render once, then saves and shares through the service',
    () async {
      final repository = _FakeProjectRepository();
      final service = _FakeExportService();
      final bloc = _bloc(repository, service);
      addTearDown(bloc.close);

      final ready = bloc.stream.firstWhere(
        (state) => state.status == ResultStatus.ready,
      );
      bloc.add(const ResultStarted());
      final loaded = await ready;
      expect(loaded.bytes, repository.bytes);
      expect(repository.downloads, 1);

      final saved = bloc.stream.firstWhere((state) => state.notice != null);
      bloc.add(const ResultSaveRequested());
      final afterSave = await saved;
      expect(afterSave.notice, 'Saved to your gallery.');
      expect(afterSave.operation, isNull);
      expect(service.savedBytes, repository.bytes);

      final cleared = bloc.stream.firstWhere((state) => state.notice == null);
      bloc.add(const ResultNoticeShown());
      await cleared;

      final shared = bloc.stream.firstWhere((state) => state.operation == null);
      bloc.add(const ResultShareRequested());
      await shared;
      expect(service.shares, 1);
      expect(service.sharedBytes, repository.bytes);
      expect(repository.downloads, 1, reason: 'bytes are cached after loading');
    },
  );

  test(
    'failure is recoverable through retry without re-downloading twice',
    () async {
      final repository = _FakeProjectRepository()
        ..error = NoInternetException('Could not load the render.');
      final service = _FakeExportService();
      final bloc = _bloc(repository, service);
      addTearDown(bloc.close);

      final failed = bloc.stream.firstWhere(
        (state) => state.status == ResultStatus.failure,
      );
      bloc.add(const ResultStarted());
      expect((await failed).error, 'Could not load the render.');

      repository.error = null;
      final ready = bloc.stream.firstWhere(
        (state) => state.status == ResultStatus.ready,
      );
      bloc.add(const ResultRetryRequested());
      expect((await ready).bytes, repository.bytes);
      expect(repository.downloads, 2);
    },
  );
}
