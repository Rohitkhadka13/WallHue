/// Room project and render models.
class Project {
  const Project({
    required this.id,
    required this.width,
    required this.height,
    required this.photoUrl,
    required this.thumbUrl,
    required this.createdAt,
    this.maskUrl,
    this.renders = const [],
  });

  final String id;
  final int width;
  final int height;
  final String photoUrl;
  final String thumbUrl;
  final String? maskUrl;
  final DateTime createdAt;
  final List<RenderJob> renders;

  bool get hasMask => maskUrl != null && maskUrl!.isNotEmpty;

  factory Project.fromJson(Map<String, dynamic> json) {
    final renders = (json['renders'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RenderJob.fromJson)
        .toList(growable: false);

    return Project(
      id: json['id'] as String,
      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),
      photoUrl: json['photo_url'] as String,
      thumbUrl: json['thumb_url'] as String,
      maskUrl: json['mask_url'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      renders: renders,
    );
  }
}

class RenderJob {
  const RenderJob({
    required this.id,
    required this.projectId,
    required this.kind,
    required this.status,
    required this.params,
    this.resultUrl,
    this.error,
    this.completedAt,
  });

  final String id;
  final String projectId;
  final String kind;
  final String status;
  final Map<String, dynamic> params;
  final String? resultUrl;
  final String? error;
  final DateTime? completedAt;

  bool get isDone => status == 'done' && resultUrl != null;

  factory RenderJob.fromJson(Map<String, dynamic> json) {
    return RenderJob(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      kind: json['kind'] as String? ?? 'color',
      status: json['status'] as String? ?? 'done',
      params: (json['params'] as Map<String, dynamic>?) ?? const {},
      resultUrl: json['result_url'] as String?,
      error: json['error'] as String?,
      completedAt: DateTime.tryParse(
        json['completed_at'] as String? ?? '',
      )?.toLocal(),
    );
  }
}
