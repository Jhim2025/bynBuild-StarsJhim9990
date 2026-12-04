import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/setup_screen.dart';
import 'screens/web_screen.dart';
import 'services/server_config.dart';

void main() {
  runApp(const StarsImageApp());
}

class StarsImageApp extends StatelessWidget {
  const StarsImageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'jhim-stars-image',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C5CFF)),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const _Root(),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _loading = true;
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final url = await ServerConfig.read();
    if (!mounted) return;
    setState(() {
      _url = url;
      _loading = false;
    });
  }

  Future<void> _changeServer() async {
    await ServerConfig.clear();
    if (!mounted) return;
    setState(() => _url = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final url = _url;
    if (url == null) {
      return SetupScreen(onSaved: (saved) => setState(() => _url = saved));
    }
    return WebScreen(url: url, onChangeServer: _changeServer);
  }
}
