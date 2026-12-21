// RENMA HEALTH — Doctor-scoped pharmacist approval management (STANDALONE UI)
// ADDITIVE: place this file in lib/; it does not replace any existing file.
// Open from an authenticated DOCTOR portal:
//   Navigator.of(context).push(MaterialPageRoute(
//     builder: (_) => const RenmaDoctorPharmacyApprovalScreen()));
// Uses the existing Supabase session; NO new login, initialization, or SQL.
// Expected existing RPCs (from the approved pharmacy foundation):
//  - renma_chat_find_pharmacy_for_approval
//  - renma_chat_list_doctor_pharmacy_approvals
//  - renma_chat_set_pharmacy_approval
//  - renma_chat_list_pharmacy_delegates
//  - renma_chat_set_pharmacy_delegate
//  - renma_chat_list_pharmacy_requests
//  - renma_chat_review_pharmacy_request
// SECURITY: the RPCs re-check auth.uid(), owning doctor, active secretary,
// delegation and pharmacist status server-side.
// IMPORTANT: This screen manages approval records. Live chat enforcement must
// still be integrated separately in renma_chat_allowed_pair before production.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';

class RenmaDoctorPharmacyApprovalScreen extends StatefulWidget {
  const RenmaDoctorPharmacyApprovalScreen({super.key});

  @override
  State<RenmaDoctorPharmacyApprovalScreen> createState() =>
      _RenmaDoctorPharmacyApprovalScreenState();
}

