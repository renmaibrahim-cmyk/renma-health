// RENMA HEALTH — Professional Chat SECRETARY DIAGNOSTIC TEST ENTRYPOINT (NEW FILE ONLY)
//
// Add this file to lib/ alongside the already-tested:
//   renma_professional_chat.dart
//   renma_chat_camera.dart
//
// Test with: flutter run -d chrome -t lib/renma_chat_test_secretary_preview.dart
//
// This is an independent entry point. It DOES NOT import or change main.dart,
// login_screen.dart, doctor_portal_screen.dart, or pharmacy dashboard files.
//
// IMPORTANT: This is connected to the REAL Supabase project. Messages, saved
// contacts and uploaded media WILL be stored. Test only with authorized test
// doctor/pharmacist/approved secretary accounts and DO NOT share patient data while testing.
//
// Supabase URL and publishable key match the RENMA main.dart previously shared.
// They are client-side/public configuration, NOT the service_role secret.
// If these public values change in the original project, update ONLY this test
// file (or pass --dart-define values when running). Never paste private keys.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_professional_chat.dart';

const _testSupabaseUrl = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_URL',
  defaultValue: 'https://kbgkqhwfzjdxpcnjuigi.supabase.co',
);
const _testSupabasePublishableKey = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_KEY',
  defaultValue: 'sb_publishable_kX7esZ-t3gjTearSljkATw_1uIjSGT0',
);

const _navy = Color(0xFF11192D);
const _emerald = Color(0xFF009D70);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(
      url: _testSupabaseUrl,
      anonKey: _testSupabasePublishableKey,
    );
    runApp(const _RenmaChatTestApp());
  } catch (_) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'پەیوەندی Supabase دەستپێنەکرد. '
              'دڵنیابە کە URL و Publishable Key ـی تاقیکردنەوە '
              'لەگەڵ main.dart ـی ئێستا یەکسانن.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ));
  }
}

class _RenmaChatTestApp extends StatelessWidget {
  const _RenmaChatTestApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RENMA CHAT — تاقیکردنەوەی سکرتێر',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _emerald),
      ),
      home: const _ChatTestHome(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}

class _ChatTestHome extends StatefulWidget {
  const _ChatTestHome();

  @override
  State<_ChatTestHome> createState() => _ChatTestHomeState();
}

