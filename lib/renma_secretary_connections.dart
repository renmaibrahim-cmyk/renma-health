import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ADDITIVE RENMA HEALTH UI: secretary codes, requests and doctor consent.
// All account matching, approvals and data-access decisions run in Supabase.
// Codes are identifiers, NOT login credentials or proof of permission.

const _renmaBlue = Color(0xFF0077B6);
const _renmaNavy = Color(0xFF023E8A);

String _read(Map<String, dynamic> data, String key) =>
    (data[key] ?? '').toString().trim();

List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is! List) throw StateError('وەڵامی داتابەیس نادروستە.');
  return response.map((item) => Map<String, dynamic>.from(item as Map)).toList();
}

Future<bool> _confirmSecretary(BuildContext context, Map<String, dynamic> s) async {
  return await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Row(children: [
          Icon(Icons.privacy_tip_outlined, color: Colors.deepOrange),
          SizedBox(width: 8),
          Expanded(child: Text('ئاگاداری پێش پەسەندکردن')),
        ]),
        content: SizedBox(
          width: 425,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ناوی تەواو: ${_read(s, 'secretary_name')}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              SelectableText('کۆدی سکرتێر: ${_read(s, 'secretary_code')}'),
              const SizedBox(height: 8),
              Text('شوێن (زانیاریی تۆمارکراو لەلایەن سکرتێر): ${_read(s, 'secretary_location').isEmpty ? 'دیاری نەکراوە' : _read(s, 'secretary_location')}'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF6BA74)),
                ),
                child: const Text(
                  'ئایا ئەم سکرتێرە پەسەند دەکەیت؟ دوای پەسەندکردن، '
                  'زانیاری نۆرەکان و ناو و ژمارەی نەخۆشەکانی تۆ '
                  'لە پانێڵی ئەم سکرتێرە دەردەکەون. '
                  'هەر کاتێک بتەوێت دەتوانیت دەستڕاگەیشتنەکە ناچالاک بکەیت.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('پاشگەزبوونەوە')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('بەڵێ، پەسەند دەکەم'),
          ),
        ],
      ),
    ),
  ) ?? false;
}

void _notice(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message), backgroundColor: error ? Colors.red.shade700 : _renmaNavy,
  ));
}

// Secretary account: displays permanent code and sends a pending request
// by the doctor's existing provider_code. No approval happens here.
class RenmaSecretaryConnectionsPanel extends StatefulWidget {
  const RenmaSecretaryConnectionsPanel({super.key, this.onConnectionsChanged});
  final VoidCallback? onConnectionsChanged;

  @override
  State<RenmaSecretaryConnectionsPanel> createState() =>
      _RenmaSecretaryConnectionsPanelState();
}

