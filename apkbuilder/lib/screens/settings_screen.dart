import 'package:flutter/material.dart';
import '../models.dart';
import '../services/github_service.dart';
import '../services/store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _tokenCtrl = TextEditingController();
  final TextEditingController _repoCtrl = TextEditingController();
  String? _login;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final repo = await AppStore.readRepoName();
    final login = await AppStore.readLogin();
    if (!mounted) return;
    setState(() {
      _repoCtrl.text = repo;
      _login = login;
    });
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _repoCtrl.dispose();
    super.dispose();
  }

  void _show(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final token = _tokenCtrl.text.trim();
    final repo = _repoCtrl.text.trim();
    if (!RegExp(r'^[A-Za-z0-9._-]{1,100}$').hasMatch(repo)) {
      _show('اسم المستودع يجب أن يكون بأحرف لاتينية وأرقام و - _ . فقط.');
      return;
    }

    setState(() => _saving = true);
    try {
      if (token.isNotEmpty) {
        final gh = GithubService(token);
        final login = await gh.login();
        final problem = GithubService.missingScopesMessage(await gh.tokenScopes());
        if (problem != null) {
          _show(problem);
          return;
        }
        await AppStore.saveToken(token, login);
        _login = login;
      }
      await AppStore.saveRepoName(repo);
      _tokenCtrl.clear();
      _show('تم حفظ الإعدادات.');
    } catch (e) {
      _show(friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearToken() async {
    await AppStore.clearToken();
    if (!mounted) return;
    setState(() => _login = null);
    _show('تم حذف رمز GitHub من هذا الهاتف.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('حساب GitHub'),
              subtitle: Text(_login == null ? 'غير مرتبط' : 'مرتبط: $_login'),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _tokenCtrl,
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رمز GitHub الشخصي (Classic Token)',
              helperText: 'يحتاج صلاحيتي repo و workflow. يُحفظ مشفرًا على هذا الهاتف فقط.',
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _repoCtrl,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'اسم المستودع الخاص',
              helperText: 'يُنشأ تلقائيًا إن لم يكن موجودًا.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(_saving ? 'جارٍ التحقق…' : 'حفظ الإعدادات'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _clearToken,
            icon: const Icon(Icons.delete_outline),
            label: const Text('حذف الرمز من الهاتف'),
          ),
          const SizedBox(height: 24),
          Text(
            'لا يُرسَل رمزك إلى أي خادم غير GitHub. ينشئ التطبيق مستودعًا خاصًا في حسابك ويرفع إليه المشروع.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
