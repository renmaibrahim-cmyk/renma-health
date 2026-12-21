// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use, use_build_context_synchronously
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'book_appointment_screen.dart';
import 'login_screen.dart';
import 'medical_records_screen.dart';
import 'renma_emergency_family_module.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const Color primaryGreen = Color(0xFF0D534D);
  static const Color lightGreenBg = Color(0xFFEBF5F4);
  static const Color navyDark = Color(0xFF060D1A);

  String _getPatientName() {
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage['renma_active_patient'];
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw);
          return data['name'] ?? data['fullName'] ?? 'نەخۆشی بەڕێز';
        }
        return html.window.localStorage['renma_patient_name'] ?? 'نەخۆشی بەڕێز';
      } catch (_) {}
    }
    return 'نەخۆشی بەڕێز';
  }

  String _getPatientPhone() {
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage['renma_active_patient'];
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw);
          return data['phone'] ?? '';
        }
        return html.window.localStorage['renma_patient_phone'] ?? '';
      } catch (_) {}
    }
    return '';
  }

  void _logout(BuildContext context) {
    if (kIsWeb) {
      html.window.localStorage.remove('renma_active_patient');
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final patientName = _getPatientName();
    final patientPhone = _getPatientPhone();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F9),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: const Row(
            children: [
              Icon(Icons.health_and_safety_rounded, color: primaryGreen, size: 24),
              SizedBox(width: 8),
              Text(
                'ڕێنما هێڵس | RENMA HEALTH',
                style: TextStyle(
                  color: primaryGreen,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
              tooltip: 'دەرچوون',
              onPressed: () => _logout(context),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ١. کارتی بەخێرهاتنی نەخۆش
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [primaryGreen, Color(0xFF146C64)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A0D534D),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white24,
                            child: Icon(Icons.person_rounded, color: Colors.white, size: 30),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'بەخێربێیت، $patientName',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  patientPhone.isNotEmpty ? 'مۆبایل: $patientPhone' : 'سیستەمی تەندروستی زیرەک',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 8),

                  // ٢. کارتی سڕەی ڕاستەوخۆ (Live Queue Tracker — Supabase + Local)
                  const PatientLiveQueueBanner(),

                  const SizedBox(height: 14),

                  // ٣. بەشی خزمەتگوزارییە سەرەکییەکان
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'خزمەتگوزارییەکان:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: navyDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.calendar_month_rounded,
                          iconColor: const Color(0xFF0077B6),
                          bgColor: const Color(0xFFE8F4F8),
                          title: 'نۆرەگرتن لای پزیشک',
                          subtitle: 'دیاریکردنی دکتۆر و گرتنی سڕە لە نۆرینگە',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const BookAppointmentScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.biotech_rounded,
                          iconColor: primaryGreen,
                          bgColor: lightGreenBg,
                          title: 'پشکنین و ڕاپۆرتە پزیشکییەکان',
                          subtitle: 'فەحسەکانت، ڕاپۆرتی پزیشک و هۆشداریی هەستیارییەکان',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => MedicalRecordsScreen(
                                  patientPhone: patientPhone,
                                  patientName: patientName,
                                  isDoctorUnlocked: false,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.emergency_rounded,
                          iconColor: const Color(0xFFC81E1E),
                          bgColor: const Color(0xFFFEE2E2),
                          title: 'پەساپۆرتی فریاگوزاریی ژیان (QR)',
                          subtitle: 'جۆری خوێن، هەستیاری و پەیوەندیی خێرا بۆ شاشەی داخراوی مۆبایل',
                          badgeText: 'نوێ',
                          badgeColor: const Color(0xFFC81E1E),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RenmaEmergencyPassportScreen(
                                  patientName: patientName,
                                  patientPhone: patientPhone,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.family_restroom_rounded,
                          iconColor: const Color(0xFF071F73),
                          bgColor: const Color(0xFFE8F0FE),
                          title: 'چاودێریی تەندروستیی خێزان',
                          subtitle: 'پرۆفایل، کارتی QR و نۆرەگرتن بۆ دایک، باوک و منداڵەکانت',
                          badgeText: 'نوێ',
                          badgeColor: const Color(0xFF0E52D9),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RenmaFamilyGuardianScreen(
                                  guardianName: patientName,
                                  guardianPhone: patientPhone,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badgeText,
    Color? badgeColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                              ),
                            ),
                          ),
                          if (badgeText != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor ?? primaryGreen,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                badgeText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.black38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// ویجێتی سڕەی ڕاستەوخۆ لای نەخۆش (Live Queue Tracker — Supabase + Local)
// ==========================================
class PatientLiveQueueBanner extends StatefulWidget {
  const PatientLiveQueueBanner({super.key});

  @override
  State<PatientLiveQueueBanner> createState() => _PatientLiveQueueBannerState();
}

class _PatientLiveQueueBannerState extends State<PatientLiveQueueBanner> {
  Timer? _pollTimer;
  int _currentServingQueue = 0;
  int _myQueueNumber = 0;
  String _doctorName = '';
  String _appointmentDay = '';
  bool _hasActiveAppointment = false;

  @override
  void initState() {
    super.initState();
    _checkLiveQueue();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _checkLiveQueue();
    });

    if (kIsWeb) {
      html.window.addEventListener('renma_live_queue_updated', (_) {
        if (mounted) _checkLiveQueue();
      });
      html.window.addEventListener('storage', (_) {
        if (mounted) _checkLiveQueue();
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _checkLiveQueue() async {
    String myPhone = '';
    if (kIsWeb) {
      try {
        final rawActivePatient = html.window.localStorage['renma_active_patient'];
        if (rawActivePatient != null && rawActivePatient.isNotEmpty) {
          final pData = jsonDecode(rawActivePatient);
          myPhone = (pData['phone'] ?? '').toString().trim();
        }
        if (myPhone.isEmpty) {
          myPhone = (html.window.localStorage['renma_patient_phone'] ?? '').trim();
        }
      } catch (_) {}
    }

    // 1. Try Live Supabase queue first for today's active appointment
    if (myPhone.isNotEmpty) {
      try {
        final today = _todayIso();
        final myRows = await Supabase.instance.client
            .from('appointments')
            .select('id, doctor_id, doctor_name, appointment_date, queue_number, status')
            .eq('patient_phone', myPhone)
            .gte('appointment_date', today)
            .inFilter('status', ['confirmed', 'booked', 'pending'])
            .order('appointment_date', ascending: true)
            .limit(1);

        if (myRows.isNotEmpty) {
          final myRow = Map<String, dynamic>.from(myRows.first);
          final docId = (myRow['doctor_id'] ?? '').toString();
          final appDate = (myRow['appointment_date'] ?? '').toString();
          final docName = (myRow['doctor_name'] ?? 'پزیشک').toString();

          int myQueue = (myRow['queue_number'] is num)
              ? (myRow['queue_number'] as num).toInt()
              : 0;
          int servingQueue = 0;

          if (docId.isNotEmpty && appDate.isNotEmpty) {
            final dayRows = await Supabase.instance.client
                .from('appointments')
                .select('id, queue_number, status')
                .eq('doctor_id', docId)
                .eq('appointment_date', appDate)
                .order('created_at', ascending: true);

            int completedCount = 0;
            for (int i = 0; i < dayRows.length; i++) {
              final r = dayRows[i];
              if (r['status'] == 'completed') completedCount++;
              if (r['id'].toString() == myRow['id'].toString() && myQueue == 0) {
                myQueue = i + 1;
              }
            }
            if (completedCount > 0) {
              servingQueue = completedCount + 1;
            }
          }

          if (mounted && myQueue > 0) {
            setState(() {
              _hasActiveAppointment = true;
              _doctorName = docName;
              _appointmentDay = appDate;
              _myQueueNumber = myQueue;
              _currentServingQueue = servingQueue;
            });
            return;
          }
        }
      } catch (_) {
        // Fall back to existing localStorage check smoothly
      }
    }

    // 2. Existing localStorage check (preserved untouched)
    if (!kIsWeb) return;
    try {
      final rawBookings = html.window.localStorage['renma_booked_appointments'];
      if (rawBookings == null || rawBookings.isEmpty) {
        if (mounted) setState(() => _hasActiveAppointment = false);
        return;
      }

      final List allBookings = jsonDecode(rawBookings);

      Map<String, dynamic>? myBooking;
      String targetDoctorId = '';

      for (var item in allBookings) {
        final b = Map<String, dynamic>.from(item);
        if ((b['patientPhone'] ?? '').toString().trim() == myPhone) {
          myBooking = b;
          targetDoctorId = (b['doctorId'] ?? '').toString();
          break;
        }
      }

      if (myBooking == null || targetDoctorId.isEmpty) {
        if (mounted) setState(() => _hasActiveAppointment = false);
        return;
      }

      int queueIndex = 0;
      int myCalculatedQueue = 0;
      final targetDocName = myBooking['doctorName'] ?? '';

      for (var item in allBookings) {
        final b = Map<String, dynamic>.from(item);
        final docMatch = b['doctorId'] == targetDoctorId || b['doctorName'] == targetDocName;
        if (docMatch) {
          queueIndex++;
          if ((b['patientPhone'] ?? '').toString().trim() == myPhone) {
            myCalculatedQueue = queueIndex;
            break;
          }
        }
      }

      final rawServing = html.window.localStorage['renma_live_serving_$targetDoctorId'];
      int currentlyServing = 0;
      if (rawServing != null && rawServing.isNotEmpty) {
        final servingData = jsonDecode(rawServing);
        currentlyServing = servingData['queueNumber'] ?? 0;
      }

      if (mounted) {
        setState(() {
          _hasActiveAppointment = true;
          _doctorName = targetDocName;
          _appointmentDay = myBooking?['appointmentDay'] ?? '';
          _myQueueNumber = myCalculatedQueue;
          _currentServingQueue = currentlyServing;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasActiveAppointment || _myQueueNumber == 0) {
      return const SizedBox.shrink();
    }

    final int peopleAhead = (_myQueueNumber - _currentServingQueue).clamp(0, 999);
    final int estimatedMinutes = peopleAhead * 10;

    Color bannerBg;
    Color borderColor;
    Color titleColor;
    String statusTitle;
    String statusSubtitle;
    IconData statusIcon;

    if (_currentServingQueue == _myQueueNumber && _myQueueNumber > 0) {
      bannerBg = const Color(0xFFF0FDF4);
      borderColor = const Color(0xFF16A34A);
      titleColor = const Color(0xFF15803D);
      statusTitle = '🎉 ئێستا نۆرەی تۆیە!';
      statusSubtitle = 'پزیشک بانگی کردوویت، فەرموو بۆ ژووری دکتۆر $_doctorName.';
      statusIcon = Icons.medical_services_rounded;
    } else if (peopleAhead == 1) {
      bannerBg = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFD97706);
      titleColor = const Color(0xFFB45309);
      statusTitle = '⚠️ تەنها ١ نەخۆش لە پێشتە!';
      statusSubtitle = 'تکایە بەڕێبکەوە، چەند خولەکێکی تر نۆرەکەت دێت.';
      statusIcon = Icons.directions_run_rounded;
    } else if (_currentServingQueue == 0) {
      bannerBg = const Color(0xFFF8FAFC);
      borderColor = const Color(0xFF94A3B8);
      titleColor = const Color(0xFF334155);
      statusTitle = 'نۆرەکەت تۆمارکراوە لای ($_doctorName)';
      statusSubtitle = 'بەروار: $_appointmentDay • نۆرەی تۆ: #$_myQueueNumber • پزیشک دەستپێدەکات.';
      statusIcon = Icons.access_time_rounded;
    } else {
      bannerBg = const Color(0xFFF0F9FF);
      borderColor = const Color(0xFF0284C7);
      titleColor = const Color(0xFF0369A1);
      statusTitle = 'دکتۆر ئێستا نەخۆشی (#$_currentServingQueue) دەبینێت';
      statusSubtitle = '$peopleAhead نەخۆش لە پێشت ماون • کاتی خەمڵێنراو: نزیکەی $estimatedMinutes خولەک.';
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 2.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: borderColor.withOpacity(0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(statusIcon, color: borderColor, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        statusTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: titleColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'نۆرەت: #$_myQueueNumber',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  statusSubtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.3),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _checkLiveQueue,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            color: borderColor,
            tooltip: 'نوێکردنەوەی سڕە',
          ),
        ],
      ),
    );
  }
}
