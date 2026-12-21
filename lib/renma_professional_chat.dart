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
// Phase 1 adds voice, PDF and urgent flag to both thread types.
// NOT YET INCLUDED: audio/video calls, push notifications,
// shared professional avatar photos, abuse-prevention rate limits.
// Backend has RLS; client-side guards below are convenience only.
// Do not use for identifying patient details without appropriate consent.

import 'dart:async';
import 'dart:typed_data';

import 'renma_voice_player_native.dart'
    if (dart.library.html) 'renma_voice_player_web.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_chat_camera.dart';

const _chatNavy = Color(0xFF11192D);
const _chatGreen = Color(0xFF009D70);
const _chatBackground = Color(0xFFF4F7FA);

// ADDITIVE: work conversations are separate from personal two-person chats.
class _RenmaClinicConversation {
  const _RenmaClinicConversation({
    required this.id,
    required this.doctorProfileId,
    required this.pharmacistProfileId,
    required this.doctorName,
    required this.pharmacyName,
  });

  final String id;
  final String doctorProfileId;
  final String pharmacistProfileId;
  final String doctorName;
  final String pharmacyName;
}

class _RenmaApprovedClinicPharmacy {
  const _RenmaApprovedClinicPharmacy({required this.id, required this.name});
  final String id;
  final String name;
}

