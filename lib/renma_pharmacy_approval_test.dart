// RENMA HEALTH - PHARMACY APPROVAL / SECRETARY DELEGATION TEST (PHASE 3)
// NEW STANDALONE FILE. Does not change main.dart, the Doctor/Pharmacy/
// Secretary portals, existing chat files, schema, or policies.
// Run: flutter run -d edge -t lib/renma_pharmacy_approval_test.dart
//
// IMPORTANT: This test uses the REAL Supabase project. Doctor delegation and
// pharmacy approvals ARE SAVED to the new Phase-2 approval tables. Test with
// authorized accounts only. Phase-2 did NOT enforce approvals in chat yet;
// that requires a separate reviewed migration after UI testing.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseUrl = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_URL',
  defaultValue: 'https://kbgkqhwfzjdxpcnjuigi.supabase.co',
);
const _supabaseKey = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_KEY',
  defaultValue: 'sb_publishable_kX7esZ-t3gjTearSljkATw_1uIjSGT0',
);
const _navy = Color(0xFF11192D);
const _emerald = Color(0xFF009D70);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(url: _supabaseUrl, anonKey: _supabaseKey);
    runApp(const _ApprovalApp());
  } catch (e) {
    runApp(MaterialApp(
      home: Scaffold(body: Center(child: Text('Supabase initialization failed: $e'))),
    ));
  }
}

class _ApprovalApp extends StatelessWidget {
  const _ApprovalApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'RENMA — پەسەندکردنی دەرمانخانە',
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: _emerald),
          scaffoldBackgroundColor: const Color(0xFFF4F7FA),
        ),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const _ApprovalHome(),
      );
}

class _ApprovalHome extends StatefulWidget {
  const _ApprovalHome();

  @override
  State<_ApprovalHome> createState() => _ApprovalHomeState();
}

class _ApprovalHomeState extends State<_ApprovalHome> {
  final _client = Supabase.instance.client;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();

