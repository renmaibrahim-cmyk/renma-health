// RENMA HEALTH — pharmacy dashboard + professional chat & prescriptions bridge.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login_screen.dart';
import 'pharmacy_workflow_screen.dart';
import 'renma_professional_chat.dart';
import 'renma_pharmacy_high_density_dashboard.dart';
import 'renma_smart_ads.dart';

class RenmaPharmacyMainBridgePreview extends StatefulWidget {
  const RenmaPharmacyMainBridgePreview({super.key});

  @override
  State<RenmaPharmacyMainBridgePreview> createState() =>
      _RenmaPharmacyMainBridgePreviewState();
}

class _RenmaPharmacyMainBridgePreviewState
    extends State<RenmaPharmacyMainBridgePreview> {
  static const Color _green = Color(0xFF079447);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _red = Color(0xFFE31D1A);

  final SupabaseClient _client = Supabase.instance.client;

  bool _checkingAccess = true;
  bool _pharmacistConfirmed = false;
  bool _openingAction = false;
  bool _loggingOut = false;
  String? _accessError;

  // Pharmacist profile metadata for RENMA Smart Ads pre-fill.
  String? _pharmacyDoctorId;
  String _pharmacyName = '';
  String _pharmacyCity = 'all';
  String _pharmacyPhone = '';
  String _pharmacyAddress = '';
  double? _pharmacyLatitude;
  double? _pharmacyLongitude;

  bool _hasPharmacistSpecialty(Map<String, dynamic>? doctor) {
    if (doctor == null) return false;
    return (doctor['specialty'] ?? '').toString().trim() == 'دەرمانساز' ||
        (doctor['specialty2'] ?? '').toString().trim() == 'دەرمانساز';
  }

  Future<bool> _isCurrentUserPharmacist() async {
    final user = _client.auth.currentUser;
    if (user == null) return false;
    final result = await _client
        .from('doctors')
        .select('specialty, specialty2')
        .eq('profile_id', user.id)
        .maybeSingle();
    return _hasPharmacistSpecialty(result);
  }

  @override
  void initState() {
    super.initState();
    _verifyAccess();
  }

  Future<void> _verifyAccess() async {
    try {
      final verified = await _isCurrentUserPharmacist();
      if (!mounted) return;
      setState(() {
        _pharmacistConfirmed = verified;
        _accessError = verified
            ? null
            : 'ئەم پەڕەیە تەنها بۆ هەژماری تۆمارکراوی دەرمانسازە.';
      });
      if (verified) {
        _loadPharmacyAdMetadata();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pharmacistConfirmed = false;
        _accessError = 'پشکنینی مۆڵەتی دەرمانساز سەرکەوتوو نەبوو: $error';
      });
    } finally {
      if (mounted) setState(() => _checkingAccess = false);
    }
  }

  Future<void> _loadPharmacyAdMetadata() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      final row = await _client
          .from('doctors')
          .select('id, name, city, phone, clinic_address, latitude, longitude')
          .eq('profile_id', user.id)
          .maybeSingle();
      if (row == null || !mounted) return;
      final address = (row['clinic_address'] ?? '').toString().trim();
      setState(() {
        final rawId = (row['id'] ?? '').toString().trim();
        _pharmacyDoctorId = rawId.isEmpty ? null : rawId;
        _pharmacyName = (row['name'] ?? '').toString().trim();
        final city = (row['city'] ?? '').toString().trim();
        _pharmacyCity = city.isEmpty ? 'all' : city;
        _pharmacyPhone = (row['phone'] ?? '').toString().trim();
        _pharmacyAddress = address == 'نۆرینگەی تایبەت' ? '' : address;
        _pharmacyLatitude =
            row['latitude'] is num ? (row['latitude'] as num).toDouble() : null;
        _pharmacyLongitude = row['longitude'] is num
            ? (row['longitude'] as num).toDouble()
            : null;
      });
    } catch (_) {}
  }

  String _pharmacyAuthorName() {
    if (_pharmacyName.isNotEmpty) return _pharmacyName;
    final meta = _client.auth.currentUser?.userMetadata;
    final metaName =
        (meta?['full_name'] ?? meta?['fullName'] ?? '').toString().trim();
    if (metaName.isNotEmpty) return metaName;
    return RenmaSmartAdsService.tr(
      context,
      'دەرمانخانەی RENMA',
      'صيدلية RENMA',
      'RENMA Pharmacy',
    );
  }

  void _publishAd() {
    RenmaSmartAdsService.showPublishAdDialog(
      context,
      authorRole: 'pharmacy',
      authorName: _pharmacyAuthorName(),
      doctorId: _pharmacyDoctorId,
      defaultCategory: 'pharmacies',
      defaultCity: _pharmacyCity,
      defaultPhone: _pharmacyPhone,
      defaultAddress: _pharmacyAddress,
      clinicLatitude: _pharmacyLatitude,
      clinicLongitude: _pharmacyLongitude,
    );
  }

  void _showMyAds() {
    RenmaSmartAdsService.showMyAdsDialog(
      context,
      authorRole: 'pharmacy',
      authorName: _pharmacyAuthorName(),
      doctorId: _pharmacyDoctorId,
      defaultCategory: 'pharmacies',
      defaultCity: _pharmacyCity,
      defaultPhone: _pharmacyPhone,
      defaultAddress: _pharmacyAddress,
    );
  }

  Future<void> _openAdsHub() async {
    if (_loggingOut || _openingAction || !mounted) return;

    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                  child: Row(
                    children: [
                      const Icon(Icons.campaign_outlined, color: _blue),
                      const SizedBox(width: 10),
                      Text(
                        RenmaSmartAdsService.tr(
                          sheetContext,
                          'ڕیکلام',
                          'الإعلانات',
                          'Ads',
                        ),
                        style: const TextStyle(
                          color: _blue,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: _blue,
                  ),
                  title: Text(
                    RenmaSmartAdsService.tr(
                      sheetContext,
                      'بڵاوکردنەوەی ڕیکلام',
                      'نشر إعلان',
                      'Publish Ad',
                    ),
                    style: const TextStyle(
                      color: _blue,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    RenmaSmartAdsService.tr(
                      sheetContext,
                      'ڕیکلامێکی نوێ دروست و بڵاوبکەرەوە',
                      'أنشئ وانشر إعلاناً جديداً',
                      'Create and publish a new ad',
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('publish'),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.manage_accounts_outlined,
                    color: _blue,
                  ),
                  title: Text(
                    RenmaSmartAdsService.tr(
                      sheetContext,
                      'ڕیکلامەکانم',
                      'إعلاناتي',
                      'My Ads',
                    ),
                    style: const TextStyle(
                      color: _blue,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    RenmaSmartAdsService.tr(
                      sheetContext,
                      'ڕیکلامە بڵاوکراوەکان ببینە و بەڕێوەیان بەرە',
                      'عرض وإدارة الإعلانات المنشورة',
                      'View and manage published ads',
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('manage'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || choice == null) return;

    if (choice == 'publish') {
      _publishAd();
    } else if (choice == 'manage') {
      _showMyAds();
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _logout() async {
    if (!mounted || _loggingOut || _openingAction) return;
    setState(() => _loggingOut = true);
    try {
      await _client.auth.signOut();
    } catch (_) {
      try {
        await _client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/login'),
        builder: (_) => LoginScreen(),
      ),
      (route) => false,
    );
  }

  Future<void> _openPrescriptions() async {
    if (_loggingOut || _openingAction || !_pharmacistConfirmed) return;
    setState(() => _openingAction = true);
    try {
      final actor = _client.auth.currentUser?.id;
      final allowed = await _isCurrentUserPharmacist();
      if (!mounted) return;
      if (!allowed || actor == null || _client.auth.currentUser?.id != actor) {
        _notice('مۆڵەتی دەرمانساز پشتڕاست نەکرایەوە.');
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PharmacyWorkflowScreen(
            currentName: _pharmacyAuthorName(),
            isPharmacist: true,
          ),
        ),
      );
    } catch (error) {
      _notice('نەتوانرا ڕەچەتەکان بکرێنەوە: $error');
    } finally {
      if (mounted) setState(() => _openingAction = false);
    }
  }

  Future<void> _openChat() async {
    if (_loggingOut || _openingAction || !_pharmacistConfirmed) return;
    setState(() => _openingAction = true);
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        _notice('هەژمارەکەت چووەتە دەرەوە.');
        return;
      }
      final pharmacistVerified = await _isCurrentUserPharmacist();
      if (!mounted) return;
      if (!pharmacistVerified) {
        _notice('مۆڵەتی دەرمانساز پشتڕاست نەکرایەوە.');
        return;
      }

      final allowed = await _client.rpc(
        'renma_chat_is_pro',
        params: {'p_profile': user.id},
      );
      if (!mounted) return;
      if (allowed != true) {
        _notice('سێرڤەر مۆڵەتی چاتی پیشەیی بۆ ئەم هەژمارە نەداوە.');
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const RenmaProfessionalChatScreen(),
        ),
      );
    } catch (error) {
      _notice('نەتوانرا چات بکرێتەوە: $error');
    } finally {
      if (mounted) setState(() => _openingAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAccess) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_pharmacistConfirmed) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('RENMA HEALTH | دەرمانساز'),
          actions: [
            IconButton(
              onPressed: _loggingOut ? null : _logout,
              tooltip: RenmaSmartAdsService.tr(
                context,
                'چوونەدەرەوە',
                'تسجيل الخروج',
                'Log out',
              ),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _accessError ?? 'مۆڵەتی ئەم پەڕەیە پشتڕاست نەکراوەتەوە.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final busy = _openingAction || _loggingOut;
    return RenmaPharmacyHighDensityDashboard(
      sidebarActionsTitle: RenmaSmartAdsService.tr(
        context,
        'خزمەتگوزارییە پیشەییەکان',
        'الخدمات المهنية',
        'Professional services',
      ),
      showSidebarLabel: RenmaSmartAdsService.tr(
        context,
        'پیشاندانی لیست',
        'إظهار القائمة',
        'Show menu',
      ),
      hideSidebarLabel: RenmaSmartAdsService.tr(
        context,
        'شاردنەوەی لیست',
        'إخفاء القائمة',
        'Hide menu',
      ),
      sidebarActions: [
        RenmaPharmacySidebarAction(
          icon: Icons.forum_outlined,
          label: RenmaSmartAdsService.tr(
            context,
            'چاتی پیشەیی',
            'المحادثة المهنية',
            'Professional chat',
          ),
          color: _green,
          onPressed: busy ? null : _openChat,
        ),
        RenmaPharmacySidebarAction(
          icon: Icons.campaign_outlined,
          label: RenmaSmartAdsService.tr(
            context,
            'ڕیکلام',
            'الإعلانات',
            'Ads',
          ),
          color: _blue,
          onPressed: busy ? null : _openAdsHub,
        ),
      ],
      sidebarBottomActions: [
        RenmaPharmacySidebarAction(
          icon: Icons.receipt_long_rounded,
          label: RenmaSmartAdsService.tr(
            context,
            'ڕەچەتەکانی پزیشک',
            'وصفات الأطباء',
            'Prescriptions',
          ),
          color: _green,
          onPressed: busy ? null : _openPrescriptions,
        ),
        RenmaPharmacySidebarAction(
          icon: Icons.logout_rounded,
          label: RenmaSmartAdsService.tr(
            context,
            'چوونەدەرەوە',
            'تسجيل الخروج',
            'Log out',
          ),
          color: _red,
          onPressed: busy ? null : _logout,
        ),
      ],
    );
  }
}
