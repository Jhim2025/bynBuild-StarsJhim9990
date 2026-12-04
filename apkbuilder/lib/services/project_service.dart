import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../models.dart';

const int maxZipBytes = 50 * 1024 * 1024;
const int maxFileBytes = 25 * 1024 * 1024;
const int maxFiles = 3000;
const Set<String> _ignoredDirs = {'build', '.dart_tool', '.gradle', '.idea', '.git', '.kotlin', 'node_modules'};
const Set<String> _gradleMarkers = {'settings.gradle', 'settings.gradle.kts', 'build.gradle', 'build.gradle.kts'};

class ProjectFile {
  const ProjectFile(this.path, this.bytes);
  final String path;
  final Uint8List bytes;
}

class PreparedProject {
  const PreparedProject({required this.name, required this.type, required this.files});
  final String name;
  final String type; // flutter أو gradle
  final List<ProjectFile> files;

  int get totalBytes => files.fold(0, (sum, f) => sum + f.bytes.length);
  String get typeLabel => type == 'flutter' ? 'Flutter' : 'Android (Gradle)';
}

// يُستدعى داخل isolate عبر compute حتى لا يتجمّد الواجهة مع الملفات الكبيرة
PreparedProject prepareProjectInIsolate((Uint8List, String) args) => prepareProject(args.$1, args.$2);

bool _isIgnored(String path) =>
    path.split('/').any(_ignoredDirs.contains) || path.endsWith('local.properties');

int _depth(String path) => path.split('/').length;

String? _shallower(String? current, String candidate) =>
    current == null || _depth(candidate) < _depth(current) ? candidate : current;

Archive _decode(Uint8List bytes) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw AppException('الملف ليس ZIP صالحًا أو أنه تالف.');
  }
}

PreparedProject prepareProject(Uint8List zipBytes, String fileName) {
  if (zipBytes.length > maxZipBytes) {
    throw AppException('حجم ملف ZIP يتجاوز 50 ميغابايت.');
  }
  final archive = _decode(zipBytes);

  final entries = <String, Uint8List>{};
  for (final f in archive.files) {
    if (!f.isFile) continue;
    final path = f.name.replaceAll('\\', '/');
    if (path.startsWith('/') || path.split('/').contains('..')) continue;
    entries[path] = Uint8List.fromList(f.content as List<int>);
  }

  String? flutterMarker;
  String? gradleMarker;
  for (final path in entries.keys) {
    if (_isIgnored(path)) continue;
    final name = path.split('/').last;
    if (name == 'pubspec.yaml') flutterMarker = _shallower(flutterMarker, path);
    if (_gradleMarkers.contains(name)) gradleMarker = _shallower(gradleMarker, path);
  }

  final marker = flutterMarker ?? gradleMarker;
  if (marker == null) {
    throw AppException('لم أجد pubspec.yaml أو ملفات Gradle داخل ملف ZIP.');
  }
  final type = flutterMarker != null ? 'flutter' : 'gradle';
  final prefix = marker.contains('/') ? marker.substring(0, marker.lastIndexOf('/') + 1) : '';

  final files = <ProjectFile>[];
  for (final entry in entries.entries) {
    if (!entry.key.startsWith(prefix)) continue;
    final rel = entry.key.substring(prefix.length);
    if (rel.isEmpty || _isIgnored(rel)) continue;
    if (entry.value.length > maxFileBytes) {
      throw AppException('الملف $rel يتجاوز 25 ميغابايت.');
    }
    files.add(ProjectFile(rel, entry.value));
    if (files.length > maxFiles) {
      throw AppException('عدد الملفات يتجاوز الحد المسموح (3000 ملف).');
    }
  }
  if (files.isEmpty) {
    throw AppException('المشروع فارغ بعد استبعاد الملفات المؤقتة.');
  }

  final name = fileName.replaceAll(RegExp(r'\.zip$', caseSensitive: false), '').trim();
  return PreparedProject(
    name: name.isEmpty ? 'project' : name,
    type: type,
    files: files,
  );
}