class _RenmaSecretaryConnectionsPanelState
    extends State<RenmaSecretaryConnectionsPanel> {
  final _location = TextEditingController();
  final _doctorCode = TextEditingController();
  Map<String, dynamic>? _identity;
  List<Map<String, dynamic>> _requests = [];
  bool _busy = false;
  String? _error;
  Timer? _poll;
  String _previousApprovals = '';
  bool _hasRequestBaseline = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_busy) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _location.dispose();
    _doctorCode.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted || _busy) return;
    if (!silent) setState(() => _busy = true);
    try {
      final client = Supabase.instance.client;
      final identity = Map<String, dynamic>.from(
        await client.rpc('renma_secretary_my_code') as Map);
      final requests = _rows(await client.rpc('renma_secretary_my_requests'));
      if (!mounted) return;
      final approved = requests.where((r) => _read(r, 'status') == 'approved')
        .map((r) => _read(r, 'doctor_code')).toList()..sort();
      final approvedKey = approved.join('|');
      final changed = _hasRequestBaseline && approvedKey != _previousApprovals;
      _previousApprovals = approvedKey;
      _hasRequestBaseline = true;
      if (_identity == null || _location.text.isEmpty) {
        _location.text = _read(identity, 'location');
      }
      setState(() {
        _identity = identity;
        _requests = requests;
        _error = null;
      });
      if (changed) widget.onConnectionsChanged?.call();
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    } finally {
      if (mounted && !silent) setState(() => _busy = false);
    }
  }

  Future<void> _saveLocation() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('renma_secretary_save_location',
        params: {'p_location': _location.text.trim()});
      if (!mounted) return;
      _notice(context, 'شوێنی سکرتێر پاشەکەوت کرا.');
    } catch (e) {
      if (mounted) _notice(context, 'شوێن پاشەکەوت نەکرا: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _sendRequest() async {
    final code = _doctorCode.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final result = Map<String, dynamic>.from(
        await Supabase.instance.client.rpc('renma_secretary_request_doctor',
          params: {'p_doctor_code': code}) as Map);
      if (!mounted) return;
      _notice(context, _read(result, 'status') == 'approved'
        ? 'پێشتر لەلایەن ئەم پزیشکەوە پەسەند کراویت.'
        : 'داواکاری بۆ ${_read(result, 'doctor_name')} نێردرا؛ چاوەڕوانی پەسەندی پزیشکە.');
      _doctorCode.clear();
    } catch (e) {
      if (mounted) _notice(context, 'داواکاری نەنێردرا: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Card(
        elevation: 0,
        color: const Color(0xFFE9F4FC),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFBCDDED))),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.badge_outlined, color: _renmaNavy),
              const SizedBox(width: 8),
              const Expanded(child: Text('کۆدی تایبەتی سکرتێر و داواکاری پزیشک',
                style: TextStyle(fontWeight: FontWeight.w800, color: _renmaNavy))),
              IconButton(onPressed: _busy ? null : () => _load(),
                tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh)),
            ]),
            if (_error != null) SelectableText(_error!,
              style: const TextStyle(color: Colors.red)),
            if (_identity == null)
              const Padding(padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()))
            else ...[
              const SizedBox(height: 6),
              Text('ناو: ${_read(_identity!, 'full_name')}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
              Row(children: [
                Expanded(child: SelectableText(_read(_identity!, 'code'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                    color: _renmaNavy))),
                IconButton(tooltip: 'کۆپیکردنی کۆدی سکرتێر',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _read(_identity!, 'code')));
                    if (context.mounted) _notice(context, 'کۆدی سکرتێر کۆپی کرا.');
                  }, icon: const Icon(Icons.copy_rounded)),
              ]),
              TextField(controller: _location,
                maxLength: 120,
                decoration: InputDecoration(
                  isDense: true, labelText: 'شوێنی سکرتێر (شار / ناوچە / سەنتەر)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'پاشەکەوتکردنی شوێن',
                    onPressed: _busy ? null : _saveLocation,
                    icon: const Icon(Icons.save_alt_rounded)),
                )),
              const SizedBox(height: 5),
              Row(children: [
                Expanded(child: TextField(controller: _doctorCode,
                  decoration: const InputDecoration(
                    isDense: true, labelText: 'کۆدی تایبەتی پزیشک',
                    hintText: 'کۆدی پزیشک بنووسە', border: OutlineInputBorder(),
                  ))),
                const SizedBox(width: 8),
                FilledButton.icon(onPressed: _busy ? null : _sendRequest,
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: const Text('ناردن')),
              ]),
              const SizedBox(height: 6),
              const Text('تەنها دوای پەسەندکردنی پزیشک، نۆرەکان دەردەکەون.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
              if (_requests.isNotEmpty) ...[
                const Divider(),
                for (final req in _requests.take(6))
                  Padding(padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Expanded(child: Text(_read(req, 'doctor_name'),
                        overflow: TextOverflow.ellipsis)),
                      Text(_read(req, 'status') == 'approved' ? '✓ پەسەندکراو'
                        : _read(req, 'status') == 'rejected' ? 'ڕەتکراوە'
                        : _read(req, 'status') == 'inactive' ? 'ناچالاک کراوە'
                        : 'چاوەڕوانی پزیشک',
                        style: TextStyle(fontWeight: FontWeight.bold,
                          color: _read(req, 'status') == 'approved'
                            ? Colors.green.shade700 : Colors.orange.shade900)),
                    ])),
              ],
            ],
          ]),
        ),
      ),
    );
  }
}

// Doctor portal: prominent in-app notifications near the top of the page.
// Polling makes pending requests appear while the doctor keeps the app open.
class RenmaDoctorSecretaryRequestsBanner extends StatefulWidget {
  const RenmaDoctorSecretaryRequestsBanner({super.key});

  @override
  State<RenmaDoctorSecretaryRequestsBanner> createState() =>
      _RenmaDoctorSecretaryRequestsBannerState();
}

