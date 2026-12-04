class AppException implements Exception {
  AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

String friendlyError(Object e) =>
    e is AppException ? e.message : 'حدث خطأ غير متوقع. حاول مرة أخرى.';

class BuildRecord {
  BuildRecord({
    required this.id,
    required this.projectName,
    required this.branch,
    required this.repo,
    required this.createdAt,
    this.status = 'uploading',
    this.runId,
    this.apkPath,
    this.error,
  });

  final String id;
  final String projectName;
  final String branch;
  final String repo;
  final DateTime createdAt;
  String status;
  int? runId;
  String? apkPath;
  String? error;

  bool get isFinished => status == 'success' || status == 'failure' || status == 'error';

  Map<String, dynamic> toJson() => {
        'id': id,
        'projectName': projectName,
        'branch': branch,
        'repo': repo,
        'createdAt': createdAt.toIso8601String(),
        'status': status,
        'runId': runId,
        'apkPath': apkPath,
        'error': error,
      };

  factory BuildRecord.fromJson(Map<String, dynamic> j) => BuildRecord(
        id: j['id'] as String,
        projectName: j['projectName'] as String,
        branch: j['branch'] as String,
        repo: j['repo'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        status: j['status'] as String? ?? 'error',
        runId: j['runId'] as int?,
        apkPath: j['apkPath'] as String?,
        error: j['error'] as String?,
      );
}

class StepInfo {
  const StepInfo(this.name, this.status, this.conclusion);
  final String name;
  final String status;
  final String? conclusion;
}

String statusLabel(String status) {
  switch (status) {
    case 'uploading':
      return 'جارٍ رفع المشروع';
    case 'waiting':
      return 'بانتظار GitHub Actions';
    case 'running':
      return 'جارٍ البناء';
    case 'downloading':
      return 'جارٍ تنزيل APK';
    case 'success':
      return 'مكتمل';
    case 'failure':
      return 'فشل البناء';
    default:
      return 'خطأ';
  }
}
