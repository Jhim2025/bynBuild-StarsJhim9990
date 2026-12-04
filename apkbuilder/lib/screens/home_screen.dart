import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/build_runner.dart';
import '../services/github_service.dart';
import '../services/project_service.dart';
import '../services/store.dart';
import 'build_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _token;
  List<BuildRecord> _builds = [];
  PreparedProject? _project;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = await AppStore.readToken();
    final builds = await AppStore.readBuilds();
    if (!mounted) return;
    setState(() {
      _token = token;
      _builds = builds;
    });
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickZip() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      withData: true,
    );
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;

    setState(() => _busy = true);
    try {
      final project = await compute(prepareProjectInIsolate, (file.bytes!, file.name));
      if (!mounted) return;
      setState(() => _project = project);
    } catch (e) {
      _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startBuild() async {
    final project = _project;
    final token = _token;
    if (project == null) return;
    if (token == null) {
      _snack('أضف رمز GitHub من الإعدادات أولًا.');
      return;
    }

    setState(() => _busy = true);
    try {
      final gh = GithubService(token);
      final owner = await gh.login();
      final problem = GithubService.missingScopesMessage(await gh.tokenScopes());
      if (problem != null) {
        _snack(problem);
        return;
      }
      await AppStore.saveToken(token, owner);

      final branch = 'apkb-${DateTime.now().millisecondsSinceEpoch}';
      final repo = await AppStore.readRepoName();
      final record = BuildRecord(
        id: branch,
        projectName: project.name,
        branch: branch,
        repo: repo,
        createdAt: DateTime.now(),
      );
      await AppStore.saveBuild(record);

      final runner = BuildRunner(gh: gh, owner: owner, repo: repo, record: record);
      unawaited(runner.start(project));

      setState(() {
        _project = null;
        _builds.insert(0, record);
      });
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => BuildScreen(runner: runner)),
      );
      await _load();
    } catch (e) {
      _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRecord(BuildRecord record) async {
    final token = _token;
    if (token == null) {
      _snack('أضف رمز GitHub من الإعدادات أولًا.');
      return;
    }
    try {
      final gh = GithubService(token);
      final owner = await AppStore.readLogin() ?? await gh.login();
      final runner = BuildRunner(gh: gh, owner: owner, repo: record.repo, record: record);
      unawaited(runner.resume());
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => BuildScreen(runner: runner)),
      );
      await _load();
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ApkBuilder'),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_token == null) _tokenWarning(),
          _uploadCard(),
          const SizedBox(height: 20),
          Text('سجل البناء', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_builds.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد عمليات بناء بعد.'),
            ),
          for (final b in _builds) _buildTile(b),
        ],
      ),
    );
  }

  Widget _tokenWarning() {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('أضف رمز GitHub الشخصي من الإعدادات لتفعيل البناء.'),
            const SizedBox(height: 8),
            FilledButton(onPressed: _openSettings, child: const Text('فتح الإعدادات')),
          ],
        ),
      ),
    );
  }

  Widget _uploadCard() {
    final p = _project;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('ارفع مشروعك', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text('ملف ZIP يحتوي مشروع Flutter أو Android Gradle، بحد أقصى 50 ميغابايت.'),
            const SizedBox(height: 16),
            if (p != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.folder_zip_outlined),
                title: Text(p.name),
                subtitle: Text('${p.typeLabel} • ${p.files.length} ملف • ${_mb(p.totalBytes)}'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickZip,
              icon: const Icon(Icons.upload_file),
              label: Text(p == null ? 'اختر ملف ZIP' : 'اختر مشروعًا آخر'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: (p == null || _busy || _token == null) ? null : _startBuild,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow),
              label: const Text('ابدأ البناء وحوّله إلى APK'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(BuildRecord b) {
    return Card(
      child: ListTile(
        leading: Icon(_iconFor(b.status)),
        title: Text(b.projectName),
        subtitle: Text('${statusLabel(b.status)} • ${_fmtDate(b.createdAt)}'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => _openRecord(b),
      ),
    );
  }

  IconData _iconFor(String status) {
    if (status == 'success') return Icons.check_circle_outline;
    if (status == 'failure' || status == 'error') return Icons.error_outline;
    return Icons.hourglass_top;
  }

  String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميغابايت';

  String _fmtDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }
}