List<Map<String, dynamic>> _renmaChatRows(dynamic data) {
  if (data is! List) return const [];
  return data.whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row)).toList();
}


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
  bool get isSecretary => profession == 'secretary';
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

  // The clinic view loads independently so private chat stays unchanged.
  List<_RenmaClinicConversation> _clinicConversations = const [];
  List<_RenmaApprovedClinicPharmacy> _approvedClinicPharmacies = const [];
  String? _clinicDoctorProfileId;
  String _clinicDoctorName = 'پزیشک';
  String? _clinicError;
  String? _clinicApprovalsError;
  bool _clinicLoading = false;
  String? _openingClinicPharmacyId;
  int _clinicLoadVersion = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    ++_clinicLoadVersion;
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

  // ADDITIVE: each clinic conversation belongs to one doctor + pharmacy.
  // RLS on renma_chat_clinic_conversations controls which records are visible.
  Future<void> _refreshClinic() async {
    final request = ++_clinicLoadVersion;
    if (!mounted) return;
    setState(() {
      _clinicLoading = true;
      _clinicError = null;
      _clinicApprovalsError = null;
    });
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw StateError('چوونەژوورەوە پێویستە.');

      final raw = _renmaChatRows(await _client
          .from('renma_chat_clinic_conversations')
          .select('id, doctor_id, pharmacist_profile_id, created_at')
          .order('created_at', ascending: false)
          .limit(100));

      final doctorIds = raw.map((r) => (r['doctor_id'] ?? '').toString())
          .where((id) => id.isNotEmpty).toSet().toList();
      final pharmacyIds = raw.map((r) => (r['pharmacist_profile_id'] ?? '').toString())
          .where((id) => id.isNotEmpty).toSet().toList();

      final doctorRows = doctorIds.isEmpty ? <Map<String, dynamic>>[]
          : _renmaChatRows(await _client.from('doctors')
              .select('id, profile_id, name').inFilter('id', doctorIds));
      final pharmacyRows = pharmacyIds.isEmpty ? <Map<String, dynamic>>[]
          : _renmaChatRows(await _client.from('doctors')
              .select('profile_id, name').inFilter('profile_id', pharmacyIds));
      final doctorsById = {
        for (final row in doctorRows) (row['id'] ?? '').toString(): row,
      };
      final pharmaciesByProfile = {
        for (final row in pharmacyRows) (row['profile_id'] ?? '').toString(): row,
      };

      final conversations = <_RenmaClinicConversation>[];
      for (final row in raw) {
        final id = (row['id'] ?? '').toString();
        final doctorId = (row['doctor_id'] ?? '').toString();
        final pharmacyId = (row['pharmacist_profile_id'] ?? '').toString();
        if (id.isEmpty || doctorId.isEmpty || pharmacyId.isEmpty) continue;
        final doctor = doctorsById[doctorId];
        final pharmacy = pharmaciesByProfile[pharmacyId];
        conversations.add(_RenmaClinicConversation(
          id: id,
          doctorProfileId: (doctor?['profile_id'] ?? '').toString(),
          pharmacistProfileId: pharmacyId,
          doctorName: (doctor?['name'] ?? 'پزیشک').toString(),
          pharmacyName: (pharmacy?['name'] ?? 'دەرمانخانە').toString(),
        ));
      }

      // Only the owning doctor opens a brand-new clinic thread from the
      // list of approved pharmacies. Secretaries and pharmacies see active
      // work threads as soon as one has been opened by the practice.
      final ownDoctorRows = _renmaChatRows(await _client.from('doctors')
          .select('profile_id, name, specialty, specialty2')
          .eq('profile_id', userId).limit(1));
      String? doctorProfileId;
      var doctorName = 'پزیشک';
      var approved = <_RenmaApprovedClinicPharmacy>[];
      String? approvalsError;
      if (ownDoctorRows.isNotEmpty) {
        final own = ownDoctorRows.first;
        final specialty = (own['specialty'] ?? '').toString().trim();
        final specialty2 = (own['specialty2'] ?? '').toString().trim();
        if (specialty != 'دەرمانساز' && specialty2 != 'دەرمانساز') {
          doctorProfileId = userId;
          doctorName = (own['name'] ?? 'پزیشک').toString();
          try {
            final approvalRows = _renmaChatRows(await _client.rpc(
              'renma_chat_list_doctor_pharmacy_approvals',
              params: {'p_doctor_profile': userId},
            ));
            approved = approvalRows.map((r) => _RenmaApprovedClinicPharmacy(
              id: (r['pharmacist_profile_id'] ?? '').toString(),
              name: (r['display_name'] ?? 'دەرمانخانە').toString(),
            )).where((p) => p.id.isNotEmpty).toList();
          } catch (error) {
            approvalsError = 'لیستی دەرمانخانە پەسەندکراوەکان نەخوێندرایەوە: $error';
          }
        }
      }
      if (!mounted || request != _clinicLoadVersion) return;
      setState(() {
        _clinicConversations = conversations;
        _approvedClinicPharmacies = approved;
        _clinicDoctorProfileId = doctorProfileId;
        _clinicDoctorName = doctorName;
        _clinicApprovalsError = approvalsError;
        _clinicLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _clinicLoadVersion) return;
      setState(() {
        _clinicError = 'نەتوانرا چاتەکانی کلینیک بخوێندرێنەوە: $error';
        _clinicLoading = false;
      });
    }
  }

  void _selectChatTab(int tab) {
    if (_tab != tab) setState(() => _tab = tab);
    if (tab == 2) _refreshClinic();
  }

  Future<void> _openClinicThread(_RenmaClinicConversation conversation) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _RenmaClinicThreadScreen(conversation: conversation),
      ),
    );
    if (mounted) await _refreshClinic();
  }

  Future<void> _startApprovedClinic(_RenmaApprovedClinicPharmacy pharmacy) async {
    final doctor = _clinicDoctorProfileId;
    if (doctor == null || _openingClinicPharmacyId != null) return;
    setState(() => _openingClinicPharmacyId = pharmacy.id);
    try {
      // The RPC checks doctor ownership and active pharmacy approval on server.
      final result = await _client.rpc('renma_chat_clinic_open', params: {
        'p_doctor_profile': doctor,
        'p_pharmacist_profile': pharmacy.id,
      });
      final id = result?.toString() ?? '';
      if (id.isEmpty) throw StateError('چاتی هاوبەش نەکرایەوە.');
      if (!mounted) return;
      setState(() => _openingClinicPharmacyId = null);
      await _openClinicThread(_RenmaClinicConversation(
        id: id,
        doctorProfileId: doctor,
        pharmacistProfileId: pharmacy.id,
        doctorName: _clinicDoctorName,
        pharmacyName: pharmacy.name,
      ));
    } catch (error) {
      _notice('کردنەوەی چاتی کلینیک سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _openingClinicPharmacyId = null);
    }
  }

  Widget _clinicContent() {
    if (_clinicLoading) {
      return const Padding(padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()));
    }
    if (_clinicError != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_clinicError!, style: const TextStyle(color: Colors.red)),
        TextButton.icon(onPressed: _refreshClinic,
            icon: const Icon(Icons.refresh), label: const Text('دووبارە هەوڵبدە')),
      ]);
    }
    final openIds = _clinicConversations
        .where((c) => c.doctorProfileId == _clinicDoctorProfileId)
        .map((c) => c.pharmacistProfileId).toSet();
    final unopened = _approvedClinicPharmacies
        .where((p) => !openIds.contains(p.id)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('چاتی کاری هاوبەشی کلینیک',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('ئەم چاتانە کارییە و بۆ پزیشک، سکرتێرە چالاکەکان '
          'و دەرمانخانەی پەسەندکراو بینراون. چاتی تایبەتی جیاوازە.',
          style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 12),
      if (_clinicConversations.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('هێشتا هیچ چاتی کاری هاوبەش نەکراوەتەوە.')),
      ..._clinicConversations.map((c) => Card(
        color: Colors.white,
        elevation: 0,
        child: ListTile(
          leading: const CircleAvatar(
              backgroundColor: Color(0xFFDFF4EC),
              child: Icon(Icons.groups, color: _chatGreen)),
          title: Text(c.pharmacyName,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('کلینیک: ${c.doctorName}  •  گفتوگۆی کاری'),
          trailing: const Icon(Icons.chevron_left, color: _chatGreen),
          onTap: () => _openClinicThread(c),
        ),
      )),
      if (_clinicDoctorProfileId != null) ...[
        const SizedBox(height: 12),
        const Text('دەرمانخانە پەسەندکراوەکان بۆ دەستپێکردنی چات',
            style: TextStyle(fontWeight: FontWeight.bold)),
        if (_clinicApprovalsError != null)
          Text(_clinicApprovalsError!,
              style: const TextStyle(color: Colors.red)),
        if (_clinicApprovalsError == null && unopened.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('هیچ دەرمانخانەیەکی نوێ بۆ کردنەوەی چات نییە.')),
        ...unopened.map((p) => Card(
          color: Colors.white,
          elevation: 0,
          child: ListTile(
            leading: const Icon(Icons.local_pharmacy, color: _chatGreen),
            title: Text(p.name),
            subtitle: const Text('پەسەندکراوە لەلایەن پزیشکەوە'),
            trailing: TextButton(
              onPressed: _openingClinicPharmacyId == null
                  ? () => _startApprovedClinic(p) : null,
              child: _openingClinicPharmacyId == p.id
                  ? const SizedBox(height: 17, width: 17,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('کردنەوەی چات'),
            ),
          ),
        )),
      ],
      const SizedBox(height: 12),
      const Text('چاتی کاری: دەق، وێنە، دەنگ، PDF و نیشانەی بەپەلە.',
          style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]);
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
          child: Icon(person.isSecretary ? Icons.support_agent : (person.isPharmacist ? Icons.local_pharmacy : Icons.medical_services),
              color: _chatGreen),
        ),
        title: Text(person.name,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(person.isSecretary ? 'سکرتێر' : (person.isPharmacist ? 'دەرمانساز' : 'دکتۆر')),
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
            IconButton(
              onPressed: _tab == 2
                  ? (_clinicLoading ? null : _refreshClinic)
                  : (_loading ? null : _refresh),
              tooltip: 'نوێکردنەوە',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_tab != 2) ...[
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
              ],
              const SizedBox(height: 18),
              Wrap(spacing: 9, children: [
                ChoiceChip(label: Text('کۆنتاکتەکان (${_saved.length})'),
                    selected: _tab == 0, onSelected: (_) => _selectChatTab(0)),
                ChoiceChip(label: Text('داواکارییەکانی چات (${_requests.length})'),
                    selected: _tab == 1, onSelected: (_) => _selectChatTab(1)),
                ChoiceChip(label: const Text('چاتی کلینیک'),
                    selected: _tab == 2, onSelected: (_) => _selectChatTab(2)),
              ]),
              const SizedBox(height: 8),
              if (_tab == 2)
                _clinicContent()
              else if (_loading)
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
              if (_tab != 2)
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
  const _RenmaThreadScreen({required _RenmaPerson person})
      : person = person, clinic = null;
  const _RenmaThreadScreen.clinic({required _RenmaClinicConversation conversation})
      : clinic = conversation, person = null;
  final _RenmaPerson? person;
  final _RenmaClinicConversation? clinic;

  @override
  State<_RenmaThreadScreen> createState() => _RenmaThreadScreenState();
}

class _RenmaThreadScreenState extends State<_RenmaThreadScreen> {
  final _client = Supabase.instance.client;
  final _entry = TextEditingController();
  bool _urgent = false;
  bool _picking = false;
  bool _openingPdf = false;
  bool get _isClinic => widget.clinic != null;
  String get _messageTable => _isClinic
      ? 'renma_chat_clinic_messages' : 'renma_chat_messages';
  String get _photoKind => _isClinic ? 'image' : 'photo';
  String _mediaPath(String id, String user, String name) =>
      '${_isClinic ? 'clinic/' : ''}$id/$user/$name';
  bool get _composeLocked => !_sameUser || _busy || _sending || _picking || _startingVoice ||
      _recording || _finishingVoice || _voiceDraft != null;
  String _senderLabel(String id) {
    if (id == _client.auth.currentUser?.id) return 'تۆ';
    if (id == widget.clinic?.doctorProfileId) return 'پزیشک';
    if (id == widget.clinic?.pharmacistProfileId) return 'دەرمانخانە';
    return 'ئەندامی کلینیک';
  }

  final Map<String, Future<Uint8List>> _imageCache = {};
  // Voice recordings use PCM streams converted to WAV, so the same private
  // storage format works on Edge/Chrome, Android and iOS without platform IO.
  static const int _voiceSampleRate = 24000;
  static const int _voiceMaxSeconds = 45;
  static const int _voiceMaxBytes = 10 * 1024 * 1024;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  final RenmaVoicePlayer _voicePlayer = RenmaVoicePlayer();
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
  String? _preparedVoice;
  String? _voiceStatus = kIsWeb ? 'VOICE V3: Ready' : null;
  RealtimeChannel? _channel;
  String? _conversationId;
  int _loadVersion = 0;
  String? _sessionUser;
  StreamSubscription<AuthState>? _authSubscription;
  bool get _sameUser => _sessionUser != null && _client.auth.currentUser?.id == _sessionUser;
  List<Map<String, dynamic>> _messages = const [];
  bool _busy = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sessionUser = _client.auth.currentUser?.id;
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      if (mounted && !_sameUser) {
        _voiceTimer?.cancel();
        unawaited(_voiceRecorder.cancel().catchError((Object _) {}));
        unawaited(_voicePlayer.stop().catchError((Object _) {}));
        setState(() {
          _messages = const []; _imageCache.clear(); _voiceDraft = null;
          _preparedVoice = null; _playingVoice = null; _voiceStatus = null;
          _conversationId = null; _voicePcm = null; _entry.clear();
          _error = 'هەژمارەکەت گۆڕا؛ چات دووبارە بکەرەوە.';
        });
        Navigator.of(context).maybePop();
      }
    });
    _playCompletedSub = _voicePlayer.onPlayerComplete.listen((_) {
      if (mounted && _sameUser) setState(() {
        _playingVoice = null;
        _preparedVoice = null;
        _voiceStatus = 'VOICE V3: Playback ended — ${_voicePlayer.diagnostics}';
      });
    }, onError: (Object error) {
      if (!mounted || !_sameUser) return;
      setState(() {
        _playingVoice = null; _preparedVoice = null;
        _voiceStatus = 'VOICE V3: Browser error: $error';
      });
      _notice('نەتوانرا گوێ لە دەنگەکە بگیرێت: $error');
    });
    _initialize();
  }

  @override
  void dispose() {
    ++_loadVersion;
    _authSubscription?.cancel();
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
      final String id;
      if (_isClinic) {
        id = widget.clinic!.id;
        final allowed = await _client.rpc('renma_chat_clinic_can_access',
            params: {'p_conversation_id': id});
        if (allowed != true) throw StateError('مۆڵەتی چات نییە.');
      } else {
        final result = await _client.rpc('renma_chat_open_conversation',
            params: {'p_target': widget.person!.id});
        id = result?.toString() ?? '';
      }
      if (id.isEmpty) throw StateError('نەتوانرا گفتوگۆ بکرێتەوە.');
      if (!mounted || !_sameUser) return;
      _conversationId = id;
      await _loadMessages();
      if (!mounted || !_sameUser) return;
      _channel = _client.channel('renma-${_isClinic ? 'clinic' : 'chat'}-$id')
        ..onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: _messageTable,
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
    if (id == null || !_sameUser) return;
    final version = ++_loadVersion;
    try {
      final response = await _client
          .from(_messageTable)
          .select('id, sender_profile_id, kind, body, storage_path, created_at, is_urgent')
          .eq('conversation_id', id)
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted || !_sameUser || _conversationId != id || version != _loadVersion) return;
      setState(() { _messages = List<Map<String, dynamic>>.from(response); _error = null; });
    } catch (error) {
      _notice('نەتوانرا پەیامەکان بخوێندرێنەوە: $error');
    }
  }

  Future<void> _sendText() async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    final body = _entry.text.trim();
    if (_composeLocked || id == null || myId == null || body.isEmpty) return;
    if (body.length > 4000) {
      _notice('نامەکە نابێت زیاتر لە ٤٠٠٠ پیت بێت.');
      return;
    }
    setState(() => _sending = true);
    try {
      await _client.from(_messageTable).insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': 'text',
        'body': body,
        'is_urgent': _urgent,
      });
      if (!mounted) return;
      if (_entry.text.trim() == body) _entry.clear();
      setState(() => _urgent = false);
      await _loadMessages();
    } catch (error) {
      _notice('نامەکە نەنێردرا: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _takePhoto() async {
    if (_composeLocked || _conversationId == null) return;
    setState(() => _picking = true);
    try {
      final photo = await Navigator.of(context).push<RenmaChatPhoto>(
        MaterialPageRoute(builder: (_) => const RenmaChatCameraPage()),
      );
      if (photo == null || !mounted) return;
      final kind = _detectPhoto(photo.bytes);
      if (kind == null) throw StateError('فۆرماتی وێنە نادروستە.');
      await _sendPhoto(photo.bytes, kind.$1, kind.$2);
    } catch (error) {
      _notice('کامێرا سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _choosePhoto() async {
    if (_composeLocked || _conversationId == null) return;
    setState(() => _picking = true);
    try {
      final chosen = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: true,
        allowMultiple: false,
      );
      if (!mounted || chosen == null || chosen.files.isEmpty) return;
      final bytes = chosen.files.single.bytes;
      if (bytes == null) throw StateError('نەتوانرا فایلی وێنە بخوێندرێتەوە.');
      final kind = _detectPhoto(bytes);
      if (kind == null) throw StateError('تەنها JPG، PNG یان WebP پشتگیری دەکرێت.');
      await _sendPhoto(bytes, kind.$1, kind.$2);
    } catch (error) {
      _notice('وێنەکە هەڵنەبژێردرا: $error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _choosePdf() async {
    if (_composeLocked || _conversationId == null) return;
    setState(() => _picking = true);
    try {
      final chosen = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: const ['pdf'],
        withData: true, allowMultiple: false,
      );
      if (!mounted || chosen == null || chosen.files.isEmpty) return;
      final file = chosen.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.length < 5 ||
          bytes.length > 10 * 1024 * 1024 ||
          String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        throw StateError('تەنها PDF ـی دروست تا ١٠ مێگابایت.');
      }
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
        AlertDialog(title: const Text('ناردنی PDF'), content: Text(file.name),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('هەڵوەشاندنەوە')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ناردن'))]));
      if (confirmed != true || !mounted) return;
      await _sendMedia(bytes, 'pdf', 'application/pdf', 'pdf');
    } catch (error) {
      _notice('PDF نەنێردرا: $error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _openPdf(String path) async {
    if (!_sameUser || _openingPdf || path.isEmpty) return;
    setState(() => _openingPdf = true);
    try {
      final link = await _client.storage.from('renma-chat-media')
          .createSignedUrl(path, 60);
      if (!mounted || !_sameUser) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('کردنەوەی PDF'),
        content: const Text('بەستەرەکە بۆ ٦٠ چرکە کارایە. هاوبەشی مەکە.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx),
          child: const Text('داخستن')),
          FilledButton(onPressed: () async {
            try {
              if (!_sameUser) return;
              final ok = await launchUrl(Uri.parse(link),
                  mode: LaunchMode.platformDefault, webOnlyWindowName: '_blank');
              if (!ok) _notice('PDF نەکرایەوە؛ دووبارە هەوڵبدە.');
              if (ctx.mounted) Navigator.pop(ctx);
            } catch (_) { _notice('PDF نەکرایەوە؛ دووبارە هەوڵبدە.'); }
          }, child: const Text('کردنەوە'))],
      ));
    } catch (error) {
      _notice('نەتوانرا PDF بکرێتەوە: $error');
    } finally {
      if (mounted) setState(() => _openingPdf = false);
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

  Future<void> _sendPhoto(Uint8List bytes, String extension, String mime) =>
      _sendMedia(bytes, extension, mime, _photoKind);

  Future<void> _sendMedia(Uint8List bytes, String extension, String mime, String kind) async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    if (!_sameUser || _sending || id == null || myId == null) return;
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      _notice('قەبارەی فایل نابێت زیاتر لە ١٠ مێگابایت بێت.');
      return;
    }
    setState(() => _sending = true);
    final path = _mediaPath(id, myId, '${kind}_${DateTime.now().microsecondsSinceEpoch}.$extension');
    try {
      await _client.storage.from('renma-chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      if (!_sameUser) return;
      // Only write the message AFTER the private upload succeeded.
      await _client.from(_messageTable).insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': kind,
        'storage_path': path,
        'is_urgent': _urgent,
      });
      if (!mounted) return;
      setState(() => _urgent = false);
      await _loadMessages();
    } catch (error) {
      // The SQL migration intentionally disallows direct client-side deletion;
      // if the DB insert failed after upload, a private orphan can remain.
      // A future trusted server cleanup job can remove such orphans.
      _notice('ناردنی فایل سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }


  // A microphone action NEVER uploads anything on its own. The user can
  // preview or delete the WAV draft and must explicitly press send.
  Future<void> _startVoice() async {
    if (_composeLocked || _playBusy || _conversationId == null) return;
    setState(() => _startingVoice = true);
    try {
      await _voicePlayer.stop();
      if (!mounted) return;
      setState(() { _playingVoice = null; _preparedVoice = null; _voiceStatus = null; });
      final granted = await _voiceRecorder.hasPermission();
      if (!mounted || !_sameUser) return;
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
      if (!mounted || !_sameUser) {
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
      if (saveDraft && !_voiceOverflow && _sameUser) {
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
    if (!_sameUser || _playBusy || _recording || _startingVoice || _finishingVoice || _sending) return;
    if (_playingVoice == path) {
      await _voicePlayer.stop();
      if (mounted && _sameUser) setState(() {
        _playingVoice = null; _preparedVoice = null;
        _voiceStatus = 'VOICE V3: Stopped';
      });
      return;
    }
    // On web the second tap is a fresh user gesture. No download or await
    // is allowed before calling the actual browser playback function.
    final ready = kIsWeb && _preparedVoice == path;
    setState(() {
      _playBusy = true;
      _voiceStatus = ready ? 'VOICE V3: Starting playback' : 'VOICE V3: Loading WAV';
      if (!ready) { _preparedVoice = null; _playingVoice = null; }
      if (ready) _playingVoice = path;
    });
    try {
      if (ready) {
        await _voicePlayer.playPrepared();
      } else {
        await _voicePlayer.stop();
        final Uint8List bytes;
        if (path == '__local_draft__') {
          final draft = _voiceDraft;
          if (draft == null) throw StateError('No voice draft.');
          bytes = draft;
        } else {
          bytes = await _client.storage.from('renma-chat-media').download(path);
        }
        if (bytes.length < 44 || bytes.length > _voiceMaxBytes) {
          throw StateError('Invalid WAV size.');
        }
        if (!mounted || !_sameUser) return;
        if (kIsWeb) {
          await _voicePlayer.prepareWav(bytes);
          if (!mounted || !_sameUser) { await _voicePlayer.stop(); return; }
          setState(() {
            _preparedVoice = path;
            _voiceStatus = 'VOICE V3: WAV ready — ${_voicePlayer.diagnostics}. Play دووبارە دابگرە.';
          });
          return;
        }
        setState(() => _playingVoice = path);
        await _voicePlayer.playWav(bytes);
      }
      if (!mounted || !_sameUser) { await _voicePlayer.stop(); return; }
      if (_playingVoice == path) setState(() => _voiceStatus = 'VOICE V3: Playing — ${_voicePlayer.diagnostics}');
    } catch (error) {
      try { await _voicePlayer.stop(); } catch (_) {}
      if (mounted && _sameUser) setState(() {
        _playingVoice = null; _preparedVoice = null;
        _voiceStatus = 'VOICE V3: Error: $error';
      });
      _notice('نەتوانرا گوێ لە دەنگەکە بگیرێت: $error');
    } finally {
      if (mounted) setState(() => _playBusy = false);
    }
  }

  Future<void> _sendVoice() async {
    final id = _conversationId;
    final myId = _client.auth.currentUser?.id;
    final bytes = _voiceDraft;
    if (!_sameUser || _sending || _playBusy || _recording || _finishingVoice || id == null ||
        myId == null || bytes == null) return;
    if (bytes.length <= 44 || bytes.length > _voiceMaxBytes) {
      _notice('فایلی دەنگی نادروستە.');
      return;
    }
    setState(() => _sending = true);
    final path = _mediaPath(id, myId, 'voice_${DateTime.now().microsecondsSinceEpoch}.wav');
    try {
      await _client.storage.from('renma-chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'audio/wav', upsert: false),
      );
      if (!_sameUser) return;
      await _client.from(_messageTable).insert({
        'conversation_id': id,
        'sender_profile_id': myId,
        'kind': 'voice',
        'storage_path': path,
        'is_urgent': _urgent,
      });
      if (!mounted) return;
      setState(() {
        _voiceDraft = null;
        _playingVoice = null;
        _preparedVoice = null;
        _voiceStatus = null;
        _urgent = false;
      });
      try { await _voicePlayer.stop(); } catch (_) {}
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
        _preparedVoice = null;
        _voiceStatus = null;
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
          Expanded(child: Text(_preparedVoice == '__local_draft__' ? 'دەنگ ئامادەیە — Play دووبارە دابگرە' : 'دەنگی ئامادە: $seconds چرکە — پێش ناردن بیبیستە')),
          IconButton(
            tooltip: 'ناردنی پەیامی دەنگی',
            onPressed: _sending || _playBusy ? null : _sendVoice,
            icon: const Icon(Icons.send, color: _chatGreen),
          ),
          IconButton(
            tooltip: 'سڕینەوەی دەنگی ئامادە',
            onPressed: _sending || _playBusy ? null : _discardVoice,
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
    if (kind == 'photo' || kind == 'image') {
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
        Text(_preparedVoice == path && _playingVoice != path ? 'Play دووبارە دابگرە' : 'پەیامی دەنگی'),
      ]);
    }
    if (kind == 'pdf') {
      final path = (message['storage_path'] ?? '').toString();
      return TextButton.icon(onPressed: path.isEmpty || _openingPdf ? null : () => _openPdf(path),
        icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
        label: const Text('کردنەوەی PDF'));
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
          if (_isClinic) Text(_senderLabel((message['sender_profile_id'] ?? '').toString()),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          if (message['is_urgent'] == true)
            const Text('! بەپەلە', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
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
              child: Icon(_isClinic ? Icons.groups : (widget.person!.isSecretary ? Icons.support_agent :
                  (widget.person!.isPharmacist ? Icons.local_pharmacy : Icons.medical_services)),
                color: Colors.white)),
            const SizedBox(width: 9),
            Expanded(child: Text(_isClinic ? '${widget.clinic!.doctorName} | ${widget.clinic!.pharmacyName}' : widget.person!.name,
                overflow: TextOverflow.ellipsis)),
          ]),
          actions: [IconButton(onPressed: _busy ? null : _loadMessages,
            icon: const Icon(Icons.refresh), tooltip: 'نوێکردنەوە')],
        ),
        body: SafeArea(child: Column(children: [
          if (_busy && _sameUser) const LinearProgressIndicator(color: _chatGreen),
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
          if (_voiceStatus != null && _sameUser)
            Container(
              width: double.infinity,
              color: const Color(0xFFE6F6EE),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(_voiceStatus!, textDirection: TextDirection.ltr),
            ),
          if (_conversationId != null && (_recording || _voiceDraft != null || _finishingVoice))
            _voiceComposer(),
          if (_conversationId != null)
            Container(color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  IconButton(tooltip: 'کامێرا', onPressed: _composeLocked ? null : _takePhoto,
                    icon: const Icon(Icons.photo_camera, color: _chatGreen)),
                  IconButton(tooltip: 'وێنە لە گەلەری', onPressed: _composeLocked ? null : _choosePhoto,
                    icon: const Icon(Icons.photo_library, color: _chatGreen)),
                  IconButton(tooltip: 'PDF', onPressed: _composeLocked ? null : _choosePdf,
                    icon: const Icon(Icons.picture_as_pdf, color: _chatGreen)),
                  IconButton(tooltip: 'تۆمارکردنی دەنگ', onPressed: _composeLocked || _playBusy ? null : _startVoice,
                    icon: _startingVoice ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.mic, color: _chatGreen)),
                  FilterChip(label: const Text('بەپەلە'), selected: _urgent,
                    onSelected: _sending || _picking ? null : (v) => setState(() => _urgent = v)),
                ]),
                Row(children: [
                  Expanded(child: TextField(controller: _entry, minLines: 1, maxLines: 4,
                    maxLength: 4000, enabled: !_composeLocked,
                    decoration: const InputDecoration(hintText: 'نامە بنووسە...',
                      border: OutlineInputBorder(), counterText: ''))),
                  IconButton(tooltip: 'ناردن', onPressed: _composeLocked ? null : _sendText,
                    icon: _sending ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send, color: _chatGreen)),
                ]),
              ]),
            ),
        ])),
      ),
    );
  }
}

// Clinic wrapper keeps the original route and reuses the same composer.
class _RenmaClinicThreadScreen extends StatelessWidget {
  const _RenmaClinicThreadScreen({required this.conversation});
  final _RenmaClinicConversation conversation;
  @override
  Widget build(BuildContext context) => _RenmaThreadScreen.clinic(conversation: conversation);
}
