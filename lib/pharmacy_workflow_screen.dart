import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PharmacyWorkflowScreen extends StatefulWidget {
  final String currentName;
  final bool isPharmacist;

  const PharmacyWorkflowScreen({
    super.key,
    required this.currentName,
    required this.isPharmacist,
  });

  @override
  State<PharmacyWorkflowScreen> createState() =>
      _PharmacyWorkflowScreenState();
}

class _PharmacyWorkflowScreenState extends State<PharmacyWorkflowScreen> {
  static const Color purple = Color(0xFF6A1B9A);
  bool _loading = true;
  bool _reviewing = false;
  List<Map<String, dynamic>> _requests = [];
  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    _loadRequests();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    if (_realtimeChannel != null) {
      Supabase.instance.client.removeChannel(_realtimeChannel!);
      _realtimeChannel = null;
    }
    super.dispose();
  }

  void _subscribeRealtime() {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final filterCol = widget.isPharmacist ? 'pharmacist_id' : 'doctor_id';
    _realtimeChannel = client
        .channel('renma_prescription_requests_${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'prescription_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: filterCol,
            value: user.id,
          ),
          callback: (payload) {
            if (!mounted) return;
            _loadRequests(silent: true);
          },
        )
        .subscribe();
  }

  Future<void> _loadRequests({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);

    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) throw StateError('RENMA_LOGIN_REQUIRED');
      final response = await client
          .from('prescription_requests')
          .select('id,patient_name,doctor_name,doctor_specialty,medications,'
              'status,pharmacist_response,alternative_medication,'
              'doctor_review_status,responded_at')
          .eq(widget.isPharmacist ? 'pharmacist_id' : 'doctor_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _requests =
            response.map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _requests = [];
          _loading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('کێشە لە هێنانی ڕاچێتەکان:\n$e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _statusText(String status) {
    switch (status) {
      case 'available':
        return 'بەردەستە ✓';
      case 'unavailable':
        return 'بەردەست نییە';
      case 'alternative':
        return 'بەدیل پێشنیار کراوە';
      default:
        return 'چاوەڕێی وەڵام';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'available':
        return Colors.green;
      case 'unavailable':
        return Colors.red;
      case 'alternative':
        return Colors.deepPurple;
      default:
        return Colors.orange;
    }
  }

  Future<void> _showPharmacistResponseDialog(
    Map<String, dynamic> request,
  ) async {
    String status = request['status'] == 'pending'
        ? 'available'
        : (request['status'] ?? 'available').toString();
    final responseCtrl = TextEditingController(
      text: (request['pharmacist_response'] ?? '').toString(),
    );
    final alternativeCtrl = TextEditingController(
      text: (request['alternative_medication'] ?? '').toString(),
    );

    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text('وەڵامی دەرمانساز'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F0FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'ڕاچێتە:\n${request['medications'] ?? ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: status,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'دۆخی دەرمان',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'available',
                          child: Text('دەرمانەکان بەردەستن'),
                        ),
                        DropdownMenuItem(
                          value: 'unavailable',
                          child: Text('دەرمانەکان بەردەست نین'),
                        ),
                        DropdownMenuItem(
                          value: 'alternative',
                          child: Text('دەرمانی بەدیل پێشنیار دەکەم'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() => status = value);
                      },
                    ),
                    if (status == 'alternative') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: alternativeCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'ناوی دەرمانی بەدیل',
                          hintText: 'دەرمانی بەدیل و هێز/دۆزەکەی بنووسە',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: responseCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'تێبینی دەرمانساز',
                        hintText:
                            'نموونە: ئەم براندە نییە، بەڵام جێگرەوەکەی بەردەستە.',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('پاشگەزبوونەوە'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (status == 'alternative' &&
                      alternativeCtrl.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تکایە ناوی دەرمانی بەدیل بنووسە.'),
                        backgroundColor: Colors.orange,
                      ),
                    );
                    return;
                  }

                  try {
                    final user =
                        Supabase.instance.client.auth.currentUser;
                    if (user == null) {
                      throw Exception('Login نەکراوە.');
                    }

                    await Supabase.instance.client
                        .from('prescription_requests')
                        .update({
                          'status': status,
                          'pharmacist_name': widget.currentName,
                          'pharmacist_response':
                              responseCtrl.text.trim(),
                          'alternative_medication':
                              status == 'alternative'
                                  ? alternativeCtrl.text.trim()
                                  : '',
                          'doctor_review_status':
                              status == 'alternative'
                                  ? 'pending'
                                  : 'not_required',
                          'responded_at':
                              DateTime.now().toUtc().toIso8601String(),
                        })
                        .eq('id', request['id'])
                        .eq('pharmacist_id', user.id)
                        .select('id')
                        .single();

                    if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                    await _loadRequests();

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'وەڵامی دەرمانساز نێردرا بۆ دکتۆر ✓',
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('کێشە لە ناردنی وەڵام:\n$e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: purple,
                  foregroundColor: Colors.white,
                ),
                child: const Text('ناردنی وەڵام'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _doctorReviewAlternative(
    Map<String, dynamic> request,
    String decision,
  ) async {
    if (widget.isPharmacist || _reviewing) return;
    setState(() => _reviewing = true);
    try {
      final result = await Supabase.instance.client.rpc(
        'renma_prescription_review_v1',
        params: {
          'p_request_id': request['id'],
          'p_decision': decision,
          'p_expected_responded_at': request['responded_at'],
          'p_expected_alternative': request['alternative_medication'],
          'p_expected_response': request['pharmacist_response'],
        },
      );
      if (result != true) throw StateError('RENMA_REVIEW_NOT_SAVED');

      await _loadRequests();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approved'
                ? 'دەرمانی بەدیل پەسەند کرا ✓'
                : 'دەرمانی بەدیل ڕەتکرایەوە.',
          ),
          backgroundColor:
              decision == 'approved' ? Colors.green : Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().contains('RENMA_PROPOSAL_CHANGED_OR_ACCESS_DENIED')
                ? 'پێشنیارەکە گۆڕاوە یان مۆڵەت نەماوە؛ لیستەکە نوێ دەکرێتەوە.'
                : 'کێشە لە خەزنکردنی وەڵام:\n$e',
          ),
          backgroundColor: Colors.red,
        ),
      );
      await _loadRequests();
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F7FB),
        appBar: AppBar(
          title: Text(
            widget.isPharmacist
                ? 'ڕاچێتەکانی دەرمانخانە'
                : 'ئاگادارییەکانی دەرمانساز',
          ),
          backgroundColor: Colors.white,
          foregroundColor: purple,
          actions: [
            IconButton(
              onPressed: _loadRequests,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'نوێکردنەوە',
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _requests.isEmpty
                ? const Center(
                    child: Text(
                      'هیچ ڕاچێتەیەک نییە.',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.black54,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadRequests,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: _requests.length,
                      itemBuilder: (context, index) {
                        final r = _requests[index];
                        final status =
                            (r['status'] ?? 'pending').toString();
                        final response =
                            (r['pharmacist_response'] ?? '')
                                .toString()
                                .trim();
                        final alternative =
                            (r['alternative_medication'] ?? '')
                                .toString()
                                .trim();
                        final review =
                            (r['doctor_review_status'] ?? '')
                                .toString();

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: Colors.grey.shade300,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.local_pharmacy_rounded,
                                      color: purple,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'نەخۆش: ${r['patient_name'] ?? ''}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _statusColor(status)
                                            .withValues(alpha: 0.12),
                                        borderRadius:
                                            BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _statusText(status),
                                        style: TextStyle(
                                          color: _statusColor(status),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'دکتۆر: ${r['doctor_name'] ?? ''} | ${r['doctor_specialty'] ?? ''}',
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    fontSize: 12,
                                  ),
                                ),
                                const Divider(height: 22),
                                const Text(
                                  'ڕاچێتە:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  (r['medications'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                  ),
                                ),
                                if (response.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'وەڵامی دەرمانساز: $response',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                                if (alternative.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'دەرمانی بەدیل: $alternative',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.deepPurple,
                                    ),
                                  ),
                                ],
                                if (status == 'alternative') ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: (review == 'approved'
                                              ? Colors.green
                                              : review == 'rejected'
                                                  ? Colors.red
                                                  : Colors.orange)
                                          .withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          review == 'approved'
                                              ? Icons.check_circle_outline
                                              : review == 'rejected'
                                                  ? Icons.cancel_outlined
                                                  : Icons.schedule_rounded,
                                          color: review == 'approved'
                                              ? Colors.green.shade800
                                              : review == 'rejected'
                                                  ? Colors.red.shade800
                                                  : Colors.orange.shade900,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            review == 'approved'
                                                ? 'بڕیاری پزیشک: دەرمانی بەدیل پەسەند کراوە ✓'
                                                : review == 'rejected'
                                                    ? 'بڕیاری پزیشک: دەرمانی بەدیل ڕەتکراوەتەوە.'
                                                    : review == 'pending'
                                                        ? 'چاوەڕوانی بڕیاری پزیشک'
                                                        : 'بڕیاری پزیشک دیاری نەکراوە؛ پەسەندکراو نییە.',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                if (widget.isPharmacist)
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () =>
                                          _showPharmacistResponseDialog(r),
                                      icon: const Icon(
                                        Icons.reply_rounded,
                                      ),
                                      label: Text(
                                        status == 'pending'
                                            ? 'وەڵامدانەوە'
                                            : 'دەستکاریکردنی وەڵام',
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: purple,
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                  )
                                else if (status == 'alternative' &&
                                    review == 'pending')
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: _reviewing
                                              ? null
                                              : () =>
                                                  _doctorReviewAlternative(
                                                    r,
                                                    'approved',
                                                  ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green,
                                            foregroundColor: Colors.white,
                                          ),
                                          child: const Text('پەسەندکردن'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _reviewing
                                              ? null
                                              : () =>
                                                  _doctorReviewAlternative(
                                                    r,
                                                    'rejected',
                                                  ),
                                          child: const Text('ڕەتکردنەوە'),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
      ),
    );
  }
}
