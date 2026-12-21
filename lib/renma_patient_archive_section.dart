// RENMA HEALTH — Patient Archive Section (Embeddable inside Old Patient Account / MedicalRecordsScreen)
// No separate login screen: only the persistent booking archive store + filterable archive & tickets widget.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_dentist_dashboard.dart' show RenmaPatientDentalTicketsBox;
import 'renma_language.dart';

/// Persistent local archive so dismissing a booking card from Quick Appointment
/// NEVER deletes it from the patient's archive inside their old account.
class RenmaPatientArchiveStore {
  static String _key(String phone) {
    final norm = phone.replaceAll(RegExp(r'[^0-9+]'), '').trim();
    return 'renma_patient_booking_archive_$norm';
  }

  static List<Map<String, dynamic>> readArchive(String phone) {
    if (!kIsWeb || phone.trim().isEmpty) return [];
    try {
      final raw = html.window.localStorage[_key(phone)];
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static void saveToArchive(String phone, Map<String, dynamic> booking) {
    if (!kIsWeb || phone.trim().isEmpty) return;
    try {
      final list = readArchive(phone);
      final id = (booking['id'] ?? '').toString();
      final exists =
          id.isNotEmpty && list.any((e) => (e['id'] ?? '').toString() == id);
      if (!exists) {
        list.insert(0, {
          ...booking,
          'archived_at': DateTime.now().toIso8601String(),
        });
        html.window.localStorage[_key(phone)] = jsonEncode(list);
      }
    } catch (_) {}
  }
}

/// Embeddable Archive & Dental Tickets widget for the existing (old) Patient Account.
class RenmaPatientArchiveSection extends StatefulWidget {
  const RenmaPatientArchiveSection({
    super.key,
    required this.patientPhone,
    this.patientName = '',
  });

  final String patientPhone;
  final String patientName;

  @override
  State<RenmaPatientArchiveSection> createState() =>
      _RenmaPatientArchiveSectionState();
}

class _RenmaPatientArchiveSectionState
    extends State<RenmaPatientArchiveSection> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _navyLight = Color(0xFF0E52D9);
  static const Color _green = Color(0xFF079447);
  static const Color _border = Color(0xFFDCE6F3);

  bool _loading = true;
  List<Map<String, dynamic>> _doctors = [];
  List<Map<String, dynamic>> _appointments = [];
  List<Map<String, dynamic>> _dentalTickets = [];

  String? _selectedCity;
  String? _selectedDistrict;
  String? _selectedSpecialty;
  String? _selectedDoctorId;

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant RenmaPatientArchiveSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientPhone != widget.patientPhone) {
      _loadData();
    }
  }

  String _normalizePhone(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9+]'), '').trim();

  bool _phonesMatch(String a, String b) {
    final na = _normalizePhone(a);
    final nb = _normalizePhone(b);
    if (na.isEmpty || nb.isEmpty) return false;
    if (na == nb) return true;
    if (na.length >= 7 && nb.length >= 7) {
      return na.endsWith(nb.substring(nb.length - 7)) ||
          nb.endsWith(na.substring(na.length - 7));
    }
    return false;
  }

  Future<void> _loadData() async {
    final phone = _normalizePhone(widget.patientPhone);
    if (phone.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) setState(() => _loading = true);

    final client = Supabase.instance.client;
    List<Map<String, dynamic>> docs = [];
    List<Map<String, dynamic>> appts = [];
    List<Map<String, dynamic>> tickets = [];

    try {
      final dRows = await client.from('doctors').select();
      docs = List<Map<String, dynamic>>.from(dRows);
    } catch (_) {}

    try {
      final aRows = await client
          .from('appointments')
          .select()
          .order('created_at', ascending: false);
      for (final raw in aRows) {
        final m = Map<String, dynamic>.from(raw);
        final p = (m['patient_phone'] ?? m['phone'] ?? '').toString();
        if (_phonesMatch(p, phone)) {
          appts.add(m);
        }
      }
    } catch (_) {}

    final localArchive = RenmaPatientArchiveStore.readArchive(phone);
    for (final loc in localArchive) {
      final locId = (loc['id'] ?? '').toString();
      final exists = locId.isNotEmpty &&
          appts.any((a) => (a['id'] ?? '').toString() == locId);
      if (!exists) appts.add(loc);
    }

    try {
      final tRows = await client
          .from('renma_dental_installments')
          .select()
          .order('created_at', ascending: false);
      for (final raw in tRows) {
        final m = Map<String, dynamic>.from(raw);
        final p = (m['patient_phone'] ?? '').toString();
        if (_phonesMatch(p, phone)) {
          tickets.add(m);
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _doctors = docs;
      _appointments = appts;
      _dentalTickets = tickets;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cities = _doctors
        .map((d) => (d['city'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final districts = _doctors
        .where((d) =>
            _selectedCity == null ||
            (d['city'] ?? '').toString().trim() == _selectedCity)
        .map((d) => (d['district'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final specialties = _doctors
        .where((d) =>
            (_selectedCity == null ||
                (d['city'] ?? '').toString().trim() == _selectedCity) &&
            (_selectedDistrict == null ||
                (d['district'] ?? '').toString().trim() == _selectedDistrict))
        .map((d) => (d['specialty'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final filteredDoctors = _doctors.where((d) {
      if (_selectedCity != null &&
          (d['city'] ?? '').toString().trim() != _selectedCity) {
        return false;
      }
      if (_selectedDistrict != null &&
          (d['district'] ?? '').toString().trim() != _selectedDistrict) {
        return false;
      }
      if (_selectedSpecialty != null &&
          (d['specialty'] ?? '').toString().trim() != _selectedSpecialty) {
        return false;
      }
      return true;
    }).toList();

    final filteredDoctorIds =
        filteredDoctors.map((d) => (d['id'] ?? '').toString()).toSet();

    final visibleAppointments = _appointments.where((a) {
      final docId = (a['doctor_id'] ?? '').toString();
      if (_selectedDoctorId != null) return docId == _selectedDoctorId;
      if (_selectedCity != null ||
          _selectedDistrict != null ||
          _selectedSpecialty != null) {
        return filteredDoctorIds.contains(docId);
      }
      return true;
    }).toList();

    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _navy, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.folder_special_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr(
                        'ئەرشیفی سەرە و سەردان و پلیتەکان',
                        'أرشيف الحجوزات والزيارات والتذاكر',
                        'Bookings, Visits & Tickets Archive',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: _navy,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      _tr(
                        'پارێزگا و قەزا و پسپۆڕ و پزیشک هەڵبژێرە بۆ بینینی سەردان و پلیتەکان',
                        'اختر المحافظة والقضاء والتخصص والطبيب لعرض الزيارات والتذاكر',
                        'Filter by province, district, specialty & doctor',
                      ),
                      style:
                          const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _selectedCity = null;
                  _selectedDistrict = null;
                  _selectedSpecialty = null;
                  _selectedDoctorId = null;
                }),
                child: Text(_tr('هەموو', 'الكل', 'All')),
              ),
              IconButton(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh_rounded, color: _navy),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _selectedCity,
            decoration: InputDecoration(
              labelText: _tr('١. پارێزگا', '١. المحافظة', '1. Province'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            items: cities
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => setState(() {
              _selectedCity = v;
              _selectedDistrict = null;
              _selectedSpecialty = null;
              _selectedDoctorId = null;
            }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _selectedDistrict,
            decoration: InputDecoration(
              labelText:
                  _tr('٢. قەزا / ناوچە', '٢. القضاء / المنطقة', '2. District'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            items: districts
                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                .toList(),
            onChanged: (v) => setState(() {
              _selectedDistrict = v;
              _selectedSpecialty = null;
              _selectedDoctorId = null;
            }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _selectedSpecialty,
            decoration: InputDecoration(
              labelText:
                  _tr('٣. پسپۆڕی پزیشک', '٣. التخصص الطبي', '3. Specialty'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            items: specialties
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setState(() {
              _selectedSpecialty = v;
              _selectedDoctorId = null;
            }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _selectedDoctorId,
            decoration: InputDecoration(
              labelText: _tr(
                  '٤. هەڵبژاردنی پزیشک', '٤. اختر الطبيب', '4. Select Doctor'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            items: filteredDoctors.map((d) {
              final id = (d['id'] ?? '').toString();
              final name = (d['name'] ?? d['full_name'] ?? '').toString();
              final spec = (d['specialty'] ?? '').toString();
              return DropdownMenuItem(
                value: id,
                child: Text(spec.isNotEmpty ? '$name ($spec)' : name),
              );
            }).toList(),
            onChanged: (v) => setState(() => _selectedDoctorId = v),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (_selectedDoctorId != null)
              RenmaPatientDentalTicketsBox(
                doctorId: _selectedDoctorId!,
                patientPhone: widget.patientPhone,
                patientName: widget.patientName,
              )
            else if (_dentalTickets.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _green, width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_tr('پلیتەکانی ددانسازی', 'تذاكر الأسنان', 'Dental Tickets')} (${_dentalTickets.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: _green,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._dentalTickets.map((t) {
                      final total =
                          (t['total_amount'] as num?)?.toDouble() ?? 0;
                      final paid = (t['paid_amount'] as num?)?.toDouble() ?? 0;
                      final rem = (total - paid).clamp(0, double.infinity);
                      final curr = (t['currency'] ?? 'IQD').toString();
                      final docId = (t['doctor_id'] ?? '').toString().trim();
                      String docName = '';
                      for (final d in _doctors) {
                        if ((d['id'] ?? '').toString().trim() == docId) {
                          docName = (d['name'] ?? d['full_name'] ?? '').toString().trim();
                          break;
                        }
                      }
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: _green.withValues(alpha: 0.35)),
                        ),
                        child: ListTile(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => _RenmaFullDentalTicketPage(
                                  ticket: t,
                                  doctorId: docId,
                                  doctorName: docName,
                                  patientPhone: widget.patientPhone,
                                  patientName: widget.patientName,
                                ),
                              ),
                            );
                          },
                          leading: const CircleAvatar(
                            backgroundColor: _green,
                            child: Icon(Icons.confirmation_number_rounded,
                                color: Colors.white, size: 18),
                          ),
                          title: Text(
                            (t['treatment_title'] ?? '').toString(),
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, color: _navy),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_tr('کۆی گشتی', 'الكلي', 'Total')}: ${total.toStringAsFixed(0)} $curr • '
                                '${_tr('دراو', 'الواصل', 'Paid')}: ${paid.toStringAsFixed(0)} $curr • '
                                '${_tr('ماوە', 'المتبقي', 'Left')}: ${rem.toStringAsFixed(0)} $curr',
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _tr(
                                  'بۆ بینینی تەواوی پلیت کلیک بکە',
                                  'اضغط لعرض التذكرة كاملة',
                                  'Tap to view full ticket',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _green,
                                ),
                              ),
                            ],
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 16,
                            color: _green,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Divider(height: 1, color: _border),
            const SizedBox(height: 10),
            Text(
              '${_tr('ئەرشیفی سەرە و سەردانەکان', 'أرشيف الحجوزات والزيارات', 'Archived Bookings & Visits')} (${visibleAppointments.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: _navy,
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: 8),
            if (visibleAppointments.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: Text(
                    _tr(
                      'هیچ سەردانێک بۆ ئەم هەڵبژاردنە تۆمار نەکراوە.',
                      'لا توجد زيارات مسجلة لهذا الاختيار.',
                      'No visits recorded for this selection.',
                    ),
                    style: const TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                ),
              )
            else
              ...visibleAppointments.map((a) {
                final docName =
                    (a['doctor_name'] ?? a['doctorName'] ?? '').toString();
                final date = (a['appointment_date'] ??
                        a['appointmentDay'] ??
                        a['date'] ??
                        '')
                    .toString();
                final time = (a['appointment_time'] ??
                        a['sittingHours'] ??
                        a['time'] ??
                        '')
                    .toString();
                final loc = (a['location'] ?? '').toString();
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: _border),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: _navyLight,
                      child: Icon(Icons.event_available_rounded,
                          color: Colors.white, size: 18),
                    ),
                    title: Text(
                      docName.isEmpty
                          ? _tr('سەردانی پزیشک', 'زيارة طبيب', 'Doctor Visit')
                          : docName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, color: _navy),
                    ),
                    subtitle: Text(
                      '📅 $date  •  🕒 $time'
                      '${loc.isNotEmpty ? '\n📍 $loc' : ''}',
                    ),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }
}


/// Big, eye-friendly soft-blue card matching the existing patient dashboard cards
/// ("دکتۆرەکان" / "پشکنین و تاقیگە"). Tapping opens the full Archive & Tickets page.
class RenmaPatientArchiveCard extends StatelessWidget {
  const RenmaPatientArchiveCard({
    super.key,
    required this.patientPhone,
    this.patientName = '',
  });

  final String patientPhone;
  final String patientName;

  String _tr(BuildContext context, String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF0B2A6F);
    const blue = Color(0xFF155EEF);
    const softBg = Color(0xFFF3F8FF);
    const softBorder = Color(0xFF60A5FA);

    return Container(
      margin: const EdgeInsets.only(top: 14, bottom: 14),
      decoration: BoxDecoration(
        color: softBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: softBorder, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => RenmaPatientArchivePage(
                  patientPhone: patientPhone,
                  patientName: patientName,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCEBFF),
                    shape: BoxShape.circle,
                    border: Border.all(color: softBorder, width: 1.4),
                  ),
                  child: const Icon(
                    Icons.folder_special_rounded,
                    color: blue,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr(
                          context,
                          'ئەرشیفی سەرە و پلیتەکان',
                          'أرشيف الحجوزات والتذاكر',
                          'Bookings & Tickets Archive',
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _tr(
                          context,
                          'بینینی هەموو سەردانەکان و پلیتەکانی ددانسازی بەپێی پزیشک',
                          'عرض جميع الزيارات وتذاكر الأسنان حسب الطبيب',
                          'View all visits and dental tickets by doctor',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: blue,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean full-screen page hosting the filterable Patient Archive & Dental Tickets.
class RenmaPatientArchivePage extends StatelessWidget {
  const RenmaPatientArchivePage({
    super.key,
    required this.patientPhone,
    this.patientName = '',
  });

  final String patientPhone;
  final String patientName;

  String _tr(BuildContext context, String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = RenmaLanguageScope.watch(context);
    return Directionality(
      textDirection: lang.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F8FF),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0B2A6F),
          elevation: 0.6,
          title: Text(
            _tr(
              context,
              'ئەرشیفی سەرە و پلیتەکان',
              'أرشيف الحجوزات والتذاكر',
              'Bookings & Tickets Archive',
            ),
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: RenmaPatientArchiveSection(
                patientPhone: patientPhone,
                patientName: patientName,
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Full-screen view when the patient taps on a dental ticket in their archive.
class _RenmaFullDentalTicketPage extends StatelessWidget {
  const _RenmaFullDentalTicketPage({
    required this.ticket,
    required this.doctorId,
    required this.doctorName,
    required this.patientPhone,
    required this.patientName,
  });

  final Map<String, dynamic> ticket;
  final String doctorId;
  final String doctorName;
  final String patientPhone;
  final String patientName;

  String _tr(BuildContext context, String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = RenmaLanguageScope.watch(context);
    const navy = Color(0xFF0B2A6F);
    const green = Color(0xFF079447);
    const softBlueBg = Color(0xFFF3F8FF);
    const softBorder = Color(0xFF60A5FA);

    final title = (ticket['treatment_title'] ?? '').toString().trim();
    final total = (ticket['total_amount'] as num?)?.toDouble() ?? 0;
    final paid = (ticket['paid_amount'] as num?)?.toDouble() ?? 0;
    final rem = (total - paid).clamp(0, double.infinity);
    final curr = (ticket['currency'] ?? 'IQD').toString();
    final notes = (ticket['notes'] ?? '').toString().trim();

    return Directionality(
      textDirection: lang.textDirection,
      child: Scaffold(
        backgroundColor: softBlueBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: navy,
          elevation: 0.6,
          title: Text(
            title.isEmpty
                ? _tr(context, 'تەواوی پلیتی نەخۆش', 'تفاصيل التذكرة الكاملة',
                    'Full Dental Ticket')
                : title,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: softBorder, width: 1.6),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: green,
                              radius: 22,
                              child: Icon(Icons.confirmation_number_rounded,
                                  color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title.isEmpty
                                        ? _tr(context, 'پلیتی ددانسازی',
                                            'تذكرة أسنان', 'Dental Ticket')
                                        : title,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      color: navy,
                                    ),
                                  ),
                                  if (doctorName.isNotEmpty)
                                    Text(
                                      '🩺 $doctorName',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF155EEF),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _AmountPill(
                                label: _tr(context, 'کۆی گشتی', 'الكلي', 'Total'),
                                value: '${total.toStringAsFixed(0)} $curr',
                                color: navy,
                                bg: const Color(0xFFEFF6FF),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _AmountPill(
                                label: _tr(context, 'دراو', 'الواصل', 'Paid'),
                                value: '${paid.toStringAsFixed(0)} $curr',
                                color: green,
                                bg: const Color(0xFFF0FDF4),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _AmountPill(
                                label: _tr(context, 'ماوە', 'المتبقي', 'Left'),
                                value: '${rem.toStringAsFixed(0)} $curr',
                                color: rem > 0
                                    ? const Color(0xFFC2410C)
                                    : green,
                                bg: rem > 0
                                    ? const Color(0xFFFFF7ED)
                                    : const Color(0xFFF0FDF4),
                              ),
                            ),
                          ],
                        ),
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            notes,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (doctorId.isNotEmpty)
                    RenmaPatientDentalTicketsBox(
                      doctorId: doctorId,
                      patientPhone: patientPhone,
                      patientName: patientName,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountPill extends StatelessWidget {
  const _AmountPill({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