class _RenmaDoctorSecretaryRequestsBannerState
    extends State<RenmaDoctorSecretaryRequestsBanner> {
  List<Map<String, dynamic>> _pending = [];
  String? _error;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 25), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final pending = _rows(await Supabase.instance.client.rpc(
        'renma_doctor_pending_secretary_requests'));
      if (mounted) setState(() { _pending = pending; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally { _busy = false; }
  }

  Future<void> _approve(Map<String, dynamic> request) async {
    if (!await _confirmSecretary(context, request) || !mounted) return;
    try {
      await Supabase.instance.client.rpc('renma_doctor_approve_secretary_code',
        params: {'p_secretary_code': _read(request, 'secretary_code')});
      if (mounted) _notice(context, 'سکرتێر پەسەند کرا و دەتوانێت نۆرەکان ببینێت.');
      await _refresh();
    } catch (e) {
      if (mounted) _notice(context, 'پەسەندکردن سەرکەوتوو نەبوو: $e', error: true);
    }
  }

  Future<void> _reject(Map<String, dynamic> request) async {
    try {
      await Supabase.instance.client.rpc('renma_doctor_reject_secretary_request',
        params: {'p_request_id': _read(request, 'request_id')});
      await _refresh();
    } catch (e) {
      if (mounted) _notice(context, 'ڕەتکردنەوە سەرکەوتوو نەبوو: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isEmpty && _error == null) return const SizedBox.shrink();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E6),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFF6BD79), width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.notifications_active_rounded, color: Color(0xFFB45309)),
            const SizedBox(width: 8),
            Expanded(child: Text('ئاگاداری: ${_pending.length} داواکاری سکرتێر',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900,
                color: Color(0xFF9A3412)))),
            IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          ]),
          if (_error != null) SelectableText('کێشەی ئاگاداری: $_error'),
          for (final request in _pending) ...[
            const Divider(),
            Wrap(spacing: 12, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center,
              children: [
              Text('👤 ${_read(request, 'secretary_name')}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('کۆد: ${_read(request, 'secretary_code')}'),
              Text('شوێن: ${_read(request, 'secretary_location')}'),
            ]),
            const SizedBox(height: 7),
            Wrap(spacing: 8, children: [
              FilledButton.icon(onPressed: () => _approve(request),
                icon: const Icon(Icons.check_circle_outline, size: 17),
                label: const Text('پەسەندکردن')),
              OutlinedButton(onPressed: () => _reject(request),
                child: const Text('ڕەتکردنەوە')),
            ]),
          ],
        ]),
      ),
    );
  }
}

// Doctor code entry and approved secretary administration. The original
// doctor management implementation remains untouched in its source file;
// the toolbar button can open this code-oriented dialog instead.
class RenmaDoctorSecretaryCodesDialog extends StatefulWidget {
  const RenmaDoctorSecretaryCodesDialog({super.key, required this.doctorCode});
  final String doctorCode;

  @override
  State<RenmaDoctorSecretaryCodesDialog> createState() =>
      _RenmaDoctorSecretaryCodesDialogState();
}

