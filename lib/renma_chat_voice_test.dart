// RENMA HEALTH — ONE-FILE VOICE CHAT TEST (ADD ONLY)
// New test entry point, not a replacement for any existing Dart file.
// Keep lib/renma_chat_camera.dart as already tested; no other project files
// are imported. Supabase schema already supports kind='voice', WAV, private media.
// Additional pubspec dependencies: record, audioplayers.
// Web test: flutter run -d edge -t lib/renma_chat_voice_test.dart
// The recording is local until the user explicitly taps the SEND icon.

import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_chat_camera.dart';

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

// RENMA HEALTH — Professional Chat (ADD-ONLY, separate feature module)
//
// Usage: open const RenmaProfessionalChatScreen() from an already authenticated
// Doctor Portal or Pharmacist Dashboard AFTER explicit approval to wire a route.
// Do NOT replace main.dart, doctor_portal_screen.dart, or the pharmacy dashboard.
// Requires the separately installed, tested renma_chat_camera.dart in lib/.
// Uses the exact Phase-2 database objects created by the user.
//
// Phase covered: professional phone lookup, personal saved contacts, unsaved
// incoming requests, text chat, camera photos and gallery photos, private media.
// NOT YET INCLUDED: audio/video calls, push notifications,
// shared professional avatar photos, abuse-prevention rate limits.
// Backend has RLS; client-side guards below are convenience only.
// Do not use for identifying patient details without appropriate consent.




const _chatNavy = Color(0xFF11192D);
const _chatGreen = Color(0xFF009D70);
const _chatBackground = Color(0xFFF4F7FA);

class _RenmaPerson {
  const _RenmaPerson({
    required this.id,
    required this.name,
    required this.profession,
    this.conversationId,
  });

  final String id;
  final String name;
  final String profession;
  final String? conversationId;

  factory _RenmaPerson.fromRow(Map<String, dynamic> row) {
    return _RenmaPerson(
      id: (row['profile_id'] ?? '').toString(),
      name: (row['display_name'] ?? 'بێ ناو').toString(),
      profession: (row['profession'] ?? '').toString(),
      conversationId: row['conversation_id']?.toString(),
    );
  }

  bool get isPharmacist => profession == 'pharmacist';
}

List<_RenmaPerson> _peopleFromRpc(dynamic data) {
  if (data is! List) return const [];
  return data
      .whereType<Map>()
      .map((row) => _RenmaPerson.fromRow(Map<String, dynamic>.from(row)))
      .where((person) => person.id.isNotEmpty)
      .toList();
}

/// Opens within the existing signed-in RENMA application.
class RenmaProfessionalChatScreen extends StatefulWidget {
  const RenmaProfessionalChatScreen({super.key});

  @override
  State<RenmaProfessionalChatScreen> createState() =>
      _RenmaProfessionalChatScreenState();
}

