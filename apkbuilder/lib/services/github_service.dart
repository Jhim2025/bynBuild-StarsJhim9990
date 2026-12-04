import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models.dart';

class GithubService {
  GithubService(this.token);

  final String token;
  final http.Client _client = http.Client();
  static const String _api = 'https://api.github.com';
  static const Set<int> _redirectCodes = {301, 302, 303, 307, 308};

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'ApkBuilder',
      };

  Future<http.Response> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final req = http.Request(method, Uri.parse('$_api$path'))..headers.addAll(_headers);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 60));
      return await http.Response.fromStream(streamed);
    } catch (_) {
      throw AppException('تعذّر الاتصال بـ GitHub. تحقق من الإنترنت وحاول مجددًا.');
    }
  }

  Future<dynamic> _json(String method, String path, {Map<String, dynamic>? body}) async {
    final res = await _request(method, path, body: body);
    if (res.statusCode < 200 || res.statusCode >= 300) throw _error(res);
    return res.body.isEmpty ? null : jsonDecode(res.body);
  }

  AppException _error(http.Response res) {
    var detail = '';
    try {
      detail = (jsonDecode(res.body) as Map)['message']?.toString() ?? '';
    } catch (_) {}
    switch (res.statusCode) {
      case 401:
        return AppException('رمز GitHub غير صالح أو منتهٍ. حدّثه من الإعدادات.');
      case 403:
        return AppException('رمز GitHub لا يملك الصلاحيات الكافية أو تجاوزت حد الاستخدام. $detail');
      case 404:
        return AppException('لم يجد GitHub المورد المطلوب (404). غالبًا الرمز لا يملك صلاحيتي repo وworkflow، أو اسم المستودع غير صحيح.');
      case 422:
        return AppException('رفض GitHub الطلب: $detail');
      default:
        return AppException('خطأ من GitHub (${res.statusCode}). $detail');
    }
  }

  // يقرأ صلاحيات الرمز من ترويسة GitHub. الرموز الدقيقة (fine-grained) لا ترسلها فيُرجع null
  Future<Set<String>?> tokenScopes() async {
    final res = await _request('GET', '/user');
    if (res.statusCode < 200 || res.statusCode >= 300) throw _error(res);
    final raw = res.headers['x-oauth-scopes'];
    if (raw == null) return null;
    return raw.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
  }

  static String? missingScopesMessage(Set<String>? scopes) {
    if (scopes == null) return null;
    final missing = {'repo', 'workflow'}.difference(scopes);
    if (missing.isEmpty) return null;
    return 'الرمز لا يملك الصلاحية: ${missing.join(' و ')}. أنشئ رمزًا من نوع Classic وفعّل repo وworkflow.';
  }

  Future<String> login() async {
    final data = await _json('GET', '/user') as Map<String, dynamic>;
    return data['login'] as String;
  }

  Future<Map<String, dynamic>?> getRepo(String owner, String repo) async {
    final res = await _request('GET', '/repos/$owner/$repo');
    if (res.statusCode == 404) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) throw _error(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createPrivateRepo(String name) async {
    final data = await _json('POST', '/user/repos', body: {
      'name': name,
      'private': true,
      'auto_init': true,
      'description': 'مشاريع ApkBuilder الخاصة',
    });
    return data as Map<String, dynamic>;
  }

  Future<String> headSha(String owner, String repo, String branch) async {
    final data = await _json('GET', '/repos/$owner/$repo/git/ref/heads/$branch') as Map<String, dynamic>;
    return (data['object'] as Map<String, dynamic>)['sha'] as String;
  }

  Future<String> createBlob(String owner, String repo, Uint8List bytes) async {
    final data = await _json('POST', '/repos/$owner/$repo/git/blobs', body: {
      'content': base64Encode(bytes),
      'encoding': 'base64',
    }) as Map<String, dynamic>;
    return data['sha'] as String;
  }

  Future<String> createTree(String owner, String repo, List<Map<String, dynamic>> entries) async {
    final data = await _json('POST', '/repos/$owner/$repo/git/trees', body: {'tree': entries})
        as Map<String, dynamic>;
    return data['sha'] as String;
  }

  Future<String> createCommit(
    String owner,
    String repo, {
    required String message,
    required String tree,
    required String parent,
  }) async {
    final data = await _json('POST', '/repos/$owner/$repo/git/commits', body: {
      'message': message,
      'tree': tree,
      'parents': [parent],
    }) as Map<String, dynamic>;
    return data['sha'] as String;
  }

  Future<void> createBranch(String owner, String repo, String branch, String sha) async {
    await _json('POST', '/repos/$owner/$repo/git/refs', body: {
      'ref': 'refs/heads/$branch',
      'sha': sha,
    });
  }

  Future<List<dynamic>> workflowRuns(String owner, String repo, String branch) async {
    final res = await _request(
      'GET',
      '/repos/$owner/$repo/actions/workflows/apkbuilder.yml/runs?branch=$branch&per_page=5',
    );
    // قبل أن يسجّل GitHub ملف سير العمل يعيد 404، ونعامله كأنه لا توجد تشغيلات بعد
    if (res.statusCode == 404) return <dynamic>[];
    if (res.statusCode < 200 || res.statusCode >= 300) throw _error(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['workflow_runs'] as List<dynamic>?) ?? <dynamic>[];
  }

  Future<Map<String, dynamic>> getRun(String owner, String repo, int runId) async {
    final data = await _json('GET', '/repos/$owner/$repo/actions/runs/$runId');
    return data as Map<String, dynamic>;
  }

  Future<List<dynamic>> runJobs(String owner, String repo, int runId) async {
    final data = await _json('GET', '/repos/$owner/$repo/actions/runs/$runId/jobs') as Map<String, dynamic>;
    return (data['jobs'] as List<dynamic>?) ?? <dynamic>[];
  }

  Future<String> jobLog(String owner, String repo, int jobId) async {
    final res = await _download('/repos/$owner/$repo/actions/jobs/$jobId/logs');
    return utf8.decode(res.bodyBytes, allowMalformed: true);
  }

  Future<Uint8List> artifactZip(String owner, String repo, int runId, String name) async {
    final data = await _json('GET', '/repos/$owner/$repo/actions/runs/$runId/artifacts') as Map<String, dynamic>;
    final list = (data['artifacts'] as List<dynamic>?) ?? <dynamic>[];
    Map<String, dynamic>? artifact;
    for (final item in list) {
      final map = item as Map<String, dynamic>;
      if (map['name'] == name) {
        artifact = map;
        break;
      }
    }
    if (artifact == null) throw AppException('لم يُنتج البناء ملف APK. راجع سجل البناء.');
    final res = await _download(artifact['archive_download_url'] as String);
    return res.bodyBytes;
  }

  // يتبع إعادة التوجيه يدويًا، فلا يُرسل رمز GitHub إلى خادم التخزين
  Future<http.Response> _download(String pathOrUrl) async {
    var uri = pathOrUrl.startsWith('http') ? Uri.parse(pathOrUrl) : Uri.parse('$_api$pathOrUrl');
    for (var hop = 0; hop < 5; hop++) {
      final req = http.Request('GET', uri)..followRedirects = false;
      if (uri.host == 'api.github.com') req.headers.addAll(_headers);
      final streamed = await _client.send(req).timeout(const Duration(minutes: 3));
      final location = streamed.headers['location'];
      if (_redirectCodes.contains(streamed.statusCode) && location != null) {
        await streamed.stream.drain<void>();
        uri = uri.resolve(location);
        continue;
      }
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode < 200 || res.statusCode >= 300) throw _error(res);
      return res;
    }
    throw AppException('تعذّر تنزيل الملف من GitHub.');
  }
}