class _RenmaDoctorSecretaryCodesDialogState
    extends State<RenmaDoctorSecretaryCodesDialog> {
  final _code = TextEditingController();
  Map<String, dynamic>? _preview;
  List<Map<String, dynamic>> _linked = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() { super.initState(); _loadLinked(); }
  @override
  void dispose() { _code.dispose(); super.dispose(); }

  Future<void> _loadLinked() async {
    try {
      final items = _rows(await Supabase.instance.client.rpc(
        'renma_doctor_connected_secretaries'));
      if (mounted) setState(() => _linked = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _lookup() async {
    if (_code.text.trim().isEmpty || _busy) return;
    setState(() { _busy = true; _error = null; _preview = null; });
    try {
      final result = await Supabase.instance.client.rpc(
        'renma_doctor_find_secretary_code',
        params: {'p_secretary_code': _code.text.trim()});
      if (!mounted) return;
      if (result == null) throw StateError('سکرتێر بەم کۆدە نەدۆزرایەوە.');
      setState(() => _preview = Map<String, dynamic>.from(result as Map));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final candidate = _preview;
    if (candidate == null || _busy) return;
    if (!await _confirmSecretary(context, candidate) || !mounted) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('renma_doctor_approve_secretary_code',
        params: {'p_secretary_code': _read(candidate, 'secretary_code')});
      if (!mounted) return;
      setState(() { _preview = null; _code.clear(); });
      _notice(context, 'سکرتێر بە سەرکەوتوویی پەسەند کرا.');
      await _loadLinked();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _toggle(Map<String, dynamic> secretary, bool active) async {
    // Re-enabling an existing secretary also shares appointment data,
    // so the doctor must explicitly confirm it again.
    if (active) {
      final confirmDetails = <String, dynamic>{
        'secretary_name': _read(secretary, 'secretary_name'),
        'secretary_code': _read(secretary, 'secretary_code'),
        'secretary_location': _read(secretary, 'secretary_location'),
      };
      if (!await _confirmSecretary(context, confirmDetails) || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final changed = await Supabase.instance.client.rpc(
        'renma_doctor_set_secretary_active', params: {
          'p_secretary_profile_id': _read(secretary, 'secretary_profile_id'),
          'p_active': active,
        });
      if (changed != true) throw StateError('پەیوەندییەکە نەدۆزرایەوە.');
      await _loadLinked();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally { if (mounted) setState(() => _busy = false); }
  }

  // Fully revoke this doctor's connection only. Never deletes account or appointments.
  Future<void> _removeSecretary(Map<String, dynamic> secretary) async {
    if (_busy) return;
    final name = _read(secretary, 'secretary_name');
    final code = _read(secretary, 'secretary_code');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('لابردنی پەیوەندیی سکرتێر'),
          content: Text(
            'دەتەوێت پەیوەندیی سکرتێر «$name» ($code) بە تەواوی لاببەیت؟\n\n'
            'پەسەندکردنی پێشوو هەڵدەوەشێتەوە و ناوەکە لە لیستی '
            'سکرتێرە پەیوەستکراوەکانی تۆ نامێنێت. '
            'بۆ پەیوەستکردنەوە، پەسەندی نوێی تۆ پێویستە.\n\n'
            'هەژماری سکرتێر، پەیوەندییەکانی بە پزیشکانی تر و نۆرەکانی نەخۆش ناسڕدرێنەوە.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('پاشگەزبوونەوە'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              child: const Text('بەڵێ، پەیوەندییەکە لاببە'),
            ),
          ],
        ),
      ),
    ) ?? false;
    if (!confirmed || !mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      final removed = await Supabase.instance.client.rpc(
        'renma_doctor_remove_secretary_connection',
        params: {'p_secretary_profile_id': _read(secretary, 'secretary_profile_id')},
      );
      if (removed != true) throw StateError('پەیوەندییەکە لابرا نەبوو.');
      if (!mounted) return;
      _notice(context, 'پەیوەندیی سکرتێر لابرا؛ پەسەندی کۆن چیتر کار ناکات.');
      await _loadLinked();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('بەڕێوەبردنی سکرتێر بە کۆدی تایبەت'),
        content: SizedBox(width: 490,
          child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min, children: [
            Container(padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFEAF3FF),
                borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('کۆدی تایبەتی پزیشک',
                  style: TextStyle(fontWeight: FontWeight.bold)),
                SelectableText(widget.doctorCode.isEmpty
                  ? 'کۆدی پزیشک لە تۆمارەکەدا نییە.' : widget.doctorCode,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                    color: _renmaNavy)),
              ])),
            const SizedBox(height: 12),
            const Text('کۆدی سکرتێر بنووسە؛ ناو و شوێنی دەردەکەون، '
              'پاشان پێش پەسەندکردن ئاگاداری دەبینیت.'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: _code,
                decoration: const InputDecoration(
                  labelText: 'کۆدی سکرتێر (SEC-...)',
                  border: OutlineInputBorder(), isDense: true))),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _busy ? null : _lookup,
                child: const Text('گەڕان')),
            ]),
            if (_preview != null) ...[
              const SizedBox(height: 12),
              Container(padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFE8F7EC),
                  borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ناو: ${_read(_preview!, 'secretary_name')}'),
                  Text('کۆد: ${_read(_preview!, 'secretary_code')}'),
                  Text('شوێن: ${_read(_preview!, 'secretary_location')}'),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _busy ? null : _approve,
                    child: const Text('پەسەندکردن (بە ئاگاداری)')),
                ])),
            ],
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8),
              child: SelectableText(_error!,
                style: const TextStyle(color: Colors.red))),
            const Divider(height: 28),
            const Text('سکرتێرە پەیوەستکراوەکان',
              style: TextStyle(fontWeight: FontWeight.bold, color: _renmaNavy)),
            if (_linked.isEmpty) const Text('هیچ سکرتێرێک تۆمار نەکراوە.'),
            for (final secretary in _linked)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_read(secretary, 'secretary_name')),
                subtitle: Text('${_read(secretary, 'secretary_code').isEmpty ? 'کۆدی دروست نەکراوە' : _read(secretary, 'secretary_code')} · ${_read(secretary, 'secretary_location')}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: secretary['is_active'] == true,
                      onChanged: _busy ? null : (v) => _toggle(secretary, v),
                    ),
                    IconButton(
                      tooltip: 'لابردنی تەواوی پەیوەندی',
                      icon: const Icon(Icons.person_remove_outlined, color: Colors.redAccent),
                      onPressed: _busy ? null : () => _removeSecretary(secretary),
                    ),
                  ],
                ),
              ),
          ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(context),
          child: const Text('داخستن'))],
      ),
    );
  }
}