  bool _busy = false;
  bool _loading = false;
  bool _isDoctor = false;
  bool _showPassword = false;
  String? _error;
  String? _doctorProfile;
  String? _doctorLabel;
  String? _doctorId;
  String? _selectedPharmacy;
  String? _selectedPharmacyName;
  List<Map<String, dynamic>> _secretaries = [];
  List<Map<String, dynamic>> _assignedDoctors = [];
  List<Map<String, dynamic>> _approvals = [];
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _rows(dynamic result) {
    if (result is! List) throw StateError('شێوازی ئەنجامی Supabase نەناسراوە.');
    return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  String _str(dynamic input) => input == null ? '' : input.toString();

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    final seq = ++_generation;
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _isDoctor = false;
      _doctorProfile = null;
      _doctorLabel = null;
      _doctorId = null;
      _secretaries = [];
      _assignedDoctors = [];
      _approvals = [];
      _selectedPharmacy = null;
      _selectedPharmacyName = null;
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) return;
      final own = _rows(await _client.from('doctors')
          .select('id,profile_id,name,specialty,specialty2')
          .eq('profile_id', user.id).limit(1));
      if (!mounted || seq != _generation) return;
      if (own.isNotEmpty &&
          _str(own.first['specialty']).trim() != 'دەرمانساز' &&
          _str(own.first['specialty2']).trim() != 'دەرمانساز') {
        _isDoctor = true;
        _doctorId = _str(own.first['id']);
        _doctorProfile = user.id;
        _doctorLabel = _str(own.first['name']);
      } else {
        // Use the existing verified Secretary Portal RPC, never a broad
        // doctors-directory query, to discover the secretary's assignments.
        final assigned = _rows(await _client.rpc('renma_secretary_assigned_doctors'));
        if (!mounted || seq != _generation) return;
        _assignedDoctors = assigned;
        if (_assignedDoctors.isNotEmpty) {
          await _chooseDoctor(_str(_assignedDoctors.first['doctor_id']), refresh: false);
        }
      }
      if (!mounted || seq != _generation) return;
      await _reloadLists();
    } catch (e) {
      if (mounted && seq == _generation) setState(() => _error = e.toString());
    } finally {
      if (mounted && seq == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _chooseDoctor(String doctorId, {bool refresh = true}) async {
    final rows = _rows(await _client.from('doctors')
        .select('id,profile_id,name').eq('id', doctorId).limit(1));
    if (rows.isEmpty) throw StateError('دکتۆری پەسەندکەر نەدۆزرایەوە.');
    if (!mounted) return;
    setState(() {
      _doctorId = doctorId;
      _doctorProfile = _str(rows.first['profile_id']);
      _doctorLabel = _str(rows.first['name']);
      _selectedPharmacy = null;
      _selectedPharmacyName = null;
      _approvals = [];
    });
    if (refresh) await _reloadLists();
  }

  Future<void> _reloadLists() async {
    final doctor = _doctorProfile;
    if (doctor == null || doctor.isEmpty) return;
    try {
      final a = _rows(await _client.rpc(
        'renma_chat_list_doctor_pharmacy_approvals',
        params: {'p_doctor_profile': doctor},
      ));
      List<Map<String, dynamic>> secretaries = [];
      if (_isDoctor) {
        secretaries = _rows(await _client.rpc(
          'renma_chat_list_pharmacy_delegates',
          params: {'p_doctor_profile': doctor},
        ));
      }
      if (mounted) setState(() {
        _approvals = a;
        _secretaries = secretaries;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _login() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await _client.auth.signInWithPassword(
        email: _email.text.trim(), password: _password.text,
      );
      _password.clear();
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = 'چوونەژوورەوە سەرکەوتوو نەبوو: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.auth.signOut();
      _password.clear();
      _email.clear();
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String action) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('پشتڕاستکردنەوە'),
        content: Text('$action\n\nئەم گۆڕانکارییە لە Supabase ـی ڕاستەقینە تۆمار دەکرێت. ڕێساکانی چاتی کۆن هێشتا نەگۆڕاون.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('پشتڕاستە')),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _delegate(String secretaryId, bool enabled) async {
    if (!_isDoctor || _doctorProfile == null || _busy) return;
    if (!await _confirm(enabled
        ? 'مۆڵەتی پەسەندکردنی دەرمانخانە بدە بە سکرتێر.'
        : 'مۆڵەتی پەسەندکردنی دەرمانخانە لە سکرتێر وەربگرە.')) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('renma_chat_set_pharmacy_delegate', params: {
        'p_doctor_profile': _doctorProfile,
        'p_secretary_profile': secretaryId,
        'p_enabled': enabled,
      });
      await _reloadLists();
      _notice('مۆڵەتی سکرتێر نوێ کرایەوە.');
    } catch (e) {
      _notice('هەڵەی مۆڵەت: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _findPharmacy() async {
    if (_busy || _doctorProfile == null || _phone.text.trim().isEmpty) return;
    setState(() { _busy = true; _selectedPharmacy = null;
      _selectedPharmacyName = null; _error = null; });
    try {
      final results = _rows(await _client.rpc(
        'renma_chat_find_pharmacy_for_approval',
        params: {
          'p_doctor_profile': _doctorProfile,
          'p_phone': _phone.text.trim(),
        },
      ));
      if (!mounted) return;
      if (results.isEmpty) {
        _notice('دەرمانسازێکی تۆمارکراو بەم ژمارەیە نەدۆزرایەوە.');
      } else {
        setState(() {
          _selectedPharmacy = _str(results.first['pharmacist_profile_id']);
          _selectedPharmacyName = _str(results.first['display_name']);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approval(String pharmacistId, String name, bool approved) async {
    if (_busy || _doctorProfile == null) return;
    if (!await _confirm(approved
        ? 'دەرمانساز «$name» بۆ دکتۆری «$_doctorLabel» پەسەند بکرێت؟'
        : 'مۆڵەتی دەرمانساز «$name» هەڵبوەشێنرێتەوە؟')) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('renma_chat_set_pharmacy_approval', params: {
        'p_doctor_profile': _doctorProfile,
        'p_pharmacist_profile': pharmacistId,
        'p_approved': approved,
      });
      if (mounted) {
        setState(() {
          _selectedPharmacy = null;
          _selectedPharmacyName = null;
          _phone.clear();
        });
      }
      await _reloadLists();
      _notice(approved ? 'دەرمانخانە پەسەند کرا.' : 'پەسەندکردن هەڵوەشێنرایەوە.');
    } catch (e) {
      _notice('گۆڕانکاریی پەسەندکردن سەرکەوتوو نەبوو: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _box(String title, Widget child) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.bold, color: _navy,
              )),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = _client.auth.currentUser;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text('RENMA | پەسەندکردنی دەرمانخانە'),
        actions: [
          if (user != null)
            IconButton(tooltip: 'چوونەدەرەوە', onPressed: _busy ? null : _logout,
                icon: const Icon(Icons.logout)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(color: const Color(0xFFFFF4DB),
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('تاقیکردنەوەی قۆناغی ٣: پەسەندکردن و مۆڵەتی سکرتێر لە Supabase تۆمار دەکرێن. '
                      'بەڵام مۆڵەتی چاتی پێشوومان هێشتا بە پەسەندکردنی نوێ نەبەستراوە. '
                      'تەنها هەژماری تاقیکردنەوە بەکاربهێنە؛ زانیاری نەخۆش مەبەکاربهێنە.'),
                ),
              ),
              const SizedBox(height: 10),
              if (_loading) const LinearProgressIndicator(),
              if (_error != null) Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: SelectableText('پشکنین: $_error',
                    style: const TextStyle(color: Colors.red)),
              ),
              if (user == null) _box('چوونەژوورەوەی دکتۆر یان سکرتێر',
                Column(children: [
                  TextField(controller: _email,
                    decoration: const InputDecoration(labelText: 'ئیمەیڵ'),
                    keyboardType: TextInputType.emailAddress),
                  TextField(controller: _password, obscureText: !_showPassword,
                    decoration: InputDecoration(labelText: 'وشەی نهێنی',
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _showPassword = !_showPassword),
                        icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                      )),
                    onSubmitted: (_) => _login()),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _busy ? null : _login,
                    child: const Text('چوونەژوورەوە')),
                ]),
              ) else ...[
                _box('هەژماری چالاک', Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(user.email ?? 'هەژماری بێ ئیمەیڵ'),
                    const SizedBox(height: 8),
                    Text(_isDoctor ? 'ڕۆڵ: دکتۆر' : 'ڕۆڵ: سکرتێر'),
                    const SizedBox(height: 5),
                    Text('دکتۆری هەڵبژێردراو: ${_doctorLabel ?? 'هیچ'}'),
                    if (!_isDoctor && _assignedDoctors.length > 1)
                      DropdownButtonFormField<String>(
                        key: ValueKey(_doctorId),
                        initialValue: _doctorId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'دکتۆری پەیوەندیدار هەڵبژێرە'),
                        items: _assignedDoctors.map((row) => DropdownMenuItem(
                          value: _str(row['doctor_id']),
                          child: Text(_str(row['doctor_name']),
                            overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: _busy ? null : (id) async {
                          if (id == null) return;
                          try { await _chooseDoctor(id); }
                          catch (e) { _notice('هەڵە: $e'); }
                        },
                      ),
                    OutlinedButton.icon(
                      onPressed: _busy || _loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('نوێکردنەوەی لیستەکان'),
                    ),
                  ],
                )),
                if (_doctorProfile == null || _doctorProfile!.isEmpty)
                  _box('مۆڵەت', const Text(
                      'ئەم هەژمارە وەک دکتۆری تۆمارکراو یان سکرتێری پەسەندکراو ناسراو نییە.')),
                if (_isDoctor && _doctorProfile != null)
                  _box('سکرتێرەکان و مۆڵەتی پەسەندکردن',
                    _secretaries.isEmpty
                    ? const Text('سکرتێری چالاک نەدۆزرایەوە.')
                    : Column(children: _secretaries.map((s) {
                        final enabled = s['can_approve_pharmacies'] == true;
                        return SwitchListTile(
                          title: Text(_str(s['display_name'])),
                          subtitle: Text(enabled
                            ? 'مۆڵەتی پەسەندکردنی دەرمانخانە هەیە.'
                            : 'مۆڵەتی پەسەندکردنی دەرمانخانەی نییە.'),
                          value: enabled,
                          onChanged: _busy ? null : (value) => _delegate(
                            _str(s['secretary_profile_id']), value),
                        );
                      }).toList()),
                  ),
                if (_doctorProfile != null)
                  _box('دۆزینەوە و پەسەندکردنی دەرمانخانە', Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'ژمارەی مۆبایلی دەرمانساز',
                          prefixIcon: Icon(Icons.phone)),
                        onSubmitted: (_) => _findPharmacy()),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _busy ? null : _findPharmacy,
                        icon: const Icon(Icons.search),
                        label: const Text('گەڕانی دەرمانساز'),
                      ),
                      if (_selectedPharmacy != null) ...[
                        const SizedBox(height: 12),
                        ListTile(
                          title: Text(_selectedPharmacyName ?? 'دەرمانساز'),
                          subtitle: Text('پەسەندکردن بۆ دکتۆری: $_doctorLabel'),
                          trailing: IconButton(
                            tooltip: 'پەسەندکردن',
                            onPressed: _busy ? null : () => _approval(
                              _selectedPharmacy!, _selectedPharmacyName ?? '', true),
                            icon: const Icon(Icons.person_add_alt_1, color: _emerald),
                          ),
                        ),
                      ],
                    ],
                  )),
                if (_doctorProfile != null)
                  _box('دەرمانخانە پەسەندکراوەکانی ئەو دکتۆرە',
                    _approvals.isEmpty
                    ? const Text('هێشتا دەرمانخانەیەک پەسەند نەکراوە.')
                    : Column(children: _approvals.map((a) {
                        final name = _str(a['display_name']);
                        return ListTile(
                          title: Text(name),
                          subtitle: const Text('پەسەندکراو بۆ ئەم دکتۆرە'),
                          trailing: _isDoctor
                            ? IconButton(
                                tooltip: 'هەڵوەشاندنەوەی پەسەندکردن',
                                icon: const Icon(Icons.person_remove, color: Colors.red),
                                onPressed: _busy ? null : () => _approval(
                                  _str(a['pharmacist_profile_id']), name, false),
                              )
                            : const Icon(Icons.verified, color: _emerald),
                        );
                      }).toList()),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
