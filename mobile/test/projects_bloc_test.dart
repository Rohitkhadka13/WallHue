import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_home_decor/bloc/projects/projects_bloc.dart';
import 'package:ai_home_decor/models/photo_source.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/services/photo_picker_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2x2 PNG so the bloc can decode a project photo without a device.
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
  _FakeProjectRepository(this.projects)
    : super(ApiClient(tokenStore: _MemoryTokenStore()));

  List<Project> projects;
  final List<String> deleted = [];
  String? createdFilename;
  List<int>? createdBytes;

  @override
  String get baseUrl => 'http://test.local';

  @override
  Future<Map<String, String>> imageHeaders() async => const {
    'Authorization': 'Bearer access-token',
  };

  @override
  Future<List<Project>> listProjects() async => projects;

  @override
  Future<Project> createProject({
    required List<int> bytes,
    required String filename,
  }) async {
    createdBytes = bytes;
    createdFilename = filename;
    final project = _project('new');
    projects = [project, ...projects];
    return project;
  }

  @override
  Future<void> deleteProject(String id) async {
    deleted.add(id);
    projects = projects.where((project) => project.id != id).toList();
  }

  @override
  Future<Uint8List> downloadImage(String path) async => _photoPng;
}

class _FakePhotoPickerService implements PhotoPickerService {
  _FakePhotoPickerService({this.picked});

  final PickedPhoto? picked;
  final List<RoomPhotoSource> sources = [];

  @override
  Future<PickedPhoto?> pick(RoomPhotoSource source) async {
    sources.add(source);
    return picked;
  }
}

Project _project(String id) {
  return Project(
    id: id,
    width: 2,
    height: 2,
    photoUrl: '/api/media/projects/$id/photo.jpg',
    thumbUrl: '/api/media/projects/$id/thumb.jpg',
    createdAt: DateTime(2026, 11, 28),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'loads projects, headers, and the base URL from the repository',
    () async {
      final repository = _FakeProjectRepository([
        _project('one'),
        _project('two'),
      ]);
      final bloc = ProjectsBloc(
        repository: repository,
        photoPicker: _FakePhotoPickerService(),
      );
      addTearDown(bloc.close);

      final ready = bloc.stream.firstWhere(
        (state) => state.status == ProjectsStatus.ready,
      );
      bloc.add(const ProjectsStarted());

      final state = await ready;
      expect(state.projects.map((project) => project.id), ['one', 'two']);
      expect(state.imageHeaders, {'Authorization': 'Bearer access-token'});
      expect(state.baseUrl, 'http://test.local');
      expect(state.error, isNull);
    },
  );

  test('reports a repository failure instead of an empty list', () async {
    final bloc = ProjectsBloc(
      repository: _FailingProjectRepository(),
      photoPicker: _FakePhotoPickerService(),
    );
    addTearDown(bloc.close);

    final failure = bloc.stream.firstWhere(
      (state) => state.status == ProjectsStatus.failure,
    );
    bloc.add(const ProjectsStarted());

    final state = await failure;
    expect(state.error, 'Could not reach http://test.local.');
    expect(state.projects, isEmpty);
  });

  test('delete removes the room and exposes a one-shot notice', () async {
    final repository = _FakeProjectRepository([
      _project('one'),
      _project('two'),
    ]);
    final bloc = ProjectsBloc(
      repository: repository,
      photoPicker: _FakePhotoPickerService(),
    );
    addTearDown(bloc.close);

    final ready = bloc.stream.firstWhere(
      (state) => state.status == ProjectsStatus.ready,
    );
    bloc.add(const ProjectsStarted());
    await ready;

    final deleted = bloc.stream.firstWhere((state) => state.notice != null);
    bloc.add(ProjectDeleteRequested(_project('two')));

    final state = await deleted;
    expect(repository.deleted, ['two']);
    expect(state.projects.map((project) => project.id), ['one']);
    expect(state.notice, 'Room deleted.');

    final cleared = bloc.stream.firstWhere((state) => state.notice == null);
    bloc.add(const ProjectsNoticeShown());
    expect((await cleared).notice, isNull);
  });

  test(
    'opens a saved photo through the repository and clears the request',
    () async {
      final repository = _FakeProjectRepository([_project('one')]);
      final bloc = ProjectsBloc(
        repository: repository,
        photoPicker: _FakePhotoPickerService(),
      );
      addTearDown(bloc.close);

      final ready = bloc.stream.firstWhere(
        (state) => state.photoResult != null,
      );
      bloc.add(ProjectPhotoRequested(_project('one')));

      final result = await ready;
      expect(result.photoResult!.project.id, 'one');
      expect(result.photoResult!.photo.width, 2);
      expect(result.photoResult!.photo.height, 2);

      final cleared = bloc.stream.firstWhere(
        (state) => state.photoResult == null,
      );
      bloc.add(const ProjectPhotoHandled());
      expect((await cleared).photoResult, isNull);
    },
  );

  test('picks a photo through the service and uploads it', () async {
    final repository = _FakeProjectRepository([]);
    final picker = _FakePhotoPickerService(
      picked: PickedPhoto(bytes: _photoPng, filename: 'room.jpg'),
    );
    final bloc = ProjectsBloc(repository: repository, photoPicker: picker);
    addTearDown(bloc.close);

    final uploaded = bloc.stream.firstWhere(
      (state) => state.photoResult != null,
    );
    bloc.add(const ProjectUploadRequested(source: RoomPhotoSource.camera));

    final state = await uploaded;
    expect(picker.sources, [RoomPhotoSource.camera]);
    expect(repository.createdFilename, 'room.jpg');
    expect(repository.createdBytes, _photoPng);
    expect(state.photoResult!.photo.width, 2);
    expect(state.photoResult!.project.id, 'new');
    expect(state.projects.first.id, 'new');
    expect(state.operation, isNull);
  });
}

class _FailingProjectRepository extends ProjectRepository {
  _FailingProjectRepository()
    : super(ApiClient(tokenStore: _MemoryTokenStore()));

  @override
  String get baseUrl => 'http://test.local';

  @override
  Future<Map<String, String>> imageHeaders() async => const {};

  @override
  Future<List<Project>> listProjects() async {
    throw NoInternetException('Could not reach http://test.local.');
  }
}
