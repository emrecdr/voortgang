import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'session/login_page.dart';
import 'session/session_cookies.dart';
import 'session/session_store.dart';

void main() {
  runApp(const SkeletonApp());
}

class SkeletonApp extends StatelessWidget {
  const SkeletonApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'StudyGo Tracker',
        theme: ThemeData(useMaterial3: true),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final SessionStore _store = SecureSessionStore();
  final http.Client _httpClient = http.Client();
  SessionCookies? _session;
  String _dump = 'No session yet.';

  @override
  void initState() {
    super.initState();
    _store.load().then((s) {
      if (s != null && mounted) setState(() => _session = s);
    });
  }

  @override
  void dispose() {
    _httpClient.close();
    super.dispose();
  }

  Future<void> _login() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LoginPage(
        onSessionCaptured: (cookies) async {
          await _store.save(cookies);
          if (!mounted) return;
          setState(() => _session = cookies);
          Navigator.of(context).pop();
        },
      ),
    ));
  }

  Future<void> _probe(String path) async {
    final session = _session;
    if (session == null) {
      setState(() => _dump = 'Sign in first.');
      return;
    }
    final client = StudyGoClient(
      httpClient: _httpClient,
      session: session,
    );
    final result = await client.fetch(path);
    if (!mounted) return;
    setState(() => _dump =
        '$path -> ${result.statusCode}\n\n${result.body}');
  }

  @override
  Widget build(BuildContext context) {
    final names = _session?.names.join(', ') ?? 'none';
    return Scaffold(
      appBar: AppBar(title: const Text('Walking Skeleton')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Session cookies: $names'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ElevatedButton(
                  onPressed: _login, child: const Text('Sign in')),
              ElevatedButton(
                  onPressed: () => _probe('/results'),
                  child: const Text('GET /results')),
              ElevatedButton(
                  onPressed: () => _probe('/lists'),
                  child: const Text('GET /lists')),
              ElevatedButton(
                  onPressed: () async {
                    await _store.clear();
                    if (mounted) setState(() => _session = null);
                  },
                  child: const Text('Clear session')),
            ]),
            const Divider(),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(_dump),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
