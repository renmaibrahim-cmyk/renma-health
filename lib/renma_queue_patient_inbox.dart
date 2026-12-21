import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// In-app notification inbox for the signed-in patient (or doctor/secretary).
/// Patient accepts/declines earlier arrival, not a change to their booking.
class RenmaQueuePatientInbox extends StatefulWidget {
  const RenmaQueuePatientInbox({super.key});

  @override
  State<RenmaQueuePatientInbox> createState() => _RenmaQueuePatientInboxState();
}

class _RenmaQueuePatientInboxState extends State<RenmaQueuePatientInbox> {
  final _client = Supabase.instance.client;
  bool _loading = true;
  bool _responding = false;
  String? _error;
  List<Map<String, dynamic>> _messages = [];

  String _v(Map<String, dynamic> row, String name) =>
      (row[name] ?? '').toString().trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _client.rpc('renma_queue_inbox_v1', params: {
        'p_limit': 60,
      });
      if (result is! List) throw StateError('وەڵامی Supabase نادروستە.');
      final items = result.map<Map<String, dynamic>>(
          (item) => Map<String, dynamic>.from(item as Map)).toList();
      if (!mounted) return;
      setState(() => _messages = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reply(Map<String, dynamic> row, bool accept) async {
    if (_responding) return;
    final offerId = _v(row, 'offer_id');
    if (offerId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(accept ? 'قبوڵکردنی زووترهاتن' : 'ڕەتکردنەوەی پێشنیار'),
        content: Text(accept
            ? 'ئایا دەتوانیت زووتر ئامادە بیت؟ ئەمە کاتی نۆرەی سەرەکیت ناگۆڕێت. '
              'کە گەیشتیتە نۆرینگە، تکایە سکرتێر ئاگادار بکەرەوە.'
            : 'ئایا پێشنیارەکە ڕەتدەکەیتەوە؟ کاتی نۆرەی سەرەکیت دەمێنێتەوە.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('نا')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('بەڵێ')),
        ],
      ),
    ) ?? false;
    if (!confirmed || !mounted) return;
    setState(() => _responding = true);
    try {
      await _client.rpc('renma_queue_patient_reply_v1', params: {
        'p_offer_id': offerId, 'p_accept': accept,
      });
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('وەڵامەکەت نێردرا.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('وەڵام نەخەزنرا: $error'),
            backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  Future<void> _answerArrival(Map<String, dynamic> row, String state) async {
    if (_responding) return;
    setState(() => _responding = true);
    try {
      await _client.rpc('renma_queue_patient_status_v1', params: {
        'p_appointment_id': _v(row, 'appointment_id'),
        'p_state': state,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('وەڵامەکەت بۆ پزیشک و سکرتێر نێردرا.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('وەڵام نەگەیشت: $error'),
          backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> row) async {
    if (_v(row, 'read_at').isNotEmpty) return;
    try {
      await _client.rpc('renma_queue_mark_read_v1', params: {
        'p_message_id': _v(row, 'id'),
      });
    } catch (_) {
      // Read indicators should never prevent patient from viewing a message.
    }
  }

  bool _offerAvailable(Map<String, dynamic> row) {
    if (_v(row, 'kind') != 'early_offer' ||
        _v(row, 'offer_status') != 'pending') return false;
    final expires = DateTime.tryParse(_v(row, 'offer_expires_at'));
    return expires != null && expires.isAfter(DateTime.now());
  }

  Widget _tile(Map<String, dynamic> row) {
    final isUnread = _v(row, 'read_at').isEmpty;
    final available = _offerAvailable(row);
    final status = _v(row, 'offer_status');
    final created = DateTime.tryParse(_v(row, 'created_at'))?.toLocal();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(isUnread ? Icons.notifications_active : Icons.notifications_none,
              color: const Color(0xFF0077B6)),
            const SizedBox(width: 8),
            Expanded(child: Text(_v(row, 'body'),
              style: TextStyle(fontWeight: isUnread
                  ? FontWeight.w700 : FontWeight.normal))),
          ]),
          if (created != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${created.year}-${created.month.toString().padLeft(2,'0')}'
                '-${created.day.toString().padLeft(2,'0')} '
                '${created.hour.toString().padLeft(2,'0')}:'
                '${created.minute.toString().padLeft(2,'0')}',
              style: const TextStyle(color: Colors.black54, fontSize: 12))),
          if ((_v(row, 'kind') == 'late_notice' ||
              _v(row, 'kind') == 'appointment_reminder') &&
              _v(row, 'appointment_id').isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              OutlinedButton(onPressed: _responding ? null
                  : () => _answerArrival(row, 'on_way'),
                child: const Text('لە ڕێگام')),
              OutlinedButton(onPressed: _responding ? null
                  : () => _answerArrival(row, 'here'),
                child: const Text('گەیشتووم')),
              OutlinedButton(onPressed: _responding ? null
                  : () => _answerArrival(row, 'cannot_come'),
                child: const Text('ناتوانم بێم')),
            ]),
          ],
          if (_v(row, 'kind') == 'early_offer') ...[
            const SizedBox(height: 8),
            if (available) Wrap(spacing: 10, children: [
              FilledButton(onPressed: _responding ? null : () => _reply(row, true),
                child: const Text('دەتوانم زووتر بێم')),
              OutlinedButton(onPressed: _responding ? null : () => _reply(row, false),
                child: const Text('ناتوانم')),
            ]) else Text(
              status == 'accepted' ? 'پێشنیارەکەت قبوڵکردووە.'
              : status == 'declined' ? 'پێشنیارەکەت ڕەتکردووەتەوە.'
              : status == 'cancelled' ? 'پێشنیارەکە هەڵوەشاوەتەوە.'
              : 'ماوەی وەڵامدانەوە بەسەرچووە.',
              style: const TextStyle(color: Colors.black54)),
          ],
          if (isUnread)
            TextButton(onPressed: () async {
              await _markRead(row);
              await _load();
            }, child: const Text('وەک خوێندراو نیشان بدە')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ئاگادارکردنەوەکانی ڕێنما'),
          actions: [IconButton(tooltip: 'نوێکردنەوە',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh))],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
              ? Center(child: SelectableText(_error!,
                  style: const TextStyle(color: Colors.red)))
              : _messages.isEmpty
                ? const Center(child: Text('هیچ ئاگادارکردنەوەیەک نییە.'))
                : RefreshIndicator(onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => _tile(_messages[i]))),
      ),
    );
  }
}