class _RenmaDoctorPharmacyApprovalScreenState
    extends State<RenmaDoctorPharmacyApprovalScreen> {
  static const Color _blue = Color(0xFF034167);

  final TextEditingController _phone = TextEditingController();
  List<Map<String, dynamic>> _approved = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _pendingRequests = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _delegates = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _found = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _searching = false;
  bool _writing = false;
  String? _loadError;
  String? _searchError;
  int _requestId = 0;

  SupabaseClient get _client => Supabase.instance.client;
  String? get _doctorProfile => _client.auth.currentUser?.id;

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

  String _s(Map<String, dynamic> row, String field) =>
      (row[field] ?? '').toString().trim();

  List<Map<String, dynamic>> _rows(dynamic result) {
    if (result is! List) {
      throw StateError('RENMA_APPROVAL: UNEXPECTED_RPC_RESPONSE');
    }
    return result.map<Map<String, dynamic>>((row) {
      if (row is! Map) {
        throw StateError('RENMA_APPROVAL: UNEXPECTED_RPC_ROW');
      }
      return Map<String, dynamic>.from(row);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    ++_requestId;
    _phone.dispose();
    super.dispose();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? Colors.red.shade700 : _blue,
    ));
  }

  Future<void> _load() async {
    final userId = _doctorProfile;
    final request = ++_requestId;
    if (userId == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = _tr('چوونەژوورەوە پێویستە.',
              'يلزم تسجيل الدخول.', 'Sign-in required.');
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        _client.rpc('renma_chat_list_doctor_pharmacy_approvals',
            params: {'p_doctor_profile': userId}),
        _client.rpc('renma_chat_list_pharmacy_delegates',
            params: {'p_doctor_profile': userId}),
        _client.rpc('renma_chat_list_pharmacy_requests',
            params: {'p_doctor_profile': userId}),
      ]);
      if (!mounted || request != _requestId) return;
      setState(() {
        _approved = _rows(results[0]);
        _delegates = _rows(results[1]);
        _pendingRequests = _rows(results[2]);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _findPharmacy() async {
    final doctor = _doctorProfile;
    if (doctor == null || _writing || _searching) return;
    final phone = _phone.text.trim();
    if (phone.isEmpty) {
      _snack(_tr('ژمارەی مۆبایل بنووسە.',
          'أدخل رقم الهاتف.', 'Enter the phone number.'), error: true);
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _found = <Map<String, dynamic>>[];
    });
    try {
      final result = await _client.rpc(
        'renma_chat_find_pharmacy_for_approval',
        params: {'p_doctor_profile': doctor, 'p_phone': phone},
      );
      if (!mounted) return;
      setState(() => _found = _rows(result));
    } catch (e) {
      if (!mounted) return;
      setState(() => _searchError = e.toString());
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String description,
    required String action,
    bool destructive = false,
  }) async {
    if (!mounted) return false;
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ?? false;
  }

  Future<void> _reviewRequest(String requestId, String pharmacyName,
      {required bool approve}) async {
    if (_doctorProfile == null || requestId.isEmpty || _writing) return;
    final confirmed = await _confirm(
      title: approve
          ? _tr('پەسەندکردنی داواکاری', 'الموافقة على الطلب', 'Approve request')
          : _tr('ڕەتکردنەوەی داواکاری', 'رفض الطلب', 'Reject request'),
      description: approve
          ? _tr('داواکاریی $pharmacyName پەسەند دەکەیت؟',
              'هل توافق على طلب $pharmacyName؟',
              'Approve the request for $pharmacyName?')
          : _tr('داواکاریی $pharmacyName ڕەت دەکەیتەوە؟',
              'هل ترفض طلب $pharmacyName؟',
              'Reject the request for $pharmacyName?'),
      action: approve
          ? _tr('پەسەندکردن', 'موافقة', 'Approve')
          : _tr('ڕەتکردنەوە', 'رفض', 'Reject'),
      destructive: !approve,
    );
    if (!confirmed || !mounted || _writing) return;
    setState(() => _writing = true);
    try {
      final success = await _client.rpc('renma_chat_review_pharmacy_request',
          params: {
            'p_request_id': requestId,
            'p_approve': approve,
          });
      if (success != true) {
        throw StateError('RENMA_APPROVAL: REQUEST_REVIEW_FAILED');
      }
      _snack(approve
          ? _tr('داواکارییەکە پەسەندکرا.',
              'تمت الموافقة على الطلب.', 'Request approved.')
          : _tr('داواکارییەکە ڕەتکرایەوە.',
              'تم رفض الطلب.', 'Request rejected.'));
      await _load();
    } catch (e) {
      _snack(_tr('بڕیاردان سەرکەوتوو نەبوو: $e',
          'تعذّر اتخاذ القرار: $e', 'Could not review request: $e'),
          error: true);
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _setApproval(String pharmacyId, String name,
      {required bool approved}) async {
    final doctor = _doctorProfile;
    if (doctor == null || pharmacyId.isEmpty || _writing) return;
    final confirmed = await _confirm(
      title: approved
          ? _tr('پەسەندکردنی دەرمانساز', 'الموافقة على الصيدلي', 'Approve pharmacist')
          : _tr('هەڵوەشاندنەوەی پەسەند', 'إلغاء الموافقة', 'Revoke approval'),
      description: approved
          ? _tr('پەسەندی $name بۆ چاتی پزیشک و سکرتێرە چالاکەکانت دەکەیت؟',
              'هل توافق على $name للمحادثة معك ومع سكرتاريتك النشطين؟',
              'Approve $name for your practice and active secretaries?')
          : _tr('پەسەندی $name لە هەموو سکرتێرەکانی ئەم پزیشکەش هەڵدەوەشێتەوە.',
              'سيتم إلغاء الموافقة على $name لجميع سكرتارية هذا الطبيب.',
              'Revoke $name for this doctor and all their secretaries?'),
      action: approved
          ? _tr('پەسەندکردن', 'موافقة', 'Approve')
          : _tr('هەڵوەشاندنەوە', 'إلغاء الموافقة', 'Revoke'),
      destructive: !approved,
    );
    if (!confirmed || !mounted) return;
    setState(() => _writing = true);
    try {
      final success = await _client.rpc('renma_chat_set_pharmacy_approval',
          params: {
            'p_doctor_profile': doctor,
            'p_pharmacist_profile': pharmacyId,
            'p_approved': approved,
          });
      if (success != true) throw StateError('RENMA_APPROVAL: UPDATE_FAILED');
      _snack(approved
          ? _tr('پەسەندکرا.', 'تمت الموافقة.', 'Approved.')
          : _tr('پەسەند هەڵوەشێنرایەوە.', 'أُلغيت الموافقة.', 'Approval revoked.'));
      await _load();
    } catch (e) {
      _snack(_tr('کردارەکە سەرکەوتوو نەبوو: $e',
          'تعذّر تنفيذ الإجراء: $e', 'Action failed: $e'), error: true);
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _setDelegation(String secretaryId, String name,
      {required bool enabled}) async {
    final doctor = _doctorProfile;
    if (doctor == null || secretaryId.isEmpty || _writing) return;
    final confirmed = await _confirm(
      title: enabled
          ? _tr('ڕێگەدان بە سکرتێر', 'تفويض السكرتير', 'Delegate approval')
          : _tr('لابردنی مۆڵەتی سکرتێر', 'سحب التفويض', 'Remove delegation'),
      description: enabled
          ? _tr('$name دەتوانێت لە جیاتی تۆ دەرمانساز پەسەند بکات؛ '
              'ناتوانێت پەسەند هەڵبوەشێنێتەوە.',
              'يمكن لـ$name الموافقة على الصيادلة نيابة عنك، لكن لا يمكنه سحب الموافقة.',
              '$name may approve pharmacists on your behalf, but cannot revoke them.')
          : _tr('مۆڵەتی پەسەندکردنی دەرمانساز لە $name لادەبرێت.',
              'سيُسحب تفويض الموافقة من $name.',
              'Remove pharmacy approval authority from $name.'),
      action: enabled
          ? _tr('ڕێگەدان', 'تفويض', 'Delegate')
          : _tr('لابردن', 'سحب', 'Remove'),
      destructive: !enabled,
    );
    if (!confirmed || !mounted) return;
    setState(() => _writing = true);
    try {
      final success = await _client.rpc('renma_chat_set_pharmacy_delegate',
          params: {
            'p_doctor_profile': doctor,
            'p_secretary_profile': secretaryId,
            'p_enabled': enabled,
          });
      if (success != true) throw StateError('RENMA_APPROVAL: DELEGATE_FAILED');
      _snack(_tr('مۆڵەتی سکرتێر نوێ کرایەوە.',
          'تم تحديث التفويض.', 'Delegation updated.'));
      await _load();
    } catch (e) {
      _snack(_tr('کردارەکە سەرکەوتوو نەبوو: $e',
          'تعذّر تنفيذ الإجراء: $e', 'Action failed: $e'), error: true);
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Row(children: [
      Icon(icon, color: _blue),
      const SizedBox(width: 8),
      Expanded(child: Text(title, style: const TextStyle(
          fontSize: 17, fontWeight: FontWeight.w800, color: _blue))),
    ]),
  );

  Widget _pendingRequestList() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _sectionTitle(_tr('داواکارییە چاوەڕوانەکانی سکرتێر',
          'طلبات السكرتارية المعلّقة',
          'Pending secretary requests'), Icons.pending_actions_outlined),
      if (_pendingRequests.isEmpty)
        Text(_tr('هێشتا هیچ داواکارییەکی چاوەڕوان نییە.',
            'لا توجد طلبات معلّقة.', 'No pending requests.')),
      ..._pendingRequests.map((row) {
        final id = _s(row, 'request_id');
        final pharmacyName = _s(row, 'pharmacy_name');
        final pharmacyId = _s(row, 'pharmacist_profile_id');
        final secretaryName = _s(row, 'secretary_name');
        final secretaryId = _s(row, 'secretary_profile_id');
        final name = pharmacyName.isEmpty ? pharmacyId : pharmacyName;
        final requestedAt = _s(row, 'requested_at');
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const Icon(Icons.local_pharmacy_outlined, color: _blue),
                  const SizedBox(width: 8),
                  Expanded(child: Text(name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
                const SizedBox(height: 6),
                Text(_tr('داوا لەلایەن: ', 'طلب من: ', 'Requested by: ') +
                    (secretaryName.isEmpty ? secretaryId : secretaryName)),
                if (requestedAt.isNotEmpty)
                  Text(requestedAt,
                      style: const TextStyle(color: Colors.black54,
                          fontSize: 12)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: _writing || id.isEmpty ? null :
                        () => _reviewRequest(id, name, approve: true),
                    icon: const Icon(Icons.check),
                    label: Text(_tr('پەسەندکردن', 'موافقة', 'Approve')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _writing || id.isEmpty ? null :
                        () => _reviewRequest(id, name, approve: false),
                    icon: const Icon(Icons.close),
                    label: Text(_tr('ڕەتکردنەوە', 'رفض', 'Reject')),
                  ),
                ]),
              ],
            ),
          ),
        );
      }),
    ],
  );

  Widget _pharmacySearch() {
    final approvedIds = _approved.map((e) => _s(e, 'pharmacist_profile_id')).toSet();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(_tr('دۆزینەوەی دەرمانساز بە مۆبایل',
          'البحث عن صيدلي برقم الهاتف',
          'Find a pharmacist by phone'), Icons.person_search),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        onSubmitted: (_) => _findPharmacy(),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.phone_outlined),
          labelText: _tr('ژمارەی مۆبایل', 'رقم الهاتف', 'Phone number'),
        ),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: _searching || _writing ? null : _findPharmacy,
        icon: _searching
            ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.search),
        label: Text(_tr('گەڕان', 'بحث', 'Search')),
      ),
      if (_searchError != null) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SelectableText(_searchError!,
            style: const TextStyle(color: Colors.red)),
      ),
      if (!_searching && _searchError == null &&
          _phone.text.trim().isNotEmpty && _found.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_tr('ئەگەر گەڕانت کردووە، دەرمانسازێک نەدۆزرایەوە.',
              'إذا بحثت، فلم يُعثر على صيدلي.',
              'If you searched, no pharmacist was found.')),
        ),
      ..._found.map((row) {
        final id = _s(row, 'pharmacist_profile_id');
        final name = _s(row, 'display_name');
        final alreadyApproved = approvedIds.contains(id);
        return Card(child: ListTile(
          leading: const Icon(Icons.local_pharmacy_outlined),
          title: Text(name.isEmpty ? id : name),
          subtitle: Text(alreadyApproved
              ? _tr('پێشتر پەسەندکراوە', 'موافق عليه مسبقاً', 'Already approved')
              : _tr('دەرمانساز دۆزرایەوە', 'تم العثور على الصيدلي', 'Pharmacist found')),
          trailing: OutlinedButton(
            onPressed: alreadyApproved || _writing
                ? null : () => _setApproval(id, name, approved: true),
            child: Text(_tr('پەسەند', 'موافقة', 'Approve')),
          ),
        ));
      }),
    ]);
  }

  Widget _approvedList() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _sectionTitle(_tr('دەرمانسازە پەسەندکراوەکان',
          'الصيادلة المعتمدون', 'Approved pharmacists'),
          Icons.verified_user_outlined),
      if (_approved.isEmpty)
        Text(_tr('هێشتا هیچ دەرمانسازێک پەسەند نەکراوە.',
            'لا يوجد صيادلة معتمدون بعد.',
            'No approved pharmacists yet.')),
      ..._approved.map((row) {
        final id = _s(row, 'pharmacist_profile_id');
        final name = _s(row, 'display_name');
        return Card(child: ListTile(
          leading: const Icon(Icons.check_circle, color: Colors.green),
          title: Text(name.isEmpty ? id : name),
          trailing: TextButton.icon(
            onPressed: _writing ? null :
                () => _setApproval(id, name, approved: false),
            icon: const Icon(Icons.person_remove_alt_1, color: Colors.red),
            label: Text(_tr('هەڵوەشاندنەوە', 'إلغاء', 'Revoke'),
                style: const TextStyle(color: Colors.red)),
          ),
        ));
      }),
    ],
  );

  Widget _secretariesList() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _sectionTitle(_tr('مۆڵەتی سکرتێرەکان بۆ پەسەندکردن',
          'تفويض السكرتارية للموافقة',
          'Secretary approval delegation'),
          Icons.admin_panel_settings_outlined),
      Text(_tr(
        'تەنها سکرتێری چالاکی پەیوەست بە تۆ لێرە دەردەکەوێت. '
        'ئەم مۆڵەتە تەنها بۆ پەسەندکردنی دەرمانسازە، نەک تێبینی یان دەرمان.',
        'يظهر هنا سكرتاريوك النشطون فقط. التفويض خاص بالموافقة على الصيادلة '
        'وليس بالملاحظات أو الأدوية.',
        'Only your active secretaries appear. This delegates pharmacy approval '
        'only, not clinical notes or medicines.')),
      if (_delegates.isEmpty) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(_tr('هیچ سکرتێرێکی چالاک نەدۆزرایەوە.',
            'لا يوجد سكرتير نشط.', 'No active secretaries found.')),
      ),
      ..._delegates.map((row) {
        final id = _s(row, 'secretary_profile_id');
        final name = _s(row, 'display_name');
        final enabled = row['can_approve_pharmacies'] == true;
        return Card(child: SwitchListTile(
          title: Text(name.isEmpty ? id : name),
          subtitle: Text(enabled
              ? _tr('مۆڵەتی پەسەندکردنی هەیە', 'مفوّض للموافقة', 'Can approve')
              : _tr('مۆڵەتی پەسەندکردنی نییە', 'غير مفوّض', 'Cannot approve')),
          value: enabled,
          onChanged: _writing ? null :
              (value) => _setDelegation(id, name, enabled: value),
          activeTrackColor: const Color(0xFFB2DFDB),
        ));
      }),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          title: Text(_tr('پەسەندکردنی چاتی دەرمانساز',
              'اعتماد الصيادلة للمحادثة', 'Pharmacy chat approvals')),
          actions: [
            IconButton(
              tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
              onPressed: _loading || _writing ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
            ? Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_outline, color: Colors.red, size: 38),
                  const SizedBox(height: 12),
                  Text(_tr('تەنها پزیشکی خاوەن هەژمار دەتوانێت ئەم پانێڵە بکاتەوە.',
                      'هذه اللوحة للطبيب المالك للحساب فقط.',
                      'This panel is for the authenticated doctor only.'),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  SelectableText(_loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(_tr('دووبارە هەوڵبدە', 'إعادة المحاولة', 'Retry')),
                  ),
                ]),
              ))
            : Center(child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _pendingRequestList(),
                    const SizedBox(height: 14),
                    _pharmacySearch(),
                    const SizedBox(height: 14),
                    _approvedList(),
                    const SizedBox(height: 14),
                    _secretariesList(),
                    const SizedBox(height: 22),
                    Text(_tr(
                      'تێبینی: ئەم پانێڵە تەنها تۆماری پەسەندکردن بەڕێوەدەبات. '
                      'تا مۆڵەتی چاتی کارا لە سێرڤەر پەیوەست نەکرێت، '
                      'ئەم پەسەندانە بە تەنها دەستگەیشتنی چات سنووردار ناکەن.',
                      'ملاحظة: هذه اللوحة تدير الموافقات فقط؛ يجب ربطها '
                      'بصلاحيات المحادثة على الخادم لتطبيقها فعلياً.',
                      'Note: This panel manages approvals only. They will not '
                      'restrict existing chat until server-side enforcement '
                      'is activated.'),
                      style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              )),
      ),
    );
  }
}
