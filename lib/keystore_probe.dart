import 'dart:io';

import 'package:flutter/material.dart';

import 'session/session_cookies.dart';
import 'session/session_store.dart';

/// Standalone diagnostic: exercises a full [SecureSessionStore] round-trip
/// and exits with a verdict.
///
/// Run with:
///   flutter build macos --debug -t lib/keystore_probe.dart
///   ./build/macos/Build/Products/Debug/voortgang.app/Contents/MacOS/voortgang
///
/// Exists because the macOS -34018 errSecMissingEntitlement failure
/// reproduces without any StudyGo credentials — session persistence is
/// independent of what is being persisted. Keep it: it is the only way to
/// verify the keychain path without a manual sign-in.
///
/// It runs against the app's real session entry — that path is the thing
/// under test — so it puts back whatever sign-in was saved when it started.
/// Before it did, running it signed the household out.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: _Probe()));
}

void _say(String s) => stdout.writeln('PROBE| $s');

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  String _status = 'running...';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final store = SecureSessionStore();
    final probe = SessionCookies({'__Host-token-master': 'probe-value-12345'});
    var verdict = 'UNKNOWN';
    SessionCookies? saved;

    try {
      saved = await store.load();
      _say('saved sign-in ${saved == null ? 'absent' : 'present, kept aside'}');

      _say('platform=${Platform.operatingSystemVersion}');

      // Deliberately first: clearing when nothing is stored used to raise
      // -34018 and is the exact case SecureSessionStore.clear() now guards.
      await store.clear();
      _say('clear on empty store OK');

      await store.save(probe);
      _say('save OK');

      final loaded = await store.load();
      if (loaded == null) {
        verdict = 'FAIL: load returned null after a successful save';
      } else if (loaded.toHeaderValue() != probe.toHeaderValue()) {
        verdict = 'FAIL: round-trip mismatch';
      } else {
        _say('load OK, round-trip matches');
        await store.clear();
        final afterClear = await store.load();
        verdict = afterClear == null
            ? 'PASS: save/load/clear all work'
            : 'FAIL: clear did not remove the value';
      }
    } catch (e) {
      verdict = 'FAIL: ${e.runtimeType}: $e';
    } finally {
      if (saved != null) {
        try {
          await store.save(saved);
          _say('saved sign-in put back');
        } catch (e) {
          _say('could not put the saved sign-in back: ${e.runtimeType}');
        }
      }
    }

    _say(verdict);
    _say('PROBE-COMPLETE');
    if (mounted) setState(() => _status = verdict);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    exit(verdict.startsWith('PASS') ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(_status)));
}
