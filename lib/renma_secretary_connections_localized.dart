import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';

// Secretary-only localized UI. Original doctor connections module is untouched.
const _renmaNavy = Color(0xFF023E8A);
String _read(Map<String, dynamic> data, String key) =>
    (data[key] ?? '').toString().trim();
List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is! List) throw StateError('Invalid database response.');
  return response.map((item) => Map<String, dynamic>.from(item as Map)).toList();
}
void _notice(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message), backgroundColor: error ? Colors.red.shade700 : _renmaNavy,
  ));
}

// Secretary account: displays permanent code and sends a pending request
// by the doctor's existing provider_code. No approval happens here.
class RenmaSecretaryConnectionsLocalizedPanel extends StatefulWidget {
  const RenmaSecretaryConnectionsLocalizedPanel({super.key, this.onConnectionsChanged});
  final VoidCallback? onConnectionsChanged;

  @override
  State<RenmaSecretaryConnectionsLocalizedPanel> createState() =>
      _RenmaSecretaryConnectionsLocalizedPanelState();
}

class _RenmaSecretaryConnectionsLocalizedPanelState
    extends State<RenmaSecretaryConnectionsLocalizedPanel> {
  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ku:
        return ku;
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
    }
  }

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
      _notice(context, _tr('شوێنی سکرتێر پاشەکەوت کرا.', 'تم حفظ موقع السكرتير.', 'Secretary location saved.'));
    } catch (e) {
      if (mounted) _notice(context, _tr('شوێن پاشەکەوت نەکرا: $e', 'تعذر حفظ الموقع: $e', 'Could not save location: $e'), error: true);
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
        ? _tr('پێشتر لەلایەن ئەم پزیشکەوە پەسەند کراویت.', 'لقد وافق هذا الطبيب عليك مسبقاً.', 'This doctor has already approved you.')
        : _tr('داواکاری بۆ ${_read(result, 'doctor_name')} نێردرا؛ چاوەڕوانی پەسەندی پزیشکە.', 'أُرسل الطلب إلى ${_read(result, 'doctor_name')}؛ بانتظار موافقة الطبيب.', 'Request sent to ${_read(result, 'doctor_name')}; awaiting doctor approval.'));
      _doctorCode.clear();
    } catch (e) {
      if (mounted) _notice(context, _tr('داواکاری نەنێردرا: $e', 'تعذر إرسال الطلب: $e', 'Could not send request: $e'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    return Directionality(
      textDirection: languageController.textDirection,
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
              Expanded(child: Text(_tr('کۆدی تایبەتی سکرتێر و داواکاری پزیشک', 'رمز السكرتير وطلبات الأطباء', 'Secretary code and doctor requests'),
                style: TextStyle(fontWeight: FontWeight.w800, color: _renmaNavy))),
              IconButton(onPressed: _busy ? null : () => _load(),
                tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'), icon: const Icon(Icons.refresh)),
            ]),
            if (_error != null) SelectableText(_error!,
              style: const TextStyle(color: Colors.red)),
            if (_identity == null)
              const Padding(padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()))
            else ...[
              const SizedBox(height: 6),
              Text(_tr('ناو: ${_read(_identity!, 'full_name')}', 'الاسم: ${_read(_identity!, 'full_name')}', 'Name: ${_read(_identity!, 'full_name')}'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
              Row(children: [
                Expanded(child: SelectableText(_read(_identity!, 'code'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                    color: _renmaNavy))),
                IconButton(tooltip: _tr('کۆپیکردنی کۆدی سکرتێر', 'نسخ رمز السكرتير', 'Copy secretary code'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _read(_identity!, 'code')));
                    if (context.mounted) _notice(context, _tr('کۆدی سکرتێر کۆپی کرا.', 'تم نسخ رمز السكرتير.', 'Secretary code copied.'));
                  }, icon: const Icon(Icons.copy_rounded)),
              ]),
              TextField(controller: _location,
                maxLength: 120,
                decoration: InputDecoration(
                  isDense: true, labelText: _tr('شوێنی سکرتێر (شار / ناوچە / سەنتەر)', 'موقع السكرتير (مدينة / منطقة / مركز)', 'Secretary location (city / area / center)'),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _tr('پاشەکەوتکردنی شوێن', 'حفظ الموقع', 'Save location'),
                    onPressed: _busy ? null : _saveLocation,
                    icon: const Icon(Icons.save_alt_rounded)),
                )),
              const SizedBox(height: 5),
              Row(children: [
                Expanded(child: TextField(controller: _doctorCode,
                  decoration: InputDecoration(
                    isDense: true, labelText: _tr('کۆدی تایبەتی پزیشک', 'رمز الطبيب', 'Doctor code'),
                    hintText: _tr('کۆدی پزیشک بنووسە', 'أدخل رمز الطبيب', 'Enter doctor code'), border: const OutlineInputBorder(),
                  ))),
                const SizedBox(width: 8),
                FilledButton.icon(onPressed: _busy ? null : _sendRequest,
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: Text(_tr('ناردن', 'إرسال', 'Send'))),
              ]),
              const SizedBox(height: 6),
              Text(_tr('تەنها دوای پەسەندکردنی پزیشک، نۆرەکان دەردەکەون.', 'تظهر المواعيد فقط بعد موافقة الطبيب.', 'Appointments are visible only after the doctor approves.'),
                style: TextStyle(fontSize: 12, color: Colors.black54)),
              if (_requests.isNotEmpty) ...[
                const Divider(),
                for (final req in _requests.take(6))
                  Padding(padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Expanded(child: Text(_read(req, 'doctor_name'),
                        overflow: TextOverflow.ellipsis)),
                      Text(_read(req, 'status') == 'approved' ? _tr('✓ پەسەندکراو', '✓ تمت الموافقة', '✓ Approved')
                        : _read(req, 'status') == 'rejected' ? _tr('ڕەتکراوە', 'مرفوض', 'Rejected')
                        : _read(req, 'status') == 'inactive' ? _tr('ناچالاک کراوە', 'غير نشط', 'Inactive')
                        : _tr('چاوەڕوانی پزیشک', 'بانتظار الطبيب', 'Awaiting doctor'),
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