class _RenmaProfessionalChatScreenState
    extends State<RenmaProfessionalChatScreen> {
  final _phoneInput = TextEditingController();
  final _client = Supabase.instance.client;
  List<_RenmaPerson> _saved = const [];
  List<_RenmaPerson> _requests = const [];
  List<_RenmaPerson> _found = const [];
  bool _loading = true;
  bool _searching = false;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _phoneInput.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_client.auth.currentUser == null) {
        throw StateError('تکایە سەرەتا بە هەژماری دکتۆر یان دەرمانساز بچۆ ژوورەوە.');
      }
      final savedData = await _client.rpc('renma_chat_saved_contacts');
      final requestsData = await _client.rpc('renma_chat_unsaved_inbox');
      if (!mounted) return;
      setState(() {
        _saved = _peopleFromRpc(savedData);
        _requests = _peopleFromRpc(requestsData);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'نەتوانرا لیستی کۆنتاکتەکان بخوێندرێتەوە: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _findByPhone() async {
    if (_searching) return;
    final phone = _phoneInput.text.trim();
    // Exact-match server lookup only; never search on each typed character.
    if (phone.replaceAll(RegExp(r'[^0-9٠-٩۰-۹]'), '').length < 9) {
      _notice('ژمارەی تەلەفۆن بە تەواوی بنووسە.');
      return;
    }
    setState(() {
      _searching = true;
      _found = const [];
    });
    try {
      final response = await _client.rpc(
        'renma_chat_find_by_phone',
        params: {'p_phone': phone},
      );
      if (!mounted) return;
      setState(() => _found = _peopleFromRpc(response));
      if (_found.isEmpty) {
        _notice('هیچ هەژمارێکی پیشەیی بەو ژمارەیە نەدۆزرایەوە.');
      }
    } catch (error) {
      _notice('گەڕان سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _saveContact(_RenmaPerson person) async {
    try {
      await _client.rpc('renma_chat_save_contact',
          params: {'p_target': person.id});
      if (!mounted) return;
      _notice('کۆنتاکتەکە پاشەکەوت کرا.');
      await _refresh();
    } catch (error) {
      _notice('پاشەکەوتکردن سەرکەوتوو نەبوو: $error');
    }
  }

  Future<void> _removeContact(_RenmaPerson person) async {
    try {
      await _client.rpc('renma_chat_unsave_contact',
          params: {'p_target': person.id});
      if (!mounted) return;
      _notice('کۆنتاکتەکە لە لیستی تۆ لابرا؛ چاتەکە نەسڕاوەتەوە.');
      await _refresh();
    } catch (error) {
      _notice('لابردنی کۆنتاکت سەرکەوتوو نەبوو: $error');
    }
  }

  Future<void> _openChat(_RenmaPerson person) async {
    // Every action is checked again on the server. A phone number alone
    // never authorizes opening unrelated conversations.
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _RenmaThreadScreen(person: person),
      ),
    );
    if (mounted) await _refresh();
  }

  Widget _personRow(_RenmaPerson person,
      {required bool saved, bool isRequest = false}) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFDFF4EC),
          child: Icon(person.isPharmacist ? Icons.local_pharmacy : Icons.medical_services,
              color: _chatGreen),
        ),
        title: Text(person.name,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(person.profession == 'secretary' ? 'سکرتێر' : (person.isPharmacist ? 'دەرمانساز' : 'دکتۆر')),
        onTap: () => _openChat(person),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (!saved)
            IconButton(
              tooltip: 'خەزنکردنی کۆنتاکت',
              icon: const Icon(Icons.person_add_alt_1, color: _chatGreen),
              onPressed: () => _saveContact(person),
            ),
          if (saved)
            PopupMenuButton<String>(
              tooltip: 'هەڵبژاردنەکان',
              onSelected: (value) {
                if (value == 'remove') _removeContact(person);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'remove', child: Text('لابردن لە کۆنتاکتەکان')),
              ],
            ),
          Icon(isRequest ? Icons.mark_chat_unread : Icons.chevron_left,
              color: _chatGreen),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final savedIds = _saved.map((e) => e.id).toSet();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _chatBackground,
        appBar: AppBar(
          backgroundColor: _chatNavy,
          foregroundColor: Colors.white,
          title: const Text('RENMA | چاتی پیشەیی'),
          actions: [
            IconButton(onPressed: _loading ? null : _refresh,
                tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh)),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              const Text('دکتۆر ↔ دەرمانساز ↔ سکرتێر',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 5),
              const Text('تەنها کۆنتاکتی خەزنکراو لە لیستی سەرەکی دەردەکەوێت. '
                  'بۆ کەسی نوێ بە ژمارەی تەواوی مۆبایل بگەڕێ.',
                  style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 15),
              Row(children: [
                Expanded(child: TextField(
                  controller: _phoneInput,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'ژمارەی مۆبایلی پیشەیی',
                    hintText: '07xxxxxxxxx یا +9647xxxxxxxxx',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  onSubmitted: (_) => _findByPhone(),
                )),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _searching ? null : _findByPhone,
                  style: FilledButton.styleFrom(backgroundColor: _chatGreen,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14)),
                  icon: _searching
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2,
                              color: Colors.white))
                      : const Icon(Icons.search),
                  label: const Text('گەڕان'),
                ),
              ]),
              if (_found.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('ئەنجامی گەڕان',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ..._found.map((p) => _personRow(p, saved: savedIds.contains(p.id))),
              ],
              const SizedBox(height: 18),
              Wrap(spacing: 9, children: [
                ChoiceChip(label: Text('کۆنتاکتەکان (${_saved.length})'),
                    selected: _tab == 0, onSelected: (_) => setState(() => _tab = 0)),
                ChoiceChip(label: Text('داواکارییەکانی چات (${_requests.length})'),
                    selected: _tab == 1, onSelected: (_) => setState(() => _tab = 1)),
              ]),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(padding: EdgeInsets.all(25),
                    child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Padding(padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)))
              else if (_tab == 0 && _saved.isEmpty)
                const Padding(padding: EdgeInsets.all(18),
                    child: Text('هێشتا کۆنتاکتێکت خەزن نەکردووە.'))
              else if (_tab == 1 && _requests.isEmpty)
                const Padding(padding: EdgeInsets.all(18),
                    child: Text('هیچ داواکارییەکی نوێی چات نییە.'))
              else
                ...(_tab == 0 ? _saved : _requests).map((p) => _personRow(
                  p, saved: _tab == 0, isRequest: _tab == 1)),
              const SizedBox(height: 28),
              const Text('وێنەی پرۆفایل لەم قۆناغەدا بە ئایکۆن دەردەکەوێت؛ '
                  'وێنە تایبەتییەکان بەبێ ڕەزامەندی بڵاو ناکرێنەوە.',
                  style: TextStyle(fontSize: 11, color: Colors.black54)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RenmaThreadScreen extends StatefulWidget {
  const _RenmaThreadScreen({required this.person});
  final _RenmaPerson person;

  @override
  State<_RenmaThreadScreen> createState() => _RenmaThreadScreenState();
}

class _RenmaThreadScreenState extends State<_RenmaThreadScreen> {
  final _client = Supabase.instance.client;
  final _entry = TextEditingController();
  final Map<String, Future<Uint8List>> _imageCache = {};
  // Voice recordings use PCM streams converted to WAV, so the same private
  // storage format works on Edge/Chrome, Android and iOS without platform IO.
  static const int _voiceSampleRate = 24000;
  static const int _voiceMaxSeconds = 45;
  static const int _voiceMaxBytes = 10 * 1024 * 1024;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  final AudioPlayer _voicePlayer = AudioPlayer();
  StreamSubscription<Uint8List>? _voiceSub;
  StreamSubscription<void>? _playCompletedSub;
  Completer<void>? _voiceStreamDone;
  Timer? _voiceTimer;
  BytesBuilder? _voicePcm;
  Uint8List? _voiceDraft;
  bool _recording = false;
  bool _startingVoice = false;
  bool _finishingVoice = false;
  bool _voiceOverflow = false;
  bool _playBusy = false;
  int _voiceSeconds = 0;
  String? _playingVoice;
  RealtimeChannel? _channel;
  String? _conversationId;
  List<Map<String, dynamic>> _messages = const [];
  bool _busy = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _playCompletedSub = _voicePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingVoice = null);
    });
    _initialize();
  }

  @override
  void dispose() {
    _voiceTimer?.cancel();
    _voiceSub?.cancel();
    _playCompletedSub?.cancel();
    // Stop microphone access when leaving the screen; no background capture.
    unawaited(_voiceRecorder.cancel().then((_) => _voiceRecorder.dispose())
        .catchError((Object _) {}));
    unawaited(_voicePlayer.dispose());
    _entry.dispose();
    final channel = _channel;
    if (channel != null) {
      _client.removeChannel(channel);
    }
    super.dispose();
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _initialize() async {
    try {
      final me = _client.auth.currentUser;
      if (me == null) throw StateError('هەژمارەکەت چووەتە دەرەوە.');
      final result = await _client.rpc('renma_chat_open_conversation',
          params: {'p_target': widget.person.id});
      final id = result?.toString() ?? '';
      if (id.isEmpty) throw StateError('نەتوانرا گفتوگۆ بکرێتەوە.');
      if (!mounted) return;
      _conversationId = id;
      await _loadMessages();
      if (!mounted) return;
      _channel = _client.channel('renma-chat-$id')
        ..onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'renma_chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: id,
          ),
          callback: (_) => _loadMessages(),
        ).subscribe();
    } catch (error) {
      if (mounted) setState(() => _error = 'کردنەوەی چات سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadMessages() async {
    final id = _conversationId;
    if (id == null) return;
    try {
      final response = await _client
          .from('renma_chat_messages')
          .select('id, sender_profile_id, kind, body, storage_path, created_at')
          .eq('conversation_id', id)
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted || _conversationId != id) return;
      setState(() => _messages = List<Map<String, dynamic>>.from(response));
    } catch (error) {
      _notice('نەتوانرا پەیامەکان بخوێندرێنەوە: $error');
    }
  }

  Future<void> _sendText() async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    final body = _entry.text.trim();
    if (_sending || _recording || _voiceDraft != null || id == null || myId == null || body.isEmpty) return;
    if (body.length > 4000) {
      _notice('نامەکە نابێت زیاتر لە ٤٠٠٠ پیت بێت.');
      return;
    }
    setState(() => _sending = true);
    try {
      await _client.from('renma_chat_messages').insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': 'text',
        'body': body,
      });
      if (!mounted) return;
      if (_entry.text.trim() == body) _entry.clear();
      await _loadMessages();
    } catch (error) {
      _notice('نامەکە نەنێردرا: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _takePhoto() async {
    if (_sending || _recording || _voiceDraft != null || _conversationId == null) return;
    final photo = await Navigator.of(context).push<RenmaChatPhoto>(
      MaterialPageRoute(builder: (_) => const RenmaChatCameraPage()),
    );
    if (photo == null || !mounted) return;
    await _sendPhoto(photo.bytes, 'jpg', 'image/jpeg');
  }

  Future<void> _choosePhoto() async {
    if (_sending || _recording || _voiceDraft != null || _conversationId == null) return;
    try {
      final chosen = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: true,
        allowMultiple: false,
      );
      if (chosen == null || chosen.files.isEmpty) return;
      final item = chosen.files.single;
      final bytes = item.bytes;
      if (bytes == null) throw StateError('نەتوانرا فایلی وێنە بخوێندرێتەوە.');
      // Verify actual magic bytes; do not rely on an untrusted file name.
      final kind = _detectPhoto(bytes);
      if (kind == null) throw StateError('تەنها JPG، PNG یان WebP پشتگیری دەکرێت.');
      await _sendPhoto(bytes, kind.$1, kind.$2);
    } catch (error) {
      _notice('وێنەکە هەڵنەبژێردرا: $error');
    }
  }

  (String, String)? _detectPhoto(Uint8List data) {
    if (data.length >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) {
      return ('jpg', 'image/jpeg');
    }
    if (data.length >= 8 && data[0] == 0x89 && data[1] == 0x50 &&
        data[2] == 0x4E && data[3] == 0x47 && data[4] == 0x0D &&
        data[5] == 0x0A && data[6] == 0x1A && data[7] == 0x0A) {
      return ('png', 'image/png');
    }
    if (data.length >= 12 && data[0] == 0x52 && data[1] == 0x49 &&
        data[2] == 0x46 && data[3] == 0x46 && data[8] == 0x57 &&
        data[9] == 0x45 && data[10] == 0x42 && data[11] == 0x50) {
      return ('webp', 'image/webp');
    }
    return null;
  }

  Future<void> _sendPhoto(Uint8List bytes, String extension, String mime) async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    if (_sending || id == null || myId == null) return;
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      _notice('قەبارەی وێنە نابێت زیاتر لە ١٠ مێگابایت بێت.');
      return;
    }
    setState(() => _sending = true);
    final path = '$id/$myId/photo_${DateTime.now().microsecondsSinceEpoch}.$extension';
    try {
      await _client.storage.from('renma-chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      // Only write the message AFTER the private upload succeeded.
      await _client.from('renma_chat_messages').insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': 'photo',
        'storage_path': path,
      });
      if (!mounted) return;
      await _loadMessages();
    } catch (error) {
      // The SQL migration intentionally disallows direct client-side deletion;
      // if the DB insert failed after upload, a private orphan can remain.
      // A future trusted server cleanup job can remove such orphans.
      _notice('ناردنی وێنە سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }


  // A microphone action NEVER uploads anything on its own. The user can
  // preview or delete the WAV draft and must explicitly press send.
  Future<void> _startVoice() async {
    if (_startingVoice || _finishingVoice || _recording || _sending ||
        _voiceDraft != null || _conversationId == null) return;
    setState(() => _startingVoice = true);
    try {
      final granted = await _voiceRecorder.hasPermission();
      if (!granted) {
        throw StateError('مۆڵەتی مایکرۆفۆن نەدرا. لە Browser مۆڵەتی Microphone بدە.');
      }
      final stream = await _voiceRecorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _voiceSampleRate,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ));
      if (!mounted) {
        await _voiceRecorder.cancel();
        return;
      }
      final pcm = BytesBuilder(copy: false);
      final done = Completer<void>();
      _voicePcm = pcm;
      _voiceOverflow = false;
      _voiceStreamDone = done;
      _voiceSub = stream.listen((chunk) {
        if (_voiceOverflow) return;
        if (pcm.length + chunk.length > _voiceMaxBytes - 44) {
          _voiceOverflow = true;
          unawaited(_stopVoice(saveDraft: false));
          return;
        }
        pcm.add(chunk);
      }, onError: (Object error) {
        _voiceOverflow = true;
        if (!done.isCompleted) done.complete();
        _notice('هەڵەی مایکرۆفۆن: $error');
        unawaited(_stopVoice(saveDraft: false));
      }, onDone: () {
        if (!done.isCompleted) done.complete();
      });
      setState(() {
        _recording = true;
        _voiceSeconds = 0;
      });
      _voiceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_recording || _finishingVoice) {
          timer.cancel();
          return;
        }
        if (_voiceSeconds + 1 >= _voiceMaxSeconds) {
          unawaited(_stopVoice(saveDraft: true));
        } else {
          setState(() => _voiceSeconds++);
        }
      });
    } catch (error) {
      _notice('تۆمارکردنی دەنگ دەستپێنەکرد: $error');
    } finally {
      if (mounted) setState(() => _startingVoice = false);
    }
  }

  Future<void> _stopVoice({required bool saveDraft}) async {
    if (_finishingVoice || !_recording) return;
    setState(() => _finishingVoice = true);
    _voiceTimer?.cancel();
    try {
      await _voiceRecorder.stop();
      await _voiceStreamDone?.future.timeout(const Duration(seconds: 3),
          onTimeout: () {});
      await _voiceSub?.cancel();
      if (saveDraft && !_voiceOverflow) {
        final pcm = _voicePcm?.takeBytes() ?? Uint8List(0);
        // Minimum 0.25 sec, to prevent sending empty recordings.
        if (pcm.length < _voiceSampleRate ~/ 2) {
          _notice('دەنگەکە زۆر کورتە؛ دووبارە هەوڵ بدە.');
        } else {
          final wav = _wavFromPcm(pcm);
          if (wav.length > _voiceMaxBytes) {
            _notice('قەبارەی دەنگەکە زۆر گەورەیە.');
          } else if (mounted) {
            setState(() => _voiceDraft = wav);
          }
        }
      } else if (_voiceOverflow) {
        _notice('قەبارەی دەنگەکە لە ١٠ مێگابایت زیاتر بوو.');
      }
    } catch (error) {
      _notice('ڕاگرتنی تۆمارکردنی دەنگ سەرکەوتوو نەبوو: $error');
    } finally {
      _voiceSub = null;
      _voiceStreamDone = null;
      _voicePcm = null;
      if (mounted) {
        setState(() {
          _recording = false;
          _finishingVoice = false;
          _voiceSeconds = 0;
        });
      }
    }
  }

  Uint8List _wavFromPcm(Uint8List pcm) {
    // PCM signed 16-bit little-endian, one channel at _voiceSampleRate Hz.
    final wav = Uint8List(44 + pcm.length);
    final header = ByteData.view(wav.buffer);
    void ascii(int start, String value) {
      for (var i = 0; i < value.length; ++i) {
        wav[start + i] = value.codeUnitAt(i);
      }
    }
    ascii(0, 'RIFF');
    header.setUint32(4, wav.length - 8, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, _voiceSampleRate, Endian.little);
    header.setUint32(28, _voiceSampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);
    wav.setRange(44, wav.length, pcm);
    return wav;
  }

  Future<void> _playVoice(String path) async {
    if (_playBusy || _recording || _finishingVoice) return;
    if (_playingVoice == path) {
      await _voicePlayer.stop();
      if (mounted) setState(() => _playingVoice = null);
      return;
    }
    setState(() => _playBusy = true);
    try {
      final Uint8List bytes;
      if (path == '__local_draft__') {
        final draft = _voiceDraft;
        if (draft == null) return;
        bytes = draft;
      } else {
        // Access is authenticated through the PRIVATE Supabase storage bucket.
        bytes = await _client.storage.from('renma-chat-media').download(path);
      }
      if (bytes.length < 44 || bytes.length > _voiceMaxBytes) {
        throw StateError('فایلی دەنگی نادروستە یان گەورەترە لە ١٠ مێگابایت.');
      }
      await _voicePlayer.stop();
      await _voicePlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      if (mounted) setState(() => _playingVoice = path);
    } catch (error) {
      _notice('نەتوانرا گوێ لە دەنگەکە بگیرێت: $error');
    } finally {
      if (mounted) setState(() => _playBusy = false);
    }
  }

  Future<void> _sendVoice() async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    final bytes = _voiceDraft;
    if (_sending || _recording || _finishingVoice || id == null ||
        myId == null || bytes == null) return;
    if (bytes.length <= 44 || bytes.length > _voiceMaxBytes) {
      _notice('فایلی دەنگی نادروستە.');
      return;
    }
    setState(() => _sending = true);
    final path = '$id/$myId/voice_${DateTime.now().microsecondsSinceEpoch}.wav';
    try {
      await _client.storage.from('renma-chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'audio/wav', upsert: false),
      );
      await _client.from('renma_chat_messages').insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': 'voice',
        'storage_path': path,
      });
      await _voicePlayer.stop();
      if (!mounted) return;
      setState(() {
        _voiceDraft = null;
        _playingVoice = null;
      });
      await _loadMessages();
    } catch (error) {
      // Preserve draft for retry if upload or message insertion failed.
      _notice('ناردنی پەیامی دەنگی سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _discardVoice() async {
    if (_recording) {
      await _stopVoice(saveDraft: false);
    }
    await _voicePlayer.stop();
    if (mounted) {
      setState(() {
        _voiceDraft = null;
        _playingVoice = null;
      });
    }
  }

  Widget _voiceComposer() {
    if (_recording || _finishingVoice) {
      return Container(
        color: const Color(0xFFFFF1F0),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(children: [
          const Icon(Icons.fiber_manual_record, color: Colors.red),
          const SizedBox(width: 6),
          Text('تۆمارکردن: ${_voiceSeconds}s / ${_voiceMaxSeconds}s'),
          const Spacer(),
          IconButton(
            tooltip: 'وەستاندن و پێشبینینی دەنگ',
            onPressed: _finishingVoice ? null : () => _stopVoice(saveDraft: true),
            icon: const Icon(Icons.stop_circle, color: _chatGreen),
          ),
          IconButton(
            tooltip: 'هەڵوەشاندنەوەی تۆمارکردن',
            onPressed: _finishingVoice ? null : _discardVoice,
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          ),
        ]),
      );
    }
    if (_voiceDraft != null) {
      final seconds = ((_voiceDraft!.length - 44) / (_voiceSampleRate * 2))
          .ceil();
      return Container(
        color: const Color(0xFFE6F6EE),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(children: [
          IconButton(
            tooltip: 'گوێگرتن لە دەنگ پێش ناردن',
            onPressed: _playBusy ? null : () => _playVoice('__local_draft__'),
            icon: Icon(_playingVoice == '__local_draft__'
                ? Icons.stop_circle : Icons.play_circle_fill, color: _chatGreen),
          ),
          Expanded(child: Text('دەنگی ئامادە: $seconds چرکە — پێش ناردن بیبیستە')),
          IconButton(
            tooltip: 'ناردنی پەیامی دەنگی',
            onPressed: _sending ? null : _sendVoice,
            icon: const Icon(Icons.send, color: _chatGreen),
          ),
          IconButton(
            tooltip: 'سڕینەوەی دەنگی ئامادە',
            onPressed: _sending ? null : _discardVoice,
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          ),
        ]),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _messageContent(Map<String, dynamic> message) {
    final kind = (message['kind'] ?? '').toString();
    if (kind == 'text') {
      return Text((message['body'] ?? '').toString());
    }
    if (kind == 'photo') {
      final path = (message['storage_path'] ?? '').toString();
      if (path.isEmpty) return const Text('وێنە بەردەست نییە.');
      final future = _imageCache.putIfAbsent(path,
          () => _client.storage.from('renma-chat-media').download(path));
      return FutureBuilder<Uint8List>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('نەتوانرا وێنە بکرێتەوە.');
          }
          if (!snapshot.hasData) {
            return const SizedBox(width: 30, height: 30,
                child: CircularProgressIndicator(strokeWidth: 2));
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(snapshot.data!, width: 220,
                fit: BoxFit.contain),
          );
        },
      );
    }
    if (kind == 'voice') {
      final path = (message['storage_path'] ?? '').toString();
      if (path.isEmpty) return const Text('پەیامی دەنگی بەردەست نییە.');
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: _playingVoice == path ? 'وەستاندن' : 'گوێگرتن لە پەیامی دەنگی',
          onPressed: _playBusy ? null : () => _playVoice(path),
          icon: Icon(_playingVoice == path
              ? Icons.stop_circle : Icons.play_circle_fill, color: _chatGreen),
        ),
        const Text('پەیامی دەنگی'),
      ]);
    }
    return const Text('جۆری پەیامەکە نەناسراوە.');
  }

  Widget _bubble(Map<String, dynamic> message) {
    final mine = message['sender_profile_id'] == _client.auth.currentUser?.id;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFFDDF4EC) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE1E7EC)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _messageContent(message),
          const SizedBox(height: 5),
          Text((message['created_at'] ?? '').toString().split('.').first,
              style: const TextStyle(fontSize: 9, color: Colors.black45)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _chatBackground,
        appBar: AppBar(
          backgroundColor: _chatNavy,
          foregroundColor: Colors.white,
          title: Row(children: [
            CircleAvatar(backgroundColor: const Color(0xFF27534B),
              child: Icon(widget.person.isPharmacist
                  ? Icons.local_pharmacy : Icons.medical_services,
                color: Colors.white)),
            const SizedBox(width: 9),
            Expanded(child: Text(widget.person.name,
                overflow: TextOverflow.ellipsis)),
          ]),
        ),
        body: SafeArea(child: Column(children: [
          if (_busy) const LinearProgressIndicator(color: _chatGreen),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(12),
                child: Text(_error!, style: const TextStyle(color: Colors.red))),
          Expanded(child: _messages.isEmpty
              ? Center(child: Text(_busy ? 'چاتەکە دەکرێتەوە...'
                  : 'هێشتا پەیامێک نییە.'))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length,
                  itemBuilder: (_, index) => _bubble(_messages[index]),
                )),
          if (_conversationId != null && (_recording || _voiceDraft != null || _finishingVoice))
            _voiceComposer(),
          if (_conversationId != null)
            Container(color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                IconButton(
                  tooltip: 'دەستپێکردنی تۆمارکردنی پەیامی دەنگی',
                  onPressed: (_sending || _recording || _startingVoice ||
                          _finishingVoice || _voiceDraft != null)
                      ? null : _startVoice,
                  icon: _startingVoice
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.mic, color: _chatGreen),
                ),
                IconButton(
                    tooltip: 'کامێرا',
                    onPressed: (_sending || _recording || _voiceDraft != null) ? null : _takePhoto,
                    icon: const Icon(Icons.photo_camera, color: _chatGreen)),
                IconButton(
                    tooltip: 'وێنە لە گەلەری',
                    onPressed: (_sending || _recording || _voiceDraft != null) ? null : _choosePhoto,
                    icon: const Icon(Icons.photo_library, color: _chatGreen)),
                Expanded(child: TextField(
                  controller: _entry,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 4000,
                  decoration: const InputDecoration(
                      hintText: 'نامە بنووسە...',
                      border: OutlineInputBorder(),
                      counterText: ''),
                )),
                IconButton(
                  tooltip: 'ناردن',
                  onPressed: (_sending || _recording || _voiceDraft != null) ? null : _sendText,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send, color: _chatGreen),
                ),
              ]),
            ),
        ])),
      ),
    );
  }
}
