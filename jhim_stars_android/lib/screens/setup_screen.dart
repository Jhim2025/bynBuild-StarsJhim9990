import 'package:flutter/material.dart';
import '../services/server_config.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.onSaved});

  final ValueChanged<String> onSaved;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final uri = ServerConfig.parse(_controller.text);
    if (uri == null) {
      setState(() => _error = 'أدخل رابطًا صحيحًا يبدأ بـ https://');
      return;
    }
    final saved = uri.toString();
    await ServerConfig.save(saved);
    widget.onSaved(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('إعداد خادم jhim-stars-image')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'أدخل رابط خادم jhim-stars-image المنشور على الإنترنت، مثل: https://example.com',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رابط الخادم',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('حفظ والمتابعة'),
          ),
          const SizedBox(height: 24),
          Text(
            'يُحفظ الرابط على هذا الهاتف فقط. التطبيق لا يطلب تسجيل دخول.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
