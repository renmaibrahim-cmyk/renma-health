// RENMA HEALTH — Standalone owner dashboard entry point.
// This is a NEW file. It does not modify main.dart, login_screen.dart,
// doctor/patient portals, or any original project file.
//
// Run separately (not as the normal patient/doctor app):
//   flutter run -d chrome -t lib/renma_owner_standalone.dart
//
// Server-side owner authorization is enforced by the existing
// public.renma_owner_is_authorized_v1 and renma_owner_dashboard_v1 RPCs.
// NEVER use a Supabase service_role/secret key in this Flutter file.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_owner_dashboard.dart';

final RenmaLanguageController _ownerLanguageController =
    RenmaLanguageController();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _ownerLanguageController.load();
  await Supabase.initialize(
    // Identical PUBLIC project configuration to the existing main.dart.
    url: 'https://kbgkqhwfzjdxpcnjuigi.supabase.co',
    anonKey: 'sb_publishable_kX7esZ-t3gjTearSljkATw_1uIjSGT0',
  );

  runApp(RenmaLanguageScope(
    controller: _ownerLanguageController,
    child: const _RenmaOwnerStandaloneApp(),
  ));
}

class _RenmaOwnerStandaloneApp extends StatelessWidget {
  const _RenmaOwnerStandaloneApp();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ownerLanguageController,
      builder: (context, _) => MaterialApp(
        title: 'RENMA HEALTH | Owner',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF034167),
          ),
        ),
        builder: (context, child) => Directionality(
          textDirection: _ownerLanguageController.textDirection,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const _RenmaOwnerAccessGate(),
      ),
    );
  }
}

class _RenmaOwnerAccessGate extends StatefulWidget {
  const _RenmaOwnerAccessGate();

  @override
  State<_RenmaOwnerAccessGate> createState() => _RenmaOwnerAccessGateState();
}

class _RenmaOwnerAccessGateState extends State<_RenmaOwnerAccessGate> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  StreamSubscription<AuthState>? _authListener;
  bool _checking = true;
  bool _busy = false;
  bool _signedIn = false;
  bool _allowed = false;
  String? _error;
  int _checkGeneration = 0;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _authListener = _client.auth.onAuthStateChange.listen((_) => _checkAccess());
    _checkAccess();
  }

  @override
  void dispose() {
    _checkGeneration++;
    _authListener?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _checkAccess() async {
    final generation = ++_checkGeneration;
    final session = _client.auth.currentSession;
    if (!mounted) return;
    setState(() {
      _checking = session != null;
      _signedIn = session != null;
      _allowed = false;
      _error = null;
    });
    if (session == null) return;

    try {
      final response = await _client.rpc('renma_owner_is_authorized_v1');
      if (!mounted || generation != _checkGeneration) return;
      setState(() {
        _checking = false;
        _allowed = response == true;
      });
    } catch (error) {
      if (!mounted || generation != _checkGeneration) return;
      setState(() {
        _checking = false;
        _allowed = false;
        _error = 'نەتوانرا مۆڵەتی بەڕێوەبەر پشتڕاست بکرێتەوە: $error';
      });
    }
  }

  Future<void> _signIn() async {
    if (_busy || _email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      _password.clear();
      await _checkAccess();
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'چوونەژوورەوە سەرکەوتوو نەبوو: $error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.auth.signOut();
      await _checkAccess();
    } catch (error) {
      if (mounted) setState(() => _error = 'دەرچوون سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_allowed) {
      return Scaffold(
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                color: const Color(0xFFEAF1F6),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('بەشی تایبەتی بەڕێوەبەر')),
                    TextButton.icon(
                      onPressed: _busy ? null : _signOut,
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('دەرچوون'),
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(child: RenmaOwnerDashboard()),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FB),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined,
                        size: 52, color: Color(0xFF034167)),
                    const SizedBox(height: 12),
                    const Text('RENMA HEALTH',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    const Text('داشبۆردی تایبەتی خاوەنی سیستەم',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    if (_signedIn) ...[
                      const Text('ئەم هەژمارە مۆڵەتی بینینی داشبۆردی نییە.',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _busy ? null : _signOut,
                        child: const Text('دەرچوون و هەژماری تر'),
                      ),
                    ] else ...[
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          labelText: 'ئیمەیڵ',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _signIn(),
                        decoration: const InputDecoration(
                          labelText: 'وشەی نهێنی',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _busy ? null : _signIn,
                        icon: const Icon(Icons.login),
                        label: const Text('چوونە ژوورەوە'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 12),
                    const Text('دەستگەیشتن لە لای Supabase پشتڕاست دەکرێتەوە.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
