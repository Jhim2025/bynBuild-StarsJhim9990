import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models.dart';
import 'github_service.dart';
import 'project_service.dart';
import 'store.dart';
import 'workflow_templates.dart';

const Duration _pollInterval = Duration(seconds: 8);

class BuildRunner extends ChangeNotifier {
  BuildRunner({required this.gh, required this.owner, required this.repo, required this.record});

  final GithubService gh;
  final String owner;
  final String repo;
  final BuildRecord record;

  List<StepInfo> steps = const [];
  String logs = '';
  String message = '';
  bool _disposed = false;
  bool _tracking = false;

  double? get progress {
    if (steps.isEmpty) return null;
    final done = steps.where((s) => s.status == 'completed').length;
    return done / steps.length;
  }

  void _set(String status, String text) {
    record.status = status;
    message = text;
    AppStore.saveBuild(record);
    if (!_disposed) notifyListeners();
  }

  void _fail(Object e) {
    final text = e is AppException ? e.message : 'حدث خطأ غير متوقع أثناء البناء.';
    record.error = text;
    _set('error', text);
  }

  Future<void> start(PreparedProject project) async {
    if (_tracking) return;
    _tracking = true;
    try {
      _set('uploading', 'جارٍ رفع المشروع إلى مستودعك الخاص…');
      await _upload(project);
      _set('waiting', 'تم الرفع. بانتظار بدء GitHub Actions…');
    } catch (e) {
      _fail(e);
      _tracking = false;
      return;
    }
    await _track();
    _tracking = false;
  }

  Future<void> resume() async {
    if (_tracking) return;
    if (record.runId == null && record.isFinished) return;
    if (record.runId == null && record.status == 'uploading') {
      _fail(AppException('انقطع رفع المشروع قبل اكتماله. أعد البناء من جديد.'));
      return;
    }
    _tracking = true;
    await _track();
    _tracking = false;
  }

  Future<void> _upload(PreparedProject project) async {
    try {
      await _uploadInner(project);
    } on AppException catch (e) {
      throw AppException('فشل رفع المشروع إلى GitHub. ${e.message}');
    }
  }

  Future<void> _uploadInner(PreparedProject project) async {
    Map<String, dynamic>? info = await gh.getRepo(owner, repo);
    if (info == null) {
      info = await gh.createPrivateRepo(repo);
      await Future.delayed(const Duration(seconds: 3));
    }
    final base = info['default_branch'] as String;
    final parent = await gh.headSha(owner, repo, base);

    final all = [
      ...project.files,
      ProjectFile(
        '.github/workflows/apkbuilder.yml',
        Uint8List.fromList(utf8.encode(workflowFor(project.type))),
      ),
    ];

    final entries = <Map<String, dynamic>>[];
    for (var i = 0; i < all.length; i += 6) {
      final batch = all.skip(i).take(6).toList();
      final shas = await Future.wait(batch.map((f) => gh.createBlob(owner, repo, f.bytes)));
      for (var j = 0; j < batch.length; j++) {
        entries.add({'path': batch[j].path, 'mode': '100644', 'type': 'blob', 'sha': shas[j]});
      }
    }

    final tree = await gh.createTree(owner, repo, entries);
    final commit = await gh.createCommit(
      owner,
      repo,
      message: 'ApkBuilder: ${project.name}',
      tree: tree,
      parent: parent,
    );
    await gh.createBranch(owner, repo, record.branch, commit);
  }

  Future<void> _track() async {
    final deadline = DateTime.now().add(const Duration(minutes: 90));
    final startedAt = DateTime.now();
    var failures = 0;

    while (!_disposed && DateTime.now().isBefore(deadline)) {
      try {
        if (record.runId == null) {
          final runs = await gh.workflowRuns(owner, repo, record.branch);
          if (runs.isEmpty) {
            if (DateTime.now().difference(startedAt) > const Duration(minutes: 3)) {
              throw AppException('لم يبدأ GitHub Actions البناء. تأكد أن Actions مفعّل للمستودع.');
            }
            await Future.delayed(_pollInterval);
            continue;
          }
          record.runId = (runs.first as Map<String, dynamic>)['id'] as int;
        }

        final runId = record.runId!;
        final run = await gh.getRun(owner, repo, runId);
        final jobs = await gh.runJobs(owner, repo, runId);
        steps = _stepsOf(jobs);
        failures = 0;

        if (run['status'] != 'completed') {
          _set('running', 'جارٍ البناء على GitHub Actions…');
          await Future.delayed(_pollInterval);
          continue;
        }

        if (jobs.isNotEmpty) {
          final jobId = (jobs.first as Map<String, dynamic>)['id'] as int;
          try {
            logs = await gh.jobLog(owner, repo, jobId);
          } catch (_) {
            logs = 'تعذّر تحميل سجل البناء.';
          }
        }

        if (run['conclusion'] == 'success') {
          _set('downloading', 'اكتمل البناء. جارٍ تنزيل ملف APK…');
          record.apkPath = await _ensureApk();
          _set('success', 'تم بناء ملف APK بنجاح.');
        } else {
          record.error = 'فشل البناء (${run['conclusion'] ?? 'غير معروف'}). راجع السجل لمعرفة السبب.';
          _set('failure', record.error!);
        }
        return;
      } catch (e) {
        failures++;
        final stop = failures >= 4 || (e is AppException && e.message.contains('لم يبدأ'));
        if (stop) {
          _fail(e);
          return;
        }
        await Future.delayed(_pollInterval);
      }
    }

    if (!record.isFinished && !_disposed) {
      _fail(AppException('انتهت مهلة متابعة البناء (90 دقيقة). راجع GitHub مباشرة.'));
    }
  }

  List<StepInfo> _stepsOf(List<dynamic> jobs) {
    if (jobs.isEmpty) return const [];
    final raw = ((jobs.first as Map<String, dynamic>)['steps'] as List<dynamic>?) ?? <dynamic>[];
    return raw.map((s) {
      final m = s as Map<String, dynamic>;
      return StepInfo(m['name'] as String, m['status'] as String, m['conclusion'] as String?);
    }).toList();
  }

  Future<String> _ensureApk() async {
    final existing = record.apkPath;
    if (existing != null && await File(existing).exists()) return existing;

    final zipBytes = await gh.artifactZip(owner, repo, record.runId!, 'apk');
    final archive = ZipDecoder().decodeBytes(zipBytes);
    ArchiveFile? apk;
    for (final f in archive.files) {
      if (f.isFile && f.name.toLowerCase().endsWith('.apk')) {
        apk = f;
        break;
      }
    }
    if (apk == null) throw AppException('لم أجد ملف APK داخل نتيجة البناء.');

    final dir = Directory('${(await getApplicationSupportDirectory()).path}/apks');
    await dir.create(recursive: true);
    final safeName = record.projectName.replaceAll(RegExp(r'[^\w\-]+'), '_');
    final file = File('${dir.path}/${safeName}_${record.id}.apk');
    await file.writeAsBytes(apk.content as List<int>, flush: true);
    return file.path;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
