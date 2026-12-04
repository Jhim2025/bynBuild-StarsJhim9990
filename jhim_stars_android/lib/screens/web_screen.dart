import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class WebScreen extends StatefulWidget {
  const WebScreen({super.key, required this.url, required this.onChangeServer});

  final String url;
  final VoidCallback onChangeServer;

  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            // نعرض الخطأ فقط إذا فشلت الصفحة الرئيسية، لا الصور أو الطلبات الفرعية
            if (!mounted || !(error.isForMainFrame ?? true)) return;
            setState(() {
              _loading = false;
              _error = 'تعذّر تحميل الصفحة. تحقق من اتصال الإنترنت وأن الخادم يعمل.';
            });
          },
        ),
      );

    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      // يربط اختيار الملفات من <input type="file"> بنافذة اختيار أندرويد
      platform.setOnShowFileSelector(_pickFiles);
    }

    _controller.loadRequest(Uri.parse(widget.url));
  }

  Future<List<String>> _pickFiles(FileSelectorParams params) async {
    final multiple = params.mode == FileSelectorMode.openMultiple;
    final wantsImage = params.acceptTypes.any((t) => t.startsWith('image'));
    final result = await FilePicker.platform.pickFiles(
      type: wantsImage ? FileType.image : FileType.any,
      allowMultiple: multiple,
    );
    if (result == null) return <String>[];
    return result.files
        .where((f) => f.path != null)
        .map((f) => Uri.file(f.path!).toString())
        .toList();
  }

  void _retry() {
    setState(() {
      _error = null;
      _loading = true;
    });
    _controller.loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('jhim-stars-image'),
          actions: [
            IconButton(
              tooltip: 'إعادة التحميل',
              icon: const Icon(Icons.refresh),
              onPressed: _retry,
            ),
            IconButton(
              tooltip: 'تغيير الخادم',
              icon: const Icon(Icons.dns_outlined),
              onPressed: widget.onChangeServer,
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            WebViewWidget(controller: _controller),
            if (_loading && _error == null)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Positioned.fill(
                child: ColoredBox(
                  color: theme.colorScheme.surface,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.cloud_off, size: 56, color: theme.colorScheme.error),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _retry,
                            icon: const Icon(Icons.refresh),
                            label: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