class _ChatTestHomeState extends State<_ChatTestHome> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _client = Supabase.instance.client;

  StreamSubscription<AuthState>? _authSubscription;
  User? _signedIn;
  bool _checkingAccount = true;
  bool _professional = false;
  bool _working = false;
  bool _acknowledged = false;
  bool _passwordVisible = false;
  String? _statusError;
  String? _serverPermissionResult;
  String? _accountCheckId;
  String? _rpcErrorDetail;
  int _checkSequence = 0;

  @override
  void initState() {
    super.initState();
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      _verifyCurrentAccount();
    });
    _verifyCurrentAccount();
  }

  @override
  void dispose() {
    _checkSequence++;
    _authSubscription?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _verifyCurrentAccount() async {
    final sequence = ++_checkSequence;
    final user = _client.auth.currentUser;
    if (!mounted) return;
    setState(() {
      _signedIn = user;
      _professional = false;
      _checkingAccount = user != null;
      _statusError = null;
      _serverPermissionResult = null;
      _accountCheckId = user?.id;
      _rpcErrorDetail = null;
      _acknowledged = false;
    });
    if (user == null) return;
    try {
      // Authenticated and server-checked: never accept a client-only role flag.
      final allowed = await _client.rpc(
        'renma_chat_is_pro',
        params: {'p_profile': user.id},
      );
      if (!mounted || sequence != _checkSequence) return;
      setState(() {
        _professional = allowed == true;
        _serverPermissionResult = allowed.toString();
      });
    } catch (error) {
      if (!mounted || sequence != _checkSequence) return;
      setState(() {
        _rpcErrorDetail = error.toString();
        _statusError = 'RPC ـی مۆڵەتی چات هەڵەی دا. هەژماری پیشەیی ناڕەتکەینەوە تا هۆکارەکە دیاری بێت.';
      });
    } finally {
      if (mounted && sequence == _checkSequence) {
        setState(() => _checkingAccount = false);
      }
    }
  }

  Future<void> _signIn() async {
    if (_working) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      _showMessage('ئیمەیڵ و وشەی نهێنی بنووسە.');
      return;
    }
    setState(() {
      _working = true;
      _statusError = null;
    });
    try {
      await _client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      // Do not keep the password on screen after a successful sign-in.
      _password.clear();
      await _verifyCurrentAccount();
    } on AuthException {
      if (mounted) {
        setState(() => _statusError =
            'چوونەژوورەوە سەرکەوتوو نەبوو. ئیمەیڵ و وشەی نهێنی بپشکنە.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _statusError =
            'نەتوانرا پەیوەندی بە هەژمارەکەوە بکرێت. تۆڕ بپشکنە.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _signOut() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await _client.auth.signOut();
      if (mounted) await _verifyCurrentAccount();
    } catch (_) {
      _showMessage('چوونەدەرەوە سەرکەوتوو نەبوو.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openChat() async {
    if (!_professional || !_acknowledged || _checkingAccount) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const RenmaProfessionalChatScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA),
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text('RENMA CHAT | پشکنینی سکرتێر'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(18),
            children: [
              Card(
                color: const Color(0xFFFFF5DF),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Row(children: [
                        Icon(Icons.science_outlined, color: Color(0xFF8B6000)),
                        SizedBox(width: 9),
                        Expanded(child: Text(
                          'تاقیکردنەوەی سەربەخۆ — نەبەستراوە بە داشبۆردەکان',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        )),
                      ]),
                      SizedBox(height: 8),
                      Text(
                        'ئەم پەڕەیە پەیوەستە بە Supabase ـی ڕاستەقینە. '
                        'خەزنکردنی کۆنتاکت، ناردنی نامە و وێنە داتای ڕاستەقینە '
                        'دروست دەکات. تەنها هەژماری تاقیکردنەوە بەکاربهێنە؛ '
                        'هیچ زانیارییەکی نەخۆش مەگوازەوە.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: _checkingAccount
                      ? const Column(children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 14),
                          Text('پشکنینی مۆڵەتی هەژمار...'),
                        ])
                      : _signedIn == null
                          ? _buildLogin()
                          : _buildSignedIn(),
                ),
              ),
              if (_statusError != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_statusError!,
                      style: const TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 14),
              const Text(
                'ڕێنمایی: دوو هەژماری پشتڕاستکراوی جیاواز پێویستن: '
                'یەکێک دکتۆر و ئەوی تر دەرمانساز. '
                'یەکەمیان لە Chrome و دووەمیان لە Edge یان پڕۆفایلێکی '
                'جیاوازی Browser بکەرەوە. ژمارەی هەژماری بەرامبەر '
                'بگەڕێ، کۆنتاکتەکە خەزن بکە، پاشان نامەیەکی تاقیکردنەوە بنێرە.',
                style: TextStyle(color: Colors.black54, height: 1.65),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogin() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('چوونەژوورەوە بە هەژماری تاقیکردنەوە',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'ئیمەیڵی دکتۆر / دەرمانساز / سکرتێر',
            border: OutlineInputBorder(),
          ),
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: !_passwordVisible,
          onSubmitted: (_) => _signIn(),
          decoration: InputDecoration(
            labelText: 'وشەی نهێنی',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
              icon: Icon(_passwordVisible ? Icons.visibility_off : Icons.visibility),
            ),
          ),
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _working ? null : _signIn,
          icon: const Icon(Icons.login),
          label: Text(_working ? 'چاوەڕوانی پەیوەندی...' : 'چوونەژوورەوە'),
          style: FilledButton.styleFrom(backgroundColor: _emerald),
        ),
      ],
    );
  }

  Widget _buildSignedIn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('هەژمارەکە چووەتە ژوورەوە',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(_signedIn?.email ?? 'هەژماری پشتڕاستکراو'),
        const SizedBox(height: 12),
        // Client-side diagnostics only; does not change any account permission.
        SelectableText(
          'Supabase host: ${Uri.parse(_testSupabaseUrl).host}\n'
          'Auth user ID: ${_accountCheckId ?? "—"}\n'
          'renma_chat_is_pro RPC: ${_serverPermissionResult ?? "no result"}',
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        if (_rpcErrorDetail != null) ...[
          const SizedBox(height: 6),
          SelectableText('RPC error: $_rpcErrorDetail',
            style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _checkingAccount || _working ? null : _verifyCurrentAccount,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('نوێکردنەوەی پشکنینی مۆڵەت'),
        ),
        const SizedBox(height: 12),
        if (!_professional)
          const Text(
            'وەڵامی RPC لەم سێشنی Browser ـەدا هێشتا true نییە. '
            'بەراوردی Auth user ID و Supabase host لەگەڵ هەژمار و '
            'پڕۆژەی پشکنراوی SQL بکە؛ هیچ ڕۆڵ یان داتایەک مەگۆڕە.',
            style: TextStyle(color: Colors.deepOrange),
          )
        else ...[
          const Row(children: [
            Icon(Icons.verified_user, color: _emerald),
            SizedBox(width: 8),
            Expanded(child: Text('مۆڵەتی هەژماری پیشەیی پشتڕاست کرایەوە.')),
          ]),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _acknowledged,
            onChanged: (v) => setState(() => _acknowledged = v ?? false),
            title: const Text('دەزانم ئەم تاقیکردنەوەیە لە Supabase خەزن دەکرێت.'),
            subtitle: const Text('تەنها پەیامی تاقیکردنەوە، نەک داتای نەخۆش.'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          FilledButton.icon(
            onPressed: _acknowledged ? _openChat : null,
            icon: const Icon(Icons.forum_outlined),
            label: const Text('کردنەوەی چاتی پیشەیی'),
            style: FilledButton.styleFrom(backgroundColor: _emerald),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _working ? null : _signOut,
          icon: const Icon(Icons.logout),
          label: const Text('چوونەدەرەوە'),
        ),
      ],
    );
  }
}
