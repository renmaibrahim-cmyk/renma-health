import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_pharmacy_live_credit.dart';
import 'renma_pharmacy_live_finance.dart';
import 'renma_pharmacy_live_inventory.dart';
import 'renma_pharmacy_live_pos.dart';
import 'renma_pharmacy_live_profile.dart';
import 'renma_pharmacy_live_purchase.dart';
import 'renma_pharmacy_live_staff.dart';
import 'renma_receipts_archive.dart';

enum RenmaPharmacyView {
  overview,
  pos,
  inventory,
  purchases,
  archive,
  creditSales,
  accounting,
  reports,
  staff,
  profile,
  settings,
}

@immutable
class RenmaPharmacySidebarAction {
  const RenmaPharmacySidebarAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
}

String _trLang(RenmaAppLanguage lang, String ku, String ar, String en) {
  switch (lang) {
    case RenmaAppLanguage.ku:
      return ku;
    case RenmaAppLanguage.ar:
      return ar;
    case RenmaAppLanguage.en:
      return en;
  }
}

/// RENMA Pharmacy dashboard shell.
///
/// Coordinates navigation, localization, global quick search (Ctrl+K),
/// background preloading via IndexedStack, and live stock synchronization
/// across Purchases, Warehouse (Inventory), POS, Archive, and Dashboard Overview.
class RenmaPharmacyHighDensityDashboard extends StatefulWidget {
  const RenmaPharmacyHighDensityDashboard({
    super.key,
    this.sidebarActions = const <RenmaPharmacySidebarAction>[],
    this.sidebarBottomActions = const <RenmaPharmacySidebarAction>[],
    this.sidebarActionsTitle = 'خزمەتگوزارییە پیشەییەکان',
    this.showSidebarLabel = 'پیشاندانی لیست',
    this.hideSidebarLabel = 'شاردنەوەی لیست',
  });

  final List<RenmaPharmacySidebarAction> sidebarActions;
  final List<RenmaPharmacySidebarAction> sidebarBottomActions;
  final String sidebarActionsTitle;
  final String showSidebarLabel;
  final String hideSidebarLabel;

  @override
  State<RenmaPharmacyHighDensityDashboard> createState() =>
      _RenmaPharmacyHighDensityDashboardState();
}

class _RenmaPharmacyHighDensityDashboardState
    extends State<RenmaPharmacyHighDensityDashboard> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _navy2 = Color(0xFF0E52D9);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFE31D1A);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _amber = Color(0xFFB57600);
  static const Color _canvas = Color(0xFFF5F8FD);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF6B7B95);
  static const Color _border = Color(0xFFDCE6F3);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  static const List<RenmaPharmacyView> _preloadOrder = <RenmaPharmacyView>[
    RenmaPharmacyView.pos,
    RenmaPharmacyView.inventory,
    RenmaPharmacyView.purchases,
    RenmaPharmacyView.archive,
    RenmaPharmacyView.accounting,
    RenmaPharmacyView.staff,
    RenmaPharmacyView.creditSales,
    RenmaPharmacyView.profile,
  ];

  RenmaPharmacyView _view = RenmaPharmacyView.overview;
  final Set<RenmaPharmacyView> _mountedViews = <RenmaPharmacyView>{
    RenmaPharmacyView.overview,
  };
  Timer? _preloadTimer;
  int _preloadCursor = 0;
  int _overviewRefreshTick = 0;
  int _posRefreshTick = 0;
  int _inventoryReloadKey = 0;
  int _purchaseRefreshTick = 0;
  int _archiveRefreshTick = 0;

  bool _sidebarVisible = true;
  bool _loggingOut = false;
  String? _pharmacyId;
  String _pharmacyName = 'فارماپڵەس';
  String _pharmacyCurrency = 'IQD';
  String _pharmacyRole = '';
  String? _pharmacyImageUrl;
  String _pharmacistCode = '';

  @override
  void initState() {
    super.initState();
    _loadPharmacyName();
    _startBackgroundPreload();
  }

  @override
  void dispose() {
    _preloadTimer?.cancel();
    super.dispose();
  }

  void _startBackgroundPreload() {
    User? currentUser;
    try {
      currentUser = Supabase.instance.client.auth.currentUser;
    } catch (_) {
      currentUser = null;
    }
    if (currentUser == null) return;

    _preloadTimer?.cancel();
    _preloadTimer = Timer(const Duration(milliseconds: 550), _preloadNextView);
  }

  void _preloadNextView() {
    if (!mounted || _loggingOut) return;
    while (_preloadCursor < _preloadOrder.length &&
        _mountedViews.contains(_preloadOrder[_preloadCursor])) {
      _preloadCursor++;
    }
    if (_preloadCursor >= _preloadOrder.length) return;

    final nextView = _preloadOrder[_preloadCursor++];
    setState(() => _mountedViews.add(nextView));

    if (_preloadCursor < _preloadOrder.length) {
      _preloadTimer =
          Timer(const Duration(milliseconds: 350), _preloadNextView);
    }
  }

  Future<void> _loadPharmacyName() async {
    String? pharmacyId;
    String? pharmacyName;
    String? currency;
    String? staffRole;

    try {
      final raw =
          await Supabase.instance.client.rpc('renma_pharmacy_profit_context_v1');
      if (raw is List && raw.isNotEmpty && raw.first is Map) {
        final row = Map<String, dynamic>.from(raw.first as Map);
        pharmacyId = (row['pharmacy_id'] ?? '').toString().trim();
        pharmacyName = (row['pharmacy_name'] ?? '').toString().trim();
        currency = (row['base_currency_code'] ?? '').toString().trim();
        staffRole = (row['staff_role'] ?? '').toString().trim();
      }
    } catch (_) {
      try {
        final raw =
            await Supabase.instance.client.rpc('renma_pharmacy_pos_context_v1');
        if (raw is List && raw.isNotEmpty && raw.first is Map) {
          final row = Map<String, dynamic>.from(raw.first as Map);
          pharmacyId = (row['pharmacy_id'] ?? '').toString().trim();
          pharmacyName = (row['pharmacy_name'] ?? '').toString().trim();
          currency = (row['base_currency_code'] ?? '').toString().trim();
          staffRole = (row['staff_role'] ?? '').toString().trim();
        }
      } catch (_) {}
    }

    if (mounted && (pharmacyId ?? '').isNotEmpty) {
      setState(() {
        _pharmacyId = pharmacyId;
        if ((pharmacyName ?? '').isNotEmpty) {
          _pharmacyName = pharmacyName!;
        }
        if ((currency ?? '').isNotEmpty) {
          _pharmacyCurrency = currency!;
        }
        if ((staffRole ?? '').isNotEmpty) {
          _pharmacyRole = staffRole!;
        }
      });
    }

    String? signedImageUrl;
    if ((pharmacyId ?? '').isNotEmpty) {
      try {
        final raw = await Supabase.instance.client.rpc(
          'renma_pharmacy_profile_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        );
        if (raw is Map) {
          final profile = Map<String, dynamic>.from(raw);
          final imagePath = (profile['image_path'] ?? '').toString().trim();
          if (imagePath.isNotEmpty) {
            signedImageUrl = await Supabase.instance.client.storage
                .from('renma-pharmacy-profile')
                .createSignedUrl(imagePath, 60 * 60);
          }
        }
      } catch (_) {}
    }

    String pharmacistCode = '';
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final docRow = await Supabase.instance.client
            .from('doctors')
            .select('provider_code')
            .eq('profile_id', user.id)
            .maybeSingle();
        pharmacistCode = (docRow?['provider_code'] ?? '').toString().trim();
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      if ((pharmacyName ?? '').isNotEmpty) {
        _pharmacyName = pharmacyName!;
      }
      _pharmacyImageUrl = signedImageUrl;
      if (pharmacistCode.isNotEmpty) {
        _pharmacistCode = pharmacistCode;
      }
    });
  }

  void _openView(RenmaPharmacyView view) {
    final target = view == RenmaPharmacyView.reports
        ? RenmaPharmacyView.accounting
        : view;
    final returningToOverview = target == RenmaPharmacyView.overview &&
        _view != RenmaPharmacyView.overview;
    setState(() {
      _mountedViews.add(target);
      _view = target;
      if (target == RenmaPharmacyView.archive) {
        _archiveRefreshTick++;
      }
      if (returningToOverview) {
        _overviewRefreshTick++;
      }
    });
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleLogout(VoidCallback? externalOnPressed) async {
    if (_loggingOut) return;
    _preloadTimer?.cancel();
    setState(() => _loggingOut = true);

    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}

    if (externalOnPressed != null) {
      try {
        externalOnPressed();
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }

    if (!mounted) return;
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    if (rootNavigator.canPop()) {
      rootNavigator.popUntil((route) => route.isFirst);
    }

    if (mounted) {
      setState(() => _loggingOut = false);
    }
  }

  String _pageTitle(RenmaPharmacyView view, RenmaAppLanguage lang) {
    switch (view) {
      case RenmaPharmacyView.overview:
        return _trLang(lang, 'داشبۆرد', 'لوحة التحكم', 'Dashboard');
      case RenmaPharmacyView.pos:
        return _trLang(lang, 'فرۆشتن (POS)', 'المبيعات (POS)', 'Sales (POS)');
      case RenmaPharmacyView.inventory:
        return _trLang(lang, 'کۆگا', 'المخزون', 'Inventory');
      case RenmaPharmacyView.purchases:
        return _trLang(lang, 'کڕین و داخڵکردن', 'المشتريات والإدخال', 'Purchases');
      case RenmaPharmacyView.archive:
        return _trLang(lang, 'ئەرشیف', 'الأرشيف', 'Archive');
      case RenmaPharmacyView.creditSales:
        return _trLang(lang, 'فرۆشتنی قەرز', 'المبيعات الآجلة', 'Credit Sales');
      case RenmaPharmacyView.accounting:
      case RenmaPharmacyView.reports:
        return _trLang(
          lang,
          'دارایی و ڕاپۆرت',
          'المالية والتقارير',
          'Finance & Reports',
        );
      case RenmaPharmacyView.staff:
        return _trLang(lang, 'فرۆشیار / ستاف', 'الموظفون', 'Staff');
      case RenmaPharmacyView.profile:
        return _trLang(
          lang,
          'دەرمانخانە / پرۆفایل',
          'ملف الصيدلية',
          'Pharmacy Profile',
        );
      case RenmaPharmacyView.settings:
        return _trLang(lang, 'ڕێکخستنەکان', 'الإعدادات', 'Settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final langController = context
        .dependOnInheritedWidgetOfExactType<RenmaLanguageScope>()
        ?.notifier;
    final lang = langController?.language ?? RenmaAppLanguage.ku;

    return Directionality(
      textDirection: lang.textDirection,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              _openQuickSearch(lang),
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
              _openQuickSearch(lang),
        },
        child: Focus(
          autofocus: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final desktop = constraints.maxWidth >= 1080;

              return Scaffold(
                key: _scaffoldKey,
                backgroundColor: _canvas,
                drawer: desktop
                    ? null
                    : Drawer(
                        width: 300,
                        child: _sidebar(lang),
                      ),
                body: Column(
                  children: <Widget>[
                    _topBar(desktop, lang, langController),
                    Expanded(
                      child: Stack(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              if (desktop && _sidebarVisible)
                                SizedBox(
                                  width: 300,
                                  child: _sidebar(lang),
                                ),
                              Expanded(
                                child: _cachedContentStack(lang),
                              ),
                            ],
                          ),
                          if (desktop)
                            PositionedDirectional(
                              start: _sidebarVisible ? 286 : 8,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: _sidebarMiddleToggle(lang),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openQuickSearch(RenmaAppLanguage lang) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _RenmaQuickSearchDialog(
        lang: lang,
        pharmacyId: _pharmacyId,
        onOpenView: (view) {
          Navigator.of(dialogContext).pop();
          _openView(view);
        },
      ),
    );
  }

  Widget _quickSearchButton(bool desktop, RenmaAppLanguage lang) {
    return Tooltip(
      message: _trLang(
        lang,
        'گەڕانی خێرا (Ctrl+K)',
        'بحث سريع (Ctrl+K)',
        'Quick Search (Ctrl+K)',
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _openQuickSearch(lang),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.search_rounded, color: _navy, size: 23),
                if (desktop) ...<Widget>[
                  const SizedBox(width: 7),
                  Text(
                    _trLang(lang, 'گەڕانی خێرا', 'بحث سريع', 'Quick Search'),
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF1FF),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: const Color(0xFFC5D8FA)),
                    ),
                    child: const Text(
                      'Ctrl+K',
                      style: TextStyle(
                        color: _navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pharmacyAvatar({double size = 48}) {
    final imageUrl = _pharmacyImageUrl;

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF00A875),
        borderRadius: BorderRadius.circular(14),
      ),
      child: imageUrl == null || imageUrl.isEmpty
          ? Icon(
              Icons.local_pharmacy_rounded,
              color: Colors.white,
              size: size * .56,
            )
          : Image.network(
              imageUrl,
              key: ValueKey<String>(imageUrl),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                Icons.local_pharmacy_rounded,
                color: Colors.white,
                size: size * .56,
              ),
            ),
    );
  }

  Widget _topBar(
    bool desktop,
    RenmaAppLanguage lang,
    RenmaLanguageController? langController,
  ) {
    return Container(
      height: 100,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 10),
      decoration: const BoxDecoration(
        color: _navy,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x24071F73),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: _navy, width: 1.6),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openView(RenmaPharmacyView.profile),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _pharmacyAvatar(),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 190),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _pharmacyName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _navy,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'RENMA Pharmacy',
                            style: TextStyle(
                              color: _green,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_pharmacistCode.isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            Tooltip(
              message: _trLang(
                lang,
                'کۆدی دەرمانساز — کلیک بکە بۆ کۆپیکردن و ناردنی بۆ پزیشکەکان',
                'رمز الصيدلي — اضغط للنسخ وإرساله للأطباء',
                'Pharmacist code — tap to copy and share with doctors',
              ),
              child: Material(
                color: Colors.white.withValues(alpha: 0.14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _pharmacistCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _trLang(
                            lang,
                            'کۆدی دەرمانساز ($_pharmacistCode) کۆپی کرا ✓',
                            'تم نسخ رمز الصيدلي ($_pharmacistCode) ✓',
                            'Pharmacist code ($_pharmacistCode) copied ✓',
                          ),
                        ),
                        backgroundColor: _green,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.badge_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _trLang(
                                lang,
                                'کۆدی دەرمانساز',
                                'رمز الصيدلي',
                                'Pharmacist Code',
                              ),
                              style: const TextStyle(
                                color: Color(0xFFD6E5FF),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _pharmacistCode,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.copy_rounded,
                          color: Colors.white70,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          if (!desktop) ...<Widget>[
            _headerIconButton(
              icon: Icons.menu_rounded,
              tooltip: widget.showSidebarLabel,
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            const SizedBox(width: 8),
          ],
          const SizedBox(width: 14),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: lang.textDirection == TextDirection.rtl,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: desktop ? TextDirection.ltr : null,
                  children: <Widget>[
                    if (desktop) ...<Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.health_and_safety_outlined,
                            color: Colors.white,
                            size: 42,
                          ),
                          const SizedBox(width: 10),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Text(
                                'Renma Health',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _trLang(
                                  lang,
                                  'سیستەمی بەڕێوەبردنی دەرمانخانە',
                                  'نظام إدارة الصيدلية',
                                  'Pharmacy Management System',
                                ),
                                style: const TextStyle(
                                  color: Color(0xFFD6E5FF),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(width: 18),
                      _quickSearchButton(true, lang),
                      const SizedBox(width: 8),
                      _languageButton(lang, langController),
                      const SizedBox(width: 6),
                      ...widget.sidebarActions.map(
                        (action) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _headerAction(action),
                        ),
                      ),
                    ] else ...<Widget>[
                      ...widget.sidebarActions.map(
                        (action) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _headerAction(action),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _quickSearchButton(false, lang),
                      const SizedBox(width: 4),
                      _languageButton(lang, langController),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarMiddleToggle(RenmaAppLanguage lang) {
    final isRtl = lang.textDirection == TextDirection.rtl;
    final icon = _sidebarVisible
        ? (isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded)
        : (isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded);

    return Tooltip(
      message: _sidebarVisible
          ? widget.hideSidebarLabel
          : widget.showSidebarLabel,
      child: Material(
        color: Colors.white,
        elevation: 5,
        shadowColor: const Color(0x24071F73),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: () => setState(() => _sidebarVisible = !_sidebarVisible),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 28,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _navy, width: 1.4),
            ),
            child: Icon(icon, color: _navy, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _headerIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: _navy, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _headerAction(RenmaPharmacySidebarAction action) {
    final enabled = action.onPressed != null;
    final iconColor = action.color ?? _navy;

    return Tooltip(
      message: action.label,
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: action.onPressed,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(minWidth: 54),
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(action.icon, color: iconColor, size: 23),
                  if (action.label.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(width: 7),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(
                        action.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _languageButton(
    RenmaAppLanguage currentLang,
    RenmaLanguageController? langController,
  ) {
    return PopupMenuButton<RenmaAppLanguage>(
      tooltip: _trLang(currentLang, 'زمان', 'اللغة', 'Language'),
      enabled: langController != null,
      initialValue: currentLang,
      onSelected: (selected) => langController?.setLanguage(selected),
      itemBuilder: (context) => RenmaAppLanguage.values.map((lang) {
        final isSelected = lang == currentLang;
        return PopupMenuItem<RenmaAppLanguage>(
          value: lang,
          child: Row(
            children: <Widget>[
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 18,
                color: isSelected ? _green : _muted,
              ),
              const SizedBox(width: 8),
              Text(
                lang.displayName,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                  color: isSelected ? _navy : _ink,
                ),
              ),
            ],
          ),
        );
      }).toList(growable: false),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.language_rounded, color: _navy, size: 24),
            const SizedBox(width: 8),
            Text(
              currentLang.displayName,
              style: const TextStyle(
                color: _navy,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, color: _navy),
          ],
        ),
      ),
    );
  }

  Widget _cachedContentStack(RenmaAppLanguage lang) {
    return IndexedStack(
      index: _view.index,
      children: RenmaPharmacyView.values.map((view) {
        if (!_mountedViews.contains(view)) {
          return const SizedBox.shrink();
        }
        final active = view == _view;
        return TickerMode(
          enabled: active,
          child: ExcludeFocus(
            excluding: !active,
            child: _viewContent(view, lang),
          ),
        );
      }).toList(growable: false),
    );
  }

  Widget _viewContent(RenmaPharmacyView view, RenmaAppLanguage lang) {
    switch (view) {
      case RenmaPharmacyView.overview:
        return _RenmaDashboardOverview(
          key: const PageStorageKey<String>('renma-dashboard-overview'),
          lang: lang,
          onOpenView: _openView,
          initialPharmacyId: _pharmacyId,
          initialPharmacyName: _pharmacyName,
          initialCurrency: _pharmacyCurrency,
          initialStaffRole: _pharmacyRole,
          refreshTick: _overviewRefreshTick,
        );

      case RenmaPharmacyView.pos:
        return RenmaPharmacyLivePos(
          key: const PageStorageKey<String>('renma-live-pos'),
          refreshTick: _posRefreshTick,
          onSaleCompleted: () {
            if (!mounted) return;
            setState(() {
              _inventoryReloadKey++;
              _purchaseRefreshTick++;
              _archiveRefreshTick++;
              _overviewRefreshTick++;
            });
          },
        );

      case RenmaPharmacyView.inventory:
        return RenmaPharmacyLiveInventory(
          key: const PageStorageKey<String>('renma-live-inventory'),
          initialPharmacyId: _pharmacyId,
          initialPharmacyName: _pharmacyName,
          refreshTick: _inventoryReloadKey,
        );

      case RenmaPharmacyView.purchases:
        return RenmaPharmacyLivePurchase(
          key: const PageStorageKey<String>('renma-live-purchase'),
          refreshTick: _purchaseRefreshTick,
          onPurchaseCompleted: () {
            if (!mounted) return;
            setState(() {
              _inventoryReloadKey++;
              _posRefreshTick++;
              _archiveRefreshTick++;
              _overviewRefreshTick++;
            });
          },
          onOpenInventory: () => _openView(RenmaPharmacyView.inventory),
        );

      case RenmaPharmacyView.archive:
        return SingleChildScrollView(
          key: const PageStorageKey<String>('renma-receipts-archive'),
          padding: const EdgeInsets.all(14),
          child: RenmaReceiptsArchiveSection(
            client: Supabase.instance.client,
            pharmacyId: _pharmacyId,
            lang: lang,
            currency: _pharmacyCurrency,
            refreshTick: _archiveRefreshTick,
          ),
        );

      case RenmaPharmacyView.accounting:
      case RenmaPharmacyView.reports:
        return const RenmaPharmacyLiveFinance(
          key: PageStorageKey<String>('renma-live-accounting'),
          showHistory: true,
        );

      case RenmaPharmacyView.profile:
        return RenmaPharmacyLiveProfile(
          key: const PageStorageKey<String>('renma-live-profile'),
          initialPharmacyId: _pharmacyId,
          onPharmacyNameChanged: (name) {
            if (mounted && name.trim().isNotEmpty) {
              setState(() => _pharmacyName = name.trim());
            }
          },
          onPharmacyImageChanged: (imageUrl) {
            if (mounted) {
              setState(() => _pharmacyImageUrl = imageUrl);
            }
          },
        );

      case RenmaPharmacyView.staff:
        return RenmaPharmacyLiveStaff(
          key: const PageStorageKey<String>('renma-live-staff'),
          initialPharmacyId: _pharmacyId,
          onOpenFinance: () => _openView(RenmaPharmacyView.accounting),
        );

      case RenmaPharmacyView.creditSales:
        return RenmaPharmacyLiveCredit(
          key: const PageStorageKey<String>('renma-live-credit'),
          initialPharmacyId: _pharmacyId,
        );

      case RenmaPharmacyView.settings:
        return _notLiveYet(view, lang);
    }
  }

  Widget _notLiveYet(RenmaPharmacyView view, RenmaAppLanguage lang) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 650),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x10071F73),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.construction_rounded,
              color: _blue,
              size: 50,
            ),
            const SizedBox(height: 14),
            Text(
              _pageTitle(view, lang),
              style: const TextStyle(
                color: _ink,
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              _trLang(
                lang,
                'ئەم بەشە هێشتا LIVE نەکراوە. بەشە LIVE ـەکانی پێشوو بەبێ دەستکاری هەر بەردەوامن.',
                'هذا القسم غير مفعل بعد. الأقسام المفعلة السابقة تعمل دون تغيير.',
                'This section is not live yet. Existing live modules continue to work normally.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _muted,
                fontSize: 13,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebar(RenmaAppLanguage lang) {
    final chevron = lang.textDirection == TextDirection.rtl
        ? Icons.chevron_left_rounded
        : Icons.chevron_right_rounded;

    return Container(
      color: const Color(0xFFF8FAFE),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(height: 4),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                children: <Widget>[
                  _navItem(
                    RenmaPharmacyView.overview,
                    Icons.grid_view_rounded,
                    _trLang(lang, 'داشبۆرد', 'لوحة التحكم', 'Dashboard'),
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.pos,
                    Icons.point_of_sale_rounded,
                    _trLang(lang, 'فرۆشتن (POS)', 'المبيعات (POS)', 'Sales (POS)'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.purchases,
                    Icons.shopping_cart_outlined,
                    _trLang(lang, 'کڕین و داخڵکردن', 'المشتريات والإدخال', 'Purchases'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.archive,
                    Icons.archive_rounded,
                    _trLang(lang, 'ئەرشیف', 'الأرشيف', 'Archive'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.inventory,
                    Icons.warehouse_outlined,
                    _trLang(lang, 'کۆگا', 'المخزون', 'Inventory'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.staff,
                    Icons.groups_2_outlined,
                    _trLang(lang, 'فرۆشیار / ستاف', 'الموظفون', 'Staff'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.creditSales,
                    Icons.credit_score_rounded,
                    _trLang(lang, 'فرۆشتنی قەرز', 'المبيعات الآجلة', 'Credit Sales'),
                    live: true,
                    chevron: chevron,
                  ),
                  _navItem(
                    RenmaPharmacyView.accounting,
                    Icons.account_balance_wallet_outlined,
                    _trLang(
                      lang,
                      'دارایی و ڕاپۆرت',
                      'المالية والتقارير',
                      'Finance & Reports',
                    ),
                    live: true,
                    chevron: chevron,
                  ),
                  const SizedBox(height: 4),
                  const Divider(height: 1, color: _border),
                  const SizedBox(height: 4),
                  ...widget.sidebarBottomActions
                      .where((action) => action.icon != Icons.logout_rounded)
                      .map((a) => _externalSidebarAction(a, chevron, lang)),
                  _sidebarLocalAction(
                    icon: Icons.arrow_back_rounded,
                    label: _trLang(lang, 'گەڕانەوە', 'رجوع', 'Back'),
                    chevron: chevron,
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      if (navigator.canPop()) {
                        navigator.pop();
                      } else {
                        _openView(RenmaPharmacyView.overview);
                      }
                    },
                  ),
                  ...widget.sidebarBottomActions
                      .where((action) => action.icon == Icons.logout_rounded)
                      .map((a) => _externalSidebarAction(a, chevron, lang)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(
    RenmaPharmacyView view,
    IconData icon,
    String label, {
    bool live = false,
    required IconData chevron,
  }) {
    final selected = _view == view;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => _openView(view),
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: selected
                  ? const LinearGradient(
                      colors: <Color>[_navy2, _navy],
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                    )
                  : null,
              color: selected ? null : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _navy, width: 1.4),
              boxShadow: selected
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x260E52D9),
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ]
                  : const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x08071F73),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 24, color: selected ? Colors.white : _navy),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF111111),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (live)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: .16)
                          : const Color(0xFFEAF8EF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'LIVE',
                      style: TextStyle(
                        color: selected ? Colors.white : _green,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  )
                else
                  Icon(chevron, color: selected ? Colors.white : _navy),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebarLocalAction({
    required IconData icon,
    required String label,
    required IconData chevron,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: _navy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _navy, width: 1.4),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: <Widget>[
                Icon(icon, color: Colors.white, size: 24),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Icon(chevron, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _externalSidebarAction(
    RenmaPharmacySidebarAction action,
    IconData chevron,
    RenmaAppLanguage lang,
  ) {
    final isLogout = action.icon == Icons.logout_rounded;
    final color = isLogout ? _red : (action.color ?? _navy);
    final label = isLogout &&
            (action.label.trim().isEmpty || action.label.trim() == 'چوونەدەرەوە')
        ? _trLang(lang, 'چوونەدەرەوە', 'تسجيل الخروج', 'Logout')
        : action.label;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: isLogout ? _red : const Color(0xFFE8F1FF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: isLogout ? _red : _navy, width: 1.4),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isLogout
              ? (_loggingOut ? null : () => _handleLogout(action.onPressed))
              : action.onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: <Widget>[
                if (isLogout && _loggingOut)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(
                    action.icon,
                    color: isLogout ? Colors.white : color,
                    size: 24,
                  ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isLogout ? Colors.white : const Color(0xFF111111),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Icon(chevron, color: isLogout ? Colors.white : color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// LIVE DASHBOARD OVERVIEW
// ============================================================================

class _RenmaDashboardOverview extends StatefulWidget {
  const _RenmaDashboardOverview({
    super.key,
    required this.lang,
    required this.onOpenView,
    this.initialPharmacyId,
    this.initialPharmacyName,
    this.initialCurrency,
    this.initialStaffRole,
    this.refreshTick = 0,
  });

  final RenmaAppLanguage lang;
  final ValueChanged<RenmaPharmacyView> onOpenView;
  final String? initialPharmacyId;
  final String? initialPharmacyName;
  final String? initialCurrency;
  final String? initialStaffRole;
  final int refreshTick;

  @override
  State<_RenmaDashboardOverview> createState() =>
      _RenmaDashboardOverviewState();
}

class _RenmaDashboardOverviewState extends State<_RenmaDashboardOverview> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _navy2 = Color(0xFF0E52D9);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFE31D1A);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _amber = Color(0xFFB57600);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF6B7B95);
  static const Color _border = Color(0xFFDCE6F3);

  final SupabaseClient _client = Supabase.instance.client;

  bool _loading = true;
  bool _hasLoadedOnce = false;
  bool _refreshing = false;
  String? _error;

  String? _cachedPharmacyId;
  String _pharmacyName = '';
  String _currency = 'IQD';
  String _staffRole = '';

  bool _canViewProfit = false;
  int _totalSales = 0;
  int _totalPurchases = 0;
  int _netProfit = 0;

  List<Map<String, dynamic>> _catalog = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _sales = const <Map<String, dynamic>>[];

  RenmaAppLanguage get _lang => widget.lang;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _RenmaDashboardOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick &&
        _hasLoadedOnce &&
        !_loading &&
        !_refreshing) {
      _load(silent: true);
    }
  }

  List<Map<String, dynamic>> _rows(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
  }

  Future<dynamic> _safeRpc(
    String fn, {
    Map<String, dynamic>? params,
  }) async {
    try {
      return await _client.rpc(fn, params: params);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    final showFullSpinner = !silent || !_hasLoadedOnce;

    setState(() {
      if (showFullSpinner) {
        _loading = true;
        _error = null;
      } else {
        _refreshing = true;
      }
    });

    try {
      var pharmacyId = (_cachedPharmacyId ?? widget.initialPharmacyId ?? '').trim();
      var pharmacyName = _pharmacyName.isNotEmpty
          ? _pharmacyName
          : (widget.initialPharmacyName ?? '').trim();
      var currency = _currency.isNotEmpty
          ? _currency
          : ((widget.initialCurrency ?? '').trim().isEmpty
              ? 'IQD'
              : widget.initialCurrency!.trim());
      var staffRole = _staffRole.isNotEmpty
          ? _staffRole
          : (widget.initialStaffRole ?? '').trim();

      if (pharmacyId.isEmpty) {
        final contextRaw = await _client.rpc('renma_pharmacy_profit_context_v1');
        final contexts = _rows(contextRaw);

        if (contexts.isEmpty) {
          throw StateError(
            _trLang(
              _lang,
              'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
              'لم يتم العثور على صيدلية نشطة.',
              'No active pharmacy found.',
            ),
          );
        }

        final contextRow = contexts.first;
        pharmacyId = (contextRow['pharmacy_id'] ?? '').toString().trim();
        pharmacyName = (contextRow['pharmacy_name'] ?? '').toString().trim();
        currency = (contextRow['base_currency_code'] ?? 'IQD').toString().trim();
        staffRole = (contextRow['staff_role'] ?? '').toString().trim();
      }

      if (pharmacyId.isEmpty) {
        throw StateError('Pharmacy id is empty.');
      }

      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final sevenDaysStart = DateTime(now.year, now.month, now.day)
          .subtract(const Duration(days: 6));

      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _client.rpc(
          'renma_pharmacy_pos_catalog_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_search': null,
            'p_limit': 200,
            'p_offset': 0,
          },
        ),
        _safeRpc(
          'renma_pharmacy_profit_access_status_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        ),
        _safeRpc(
          'renma_pharmacy_sales_history_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_from': monthStart.toUtc().toIso8601String(),
            'p_to': now.toUtc().toIso8601String(),
            'p_limit': 200,
            'p_offset': 0,
          },
        ),
        _safeRpc(
          'renma_pharmacy_purchases_history_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_supplier_id': null,
            'p_from': monthStart.toUtc().toIso8601String(),
            'p_to': now.toUtc().toIso8601String(),
            'p_limit': 200,
            'p_offset': 0,
          },
        ),
        _safeRpc(
          'renma_pharmacy_profit_loss_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_from': _date(monthStart),
            'p_to': _date(now),
          },
        ),
      ]);

      final catalog = _rows(results[0]);

      final accessRows = _rows(results[1]);
      var canViewProfit =
          accessRows.isNotEmpty && accessRows.first['can_view_profit'] == true;

      final sales = _rows(results[2]);
      final totalSales = sales.fold<int>(
        0,
        (sum, row) => sum + _asInt(row['net_sales_after_returns_base_minor']),
      );

      final purchases = _rows(results[3]);
      final totalPurchases = purchases.fold<int>(
        0,
        (sum, row) =>
            sum + _asInt(row['net_inventory_cost_after_returns_base_minor']),
      );

      int netProfit = 0;
      if (canViewProfit) {
        final profitRows = _rows(results[4]);
        if (profitRows.isNotEmpty) {
          netProfit = _asInt(profitRows.first['period_net_profit_base_minor']);
        } else if (results[4] == null) {
          canViewProfit = false;
        }
      }

      final recentSales = sales.where((row) {
        final created = DateTime.tryParse((row['created_at'] ?? '').toString());
        if (created == null) return false;
        return !created.toLocal().isBefore(sevenDaysStart);
      }).toList(growable: false);

      if (!mounted) return;

      setState(() {
        _cachedPharmacyId = pharmacyId;
        _pharmacyName = pharmacyName;
        _currency = currency;
        _staffRole = staffRole;
        _canViewProfit = canViewProfit;
        _catalog = catalog;
        _sales = recentSales;
        _totalSales = totalSales;
        _totalPurchases = totalPurchases;
        _netProfit = netProfit;
        _hasLoadedOnce = true;
        _loading = false;
        _refreshing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        if (!_hasLoadedOnce) {
          _error =
              '${_trLang(_lang, 'داشبۆرد نەکرایەوە', 'تعذر فتح لوحة التحكم', 'Could not load dashboard')}: $error';
        }
      });
    }
  }

  String _date(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }

  String _money(num value) {
    if (_currency == 'IQD') {
      return '${_formatNumber(value)} IQD';
    }
    return '${(value / 100).toStringAsFixed(2)} $_currency';
  }

  String _formatNumber(num value) {
    final negative = value < 0;
    final raw = value.abs().round().toString();
    final out = StringBuffer();

    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        out.write(',');
      }
      out.write(raw[i]);
    }

    return '${negative ? '-' : ''}${out.toString()}';
  }

  int _availablePackages(Map<String, dynamic> row) =>
      _asInt(row['available_packages']);

  int _availableUnits(Map<String, dynamic> row) =>
      _asInt(row['available_units']);

  List<Map<String, dynamic>> get _allLowStock {
    final items = _catalog
        .where((row) => _availablePackages(row) <= 10)
        .toList(growable: false);
    items.sort(
      (a, b) => _availablePackages(a).compareTo(_availablePackages(b)),
    );
    return items;
  }

  List<Map<String, dynamic>> get _lowStock =>
      _allLowStock.take(5).toList(growable: false);

  int get _totalAvailablePackages {
    return _catalog.fold<int>(0, (sum, row) => sum + _availablePackages(row));
  }

  List<_DonutItem> get _stockDistribution {
    final rows = [..._catalog];
    rows.sort((a, b) => _availableUnits(b).compareTo(_availableUnits(a)));

    final top = rows.take(4).toList(growable: false);
    final total = top.fold<int>(
      0,
      (sum, row) {
        final value = _availableUnits(row);
        return sum + (value > 0 ? value : 0);
      },
    );

    if (total <= 0) return const <_DonutItem>[];

    const colors = <Color>[
      Color(0xFF1268E8),
      Color(0xFF37BE61),
      Color(0xFFFFA000),
      Color(0xFF6D4DF6),
    ];

    return List<_DonutItem>.generate(top.length, (index) {
      final row = top[index];
      final units = math.max(0, _availableUnits(row));
      final tradeName = (row['trade_name'] ??
              _trLang(_lang, 'دەرمان', 'دواء', 'Medicine'))
          .toString();

      return _DonutItem(
        label: tradeName,
        value: units.toDouble(),
        color: colors[index % colors.length],
      );
    });
  }

  List<_DailyPoint> get _sevenDaySales {
    final today = DateTime.now();
    final days = List<DateTime>.generate(
      7,
      (index) => DateTime(today.year, today.month, today.day)
          .subtract(Duration(days: 6 - index)),
    );

    final totals = <String, int>{for (final day in days) _date(day): 0};

    for (final row in _sales) {
      final parsed = DateTime.tryParse((row['created_at'] ?? '').toString());
      if (parsed == null) continue;
      final local = parsed.toLocal();
      final key = _date(DateTime(local.year, local.month, local.day));
      if (!totals.containsKey(key)) continue;

      totals[key] = (totals[key] ?? 0) +
          _asInt(row['net_sales_after_returns_base_minor']);
    }

    return days
        .map(
          (day) => _DailyPoint(
            label: _weekday(day.weekday),
            value: (totals[_date(day)] ?? 0).toDouble(),
          ),
        )
        .toList(growable: false);
  }

  String _weekday(int weekday) {
    final index = (weekday - 1).clamp(0, 6).toInt();
    switch (_lang) {
      case RenmaAppLanguage.ku:
        const ku = <String>[
          'دووشەممە',
          'سێشەممە',
          'چوارشەممە',
          'پێنجشەممە',
          'هەینی',
          'شەممە',
          'یەکشەممە',
        ];
        return ku[index];
      case RenmaAppLanguage.ar:
        const ar = <String>[
          'الإثنين',
          'الثلاثاء',
          'الأربعاء',
          'الخميس',
          'الجمعة',
          'السبت',
          'الأحد',
        ];
        return ar[index];
      case RenmaAppLanguage.en:
        const en = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return en[index];
    }
  }

  List<Map<String, dynamic>> get _recentSales {
    final rows = [..._sales];
    rows.sort((a, b) {
      final ad = DateTime.tryParse((a['created_at'] ?? '').toString());
      final bd = DateTime.tryParse((b['created_at'] ?? '').toString());
      return (bd ?? DateTime(1970)).compareTo(ad ?? DateTime(1970));
    });
    return rows.take(4).toList(growable: false);
  }

  DateTime? _parseDateOnly(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed.replaceAll('/', '-'));
    if (parsed == null) return null;
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return DateTime(local.year, local.month, local.day);
  }

  _ExpirySummary get _expirySummary {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    var expiredCount = 0;
    var days30Count = 0;
    var days60Count = 0;
    var days90Count = 0;
    final soonest = <_ExpiryAlertItem>[];

    for (final row in _catalog) {
      final rawExpiry = (row['next_expiry_date'] ?? '').toString().trim();
      final expiry = _parseDateOnly(rawExpiry);
      if (expiry == null) continue;

      final daysLeft = expiry.difference(today).inDays;
      if (daysLeft < 0) {
        expiredCount++;
      } else if (daysLeft <= 30) {
        days30Count++;
      } else if (daysLeft <= 60) {
        days60Count++;
      } else if (daysLeft <= 90) {
        days90Count++;
      } else {
        continue;
      }

      soonest.add(
        _ExpiryAlertItem(
          tradeName: (row['trade_name'] ??
                  _trLang(_lang, 'دەرمان', 'دواء', 'Medicine'))
              .toString(),
          expiryText: rawExpiry,
          availablePackages: _availablePackages(row),
          daysLeft: daysLeft,
        ),
      );
    }

    soonest.sort((a, b) {
      final cmp = a.daysLeft.compareTo(b.daysLeft);
      if (cmp != 0) return cmp;
      return a.tradeName.toLowerCase().compareTo(b.tradeName.toLowerCase());
    });

    return _ExpirySummary(
      expiredCount: expiredCount,
      days30Count: days30Count,
      days60Count: days60Count,
      days90Count: days90Count,
      urgentItems: soonest.take(4).toList(growable: false),
    );
  }

  Color _expiryColor(int daysLeft) {
    if (daysLeft <= 30) return _red;
    if (daysLeft <= 60) return _orange;
    return _amber;
  }

  Color _expirySurface(int daysLeft) {
    if (daysLeft < 0) return const Color(0xFFFEECEB);
    if (daysLeft <= 30) return const Color(0xFFFFEFEF);
    if (daysLeft <= 60) return const Color(0xFFFFF3E6);
    return const Color(0xFFFFF8E1);
  }

  String _expiryDaysLabel(int daysLeft) {
    if (daysLeft < 0) {
      final ago = daysLeft.abs();
      return _trLang(
        _lang,
        'بەسەرچوو ($ago ڕۆژ)',
        'منتهي (منذ $ago يوم)',
        'Expired (${ago}d)',
      );
    }
    if (daysLeft == 0) {
      return _trLang(_lang, 'ئەمڕۆ بەسەردەچێت', 'ينتهي اليوم', 'Expires today');
    }
    return _trLang(
      _lang,
      '$daysLeft ڕۆژ ماوە',
      'متبقي $daysLeft يوم',
      '${daysLeft}d left',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 680),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(26),
          decoration: _whiteCardDecoration(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline_rounded, color: _red, size: 46),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(
                  _trLang(_lang, 'دووبارە هەوڵ بدە', 'حاول مرة أخرى', 'Retry'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 26),
        children: <Widget>[
          _overviewHeader(),
          const SizedBox(height: 14),
          _kpiGrid(),
          const SizedBox(height: 14),
          _expiryAlertsPanel(),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 920) {
                return Column(
                  children: <Widget>[
                    _salesTrendPanel(),
                    const SizedBox(height: 14),
                    _stockDonutPanel(),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 3, child: _salesTrendPanel()),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: _stockDonutPanel()),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 920) {
                return Column(
                  children: <Widget>[
                    _lowStockPanel(),
                    const SizedBox(height: 14),
                    _recentSalesPanel(),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: _lowStockPanel()),
                  const SizedBox(width: 14),
                  Expanded(child: _recentSalesPanel()),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _overviewHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.dashboard_customize_outlined, color: _blue),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              _pharmacyName.isEmpty
                  ? _trLang(
                      _lang,
                      'داشبۆردی دەرمانخانە',
                      'لوحة تحكم الصيدلية',
                      'Pharmacy Dashboard',
                    )
                  : _pharmacyName,
              style: const TextStyle(
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8EF),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _staffRole.isEmpty ? 'LIVE' : 'LIVE • $_staffRole',
              style: const TextStyle(
                color: _green,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: _refreshing ? null : () => _load(silent: true),
            tooltip: _trLang(_lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }

  Widget _kpiGrid() {
    final items = <Widget>[
      _navyKpi(
        icon: Icons.monetization_on_outlined,
        title: _trLang(_lang, 'کۆی فرۆشتن', 'إجمالي المبيعات', 'Total Sales'),
        value: _money(_totalSales),
      ),
      _navyKpi(
        icon: Icons.shopping_cart_outlined,
        title: _trLang(_lang, 'کۆی کڕین', 'إجمالي المشتريات', 'Total Purchases'),
        value: _money(_totalPurchases),
      ),
      _navyKpi(
        icon: Icons.trending_up_rounded,
        title: _trLang(_lang, 'قازانجی خالص', 'صافي الربح', 'Net Profit'),
        value: _canViewProfit
            ? _money(_netProfit)
            : _trLang(_lang, 'پارێزراو', 'محمي', 'Protected'),
        valueColor: _canViewProfit ? const Color(0xFF4EEA6B) : Colors.white,
        lock: !_canViewProfit,
      ),
      _navyKpi(
        icon: Icons.inventory_2_outlined,
        title: _trLang(_lang, 'ژمارەی کاڵا', 'عدد الأصناف', 'Total Items'),
        value: _formatNumber(_catalog.length),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 650
                ? 2
                : 1;

        const gap = 12.0;
        final width = (constraints.maxWidth - ((columns - 1) * gap)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: items
              .map((item) => SizedBox(width: width, child: item))
              .toList(growable: false),
        );
      },
    );
  }

  Widget _navyKpi({
    required IconData icon,
    required String title,
    required String value,
    Color valueColor = Colors.white,
    bool lock = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 155),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[_navy2, _navy],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x24071F73),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            lock ? Icons.lock_outline_rounded : icon,
            color: Colors.white,
            size: 34,
          ),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 26,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expiryAlertsPanel() {
    final summary = _expirySummary;
    final hasUrgent = summary.expiredCount + summary.days30Count > 0;

    return _panel(
      title: _trLang(
        _lang,
        'ئاگاداری بەسەرچوونی دەرمان (FEFO)',
        'تنبيهات انتهاء الصلاحية (FEFO)',
        'Expiry Alerts (FEFO)',
      ),
      icon: hasUrgent
          ? Icons.event_busy_rounded
          : Icons.event_available_rounded,
      trailing: TextButton(
        onPressed: () => widget.onOpenView(RenmaPharmacyView.inventory),
        child: Text(_trLang(_lang, 'بینینی هەموو', 'عرض الكل', 'View all')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 820
                  ? 4
                  : constraints.maxWidth >= 460
                      ? 2
                      : 1;
              const gap = 10.0;
              final width =
                  (constraints.maxWidth - (gap * (columns - 1))) / columns;

              final tiers = <Widget>[
                _expiryTierTile(
                  label: _trLang(_lang, 'بەسەرچوو', 'منتهي الصلاحية', 'Expired'),
                  count: summary.expiredCount,
                  color: _red,
                  surface: const Color(0xFFFEECEB),
                  borderColor: const Color(0xFFF5C2C0),
                ),
                _expiryTierTile(
                  label: _trLang(
                    _lang,
                    'کەمتر لە ٣٠ ڕۆژ',
                    'أقل من 30 يوم',
                    '0–30 Days',
                  ),
                  count: summary.days30Count,
                  color: _red,
                  surface: const Color(0xFFFFEFEF),
                  borderColor: const Color(0xFFF8CCCC),
                ),
                _expiryTierTile(
                  label: _trLang(
                    _lang,
                    '٣١ تا ٦٠ ڕۆژ',
                    '31 إلى 60 يوم',
                    '31–60 Days',
                  ),
                  count: summary.days60Count,
                  color: _orange,
                  surface: const Color(0xFFFFF3E6),
                  borderColor: const Color(0xFFFAD7B4),
                ),
                _expiryTierTile(
                  label: _trLang(
                    _lang,
                    '٦١ تا ٩٠ ڕۆژ',
                    '61 إلى 90 يوم',
                    '61–90 Days',
                  ),
                  count: summary.days90Count,
                  color: _amber,
                  surface: const Color(0xFFFFF8E1),
                  borderColor: const Color(0xFFF4E1A1),
                ),
              ];

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: tiers
                    .map((tier) => SizedBox(width: width, child: tier))
                    .toList(growable: false),
              );
            },
          ),
          const SizedBox(height: 12),
          if (summary.urgentItems.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF8EF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: _green,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _trLang(
                        _lang,
                        'هیچ دەرمانێک لە ٩٠ ڕۆژی داهاتوودا بەسەرناچێت.',
                        'لا توجد أدوية تنتهي صلاحيتها خلال الـ 90 يوماً القادمة.',
                        'No medicines expiring within the next 90 days.',
                      ),
                      style: const TextStyle(
                        color: _green,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: summary.urgentItems.map((item) {
                final color = _expiryColor(item.daysLeft);
                final surface = _expirySurface(item.daysLeft);

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBFCFF),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: const Color(0xFFE7EDF6)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          _expiryDaysLabel(item.daysLeft),
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              item.tradeName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              '${item.expiryText} • ${_formatNumber(item.availablePackages)} ${_trLang(_lang, 'پاکەت', 'علبة', 'pkg')}',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        item.daysLeft <= 30
                            ? Icons.warning_amber_rounded
                            : Icons.schedule_rounded,
                        color: color,
                      ),
                    ],
                  ),
                );
              }).toList(growable: false),
            ),
        ],
      ),
    );
  }

  Widget _expiryTierTile({
    required String label,
    required int count,
    required Color color,
    required Color surface,
    required Color borderColor,
  }) {
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => widget.onOpenView(RenmaPharmacyView.inventory),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _formatNumber(count),
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _salesTrendPanel() {
    final points = _sevenDaySales;

    return _panel(
      title: _trLang(
        _lang,
        'ڕەوتی فرۆشتن (7 ڕۆژی ڕابردوو)',
        'اتجاه المبيعات (آخر 7 أيام)',
        'Sales Trend (Last 7 Days)',
      ),
      icon: Icons.trending_up_rounded,
      child: SizedBox(
        height: 250,
        child: points.every((point) => point.value == 0)
            ? _DashboardEmpty(
                icon: Icons.show_chart_rounded,
                text: _trLang(
                  _lang,
                  'داتای 7 ڕۆژی فرۆشتن بەردەست نییە.',
                  'لا توجد بيانات مبيعات لآخر 7 أيام.',
                  'No sales data for the last 7 days.',
                ),
              )
            : _SalesLineChart(
                points: points,
                lineColor: _blue,
                textDirection: _lang.textDirection,
              ),
      ),
    );
  }

  Widget _stockDonutPanel() {
    final items = _stockDistribution;

    return _panel(
      title: _trLang(_lang, 'دابەشبوونی ستۆک', 'توزيع المخزون', 'Stock Distribution'),
      icon: Icons.donut_large_rounded,
      child: SizedBox(
        height: 250,
        child: items.isEmpty
            ? _DashboardEmpty(
                icon: Icons.inventory_2_outlined,
                text: _trLang(
                  _lang,
                  'ستۆکی بەردەست نییە.',
                  'لا يوجد مخزون متاح.',
                  'No stock available.',
                ),
              )
            : Row(
                children: <Widget>[
                  Expanded(
                    flex: 4,
                    child: CustomPaint(
                      painter: _DonutPainter(items),
                      child: Center(
                        child: Container(
                          width: 100,
                          height: 100,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            _formatNumber(_totalAvailablePackages),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 5,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: items
                          .map(
                            (item) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: item.color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _formatNumber(item.value),
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _openSmartReorderDialog() async {
    final allLow = _allLowStock;
    if (allLow.isEmpty || !mounted) return;

    final selected = <int, bool>{
      for (var i = 0; i < allLow.length; i++) i: true,
    };
    final orderQty = <int, int>{
      for (var i = 0; i < allLow.length; i++)
        i: math.max(5, 20 - _availablePackages(allLow[i])),
    };

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) {
          final checkedIndices = selected.entries
              .where((e) => e.value)
              .map((e) => e.key)
              .toList(growable: false);

          return AlertDialog(
            title: Row(
              children: <Widget>[
                const Icon(Icons.playlist_add_check_rounded, color: _navy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _trLang(
                      _lang,
                      'لیستی داواکاریی کڕینی زیرەک',
                      'قائمة طلب الشراء الذكية',
                      'Smart Purchase Reorder List',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 580,
              height: 430,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _trLang(
                      _lang,
                      'هەموو ئەو دەرمانانەی کەمتر لە ١٠ پاکەتیان ماوە — بڕی داواکراو ڕێک بخە و بە یەک کلیک بۆ مەخزەنی کۆپی بکە:',
                      'جميع الأدوية التي يقل مخزونها عن 10 علب — عدّل الكمية المطلوبة وانسخ القائمة للموزع بنقرة واحدة:',
                      'All items with 10 or fewer packages remaining — adjust quantities and copy the supplier order list in 1 click:',
                    ),
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: allLow.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final row = allLow[i];
                        final name = (row['trade_name'] ??
                                _trLang(_lang, 'دەرمان', 'دواء', 'Medicine'))
                            .toString();
                        final avail = _availablePackages(row);
                        final qty = orderQty[i] ?? 10;
                        final isChecked = selected[i] ?? true;

                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isChecked
                                ? const Color(0xFFF6F9FE)
                                : const Color(0xFFFAFAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _border),
                          ),
                          child: Row(
                            children: <Widget>[
                              Checkbox(
                                value: isChecked,
                                onChanged: (val) => setLocal(
                                  () => selected[i] = val ?? false,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${_trLang(_lang, 'بەردەست', 'المتوفر', 'In stock')}: $avail ${_trLang(_lang, 'پاکەت', 'علبة', 'pkg')}',
                                      style: const TextStyle(
                                        color: _red,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: !isChecked || qty <= 1
                                    ? null
                                    : () => setLocal(() => orderQty[i] = qty - 1),
                                icon: const Icon(
                                  Icons.remove_circle_outline_rounded,
                                  size: 20,
                                ),
                              ),
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '$qty',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: _navy,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: !isChecked
                                    ? null
                                    : () => setLocal(() => orderQty[i] = qty + 1),
                                icon: const Icon(
                                  Icons.add_circle_outline_rounded,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(_trLang(_lang, 'داخستن', 'إغلاق', 'Close')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: checkedIndices.isEmpty
                    ? null
                    : () {
                        final title = _pharmacyName.isEmpty
                            ? _trLang(
                                _lang,
                                'داواکاری کڕینی دەرمانخانە',
                                'طلب شراء للصيدلية',
                                'Pharmacy Purchase Order',
                              )
                            : '${_trLang(_lang, 'داواکاری کڕین', 'طلب شراء', 'Purchase Order')} — $_pharmacyName';
                        final buf = StringBuffer()
                          ..writeln(title)
                          ..writeln(_date(DateTime.now()))
                          ..writeln('──────────────────');
                        var n = 1;
                        for (final idx in checkedIndices) {
                          final row = allLow[idx];
                          final name = (row['trade_name'] ?? '').toString();
                          final qty = orderQty[idx] ?? 10;
                          buf.writeln(
                            '$n. $name — $qty ${_trLang(_lang, 'پاکەت', 'علبة', 'pkg')}',
                          );
                          n++;
                        }
                        Clipboard.setData(ClipboardData(text: buf.toString()));
                        Navigator.of(dialogContext).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _trLang(
                                  _lang,
                                  'لیستی داواکاریی کڕین کۆپی کرا — ئامادەیە بۆ ناردن بۆ مەخزەن.',
                                  'تم نسخ قائمة الطلب — جاهزة للإرسال إلى الموزع.',
                                  'Reorder list copied — ready to send to your supplier.',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(
                  '${_trLang(_lang, 'کۆپیکردنی لیست', 'نسخ القائمة', 'Copy Order List')} (${checkedIndices.length})',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _lowStockPanel() {
    final rows = _lowStock;
    final totalLow = _allLowStock.length;

    return _panel(
      title: _trLang(
        _lang,
        'کاڵاکانی کەمە (پێداویستی پڕکردنەوە)',
        'النواقص (تحتاج إعادة تعبئة)',
        'Low Stock (Needs Restock)',
      ),
      icon: Icons.access_time_rounded,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (totalLow > 0)
            FilledButton.tonalIcon(
              onPressed: _openSmartReorderDialog,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              icon: const Icon(Icons.playlist_add_check_rounded, size: 17),
              label: Text(
                _trLang(
                  _lang,
                  'داواکاری کڕین ($totalLow)',
                  'طلب شراء ($totalLow)',
                  'Reorder ($totalLow)',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: () => widget.onOpenView(RenmaPharmacyView.inventory),
            child: Text(_trLang(_lang, 'بینینی هەموو', 'عرض الكل', 'View all')),
          ),
        ],
      ),
      child: rows.isEmpty
          ? SizedBox(
              height: 205,
              child: _DashboardEmpty(
                icon: Icons.check_circle_outline_rounded,
                text: _trLang(
                  _lang,
                  'هیچ کاڵایەکی کەم نییە.',
                  'لا توجد أصناف ناقصة.',
                  'No low stock items.',
                ),
              ),
            )
          : Column(
              children: rows.map((row) {
                final tradeName = (row['trade_name'] ??
                        _trLang(_lang, 'دەرمان', 'دواء', 'Medicine'))
                    .toString();
                final packages = _availablePackages(row);

                return _dashboardListRow(
                  leading: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFECEC),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$packages ${_trLang(_lang, 'پاکەت', 'علبة', 'pkg')}',
                      style: const TextStyle(
                        color: _red,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  title: tradeName,
                  trailing: const Icon(
                    Icons.inventory_2_outlined,
                    color: _navy,
                  ),
                );
              }).toList(growable: false),
            ),
    );
  }

  Widget _recentSalesPanel() {
    final rows = _recentSales;

    return _panel(
      title: _trLang(_lang, 'فرۆشتنە تازەکان', 'أحدث المبيعات', 'Recent Sales'),
      icon: Icons.shopping_cart_outlined,
      trailing: TextButton(
        onPressed: () => widget.onOpenView(RenmaPharmacyView.pos),
        child: Text(_trLang(_lang, 'بینینی هەموو', 'عرض الكل', 'View all')),
      ),
      child: rows.isEmpty
          ? SizedBox(
              height: 205,
              child: _DashboardEmpty(
                icon: Icons.receipt_long_outlined,
                text: _trLang(
                  _lang,
                  'فرۆشتنی تازە بەردەست نییە.',
                  'لا توجد مبيعات حديثة.',
                  'No recent sales available.',
                ),
              ),
            )
          : Column(
              children: rows.map((row) {
                final created =
                    DateTime.tryParse((row['created_at'] ?? '').toString());
                final local = created?.toLocal();
                final time = local == null
                    ? '--:--'
                    : '${local.hour.toString().padLeft(2, '0')}:'
                        '${local.minute.toString().padLeft(2, '0')}';
                final amount =
                    _asInt(row['net_sales_after_returns_base_minor']);

                return _dashboardListRow(
                  leading: Container(
                    width: 76,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F1FF),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      time,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  title: _money(amount),
                  titleColor: _green,
                  trailing: const Icon(
                    Icons.receipt_long_outlined,
                    color: _navy,
                  ),
                );
              }).toList(growable: false),
            ),
    );
  }

  Widget _panel({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      decoration: _whiteCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 10),
            child: Row(
              children: <Widget>[
                Icon(icon, color: _navy, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _dashboardListRow({
    required Widget leading,
    required String title,
    required Widget trailing,
    Color titleColor = _ink,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFBFCFF),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE7EDF6)),
      ),
      child: Row(
        children: <Widget>[
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: titleColor,
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }

  static BoxDecoration _whiteCardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _border),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x0D071F73),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    );
  }
}

// ============================================================================
// CHARTS & HELPERS
// ============================================================================

class _ExpiryAlertItem {
  const _ExpiryAlertItem({
    required this.tradeName,
    required this.expiryText,
    required this.availablePackages,
    required this.daysLeft,
  });

  final String tradeName;
  final String expiryText;
  final int availablePackages;
  final int daysLeft;
}

class _ExpirySummary {
  const _ExpirySummary({
    required this.expiredCount,
    required this.days30Count,
    required this.days60Count,
    required this.days90Count,
    required this.urgentItems,
  });

  final int expiredCount;
  final int days30Count;
  final int days60Count;
  final int days90Count;
  final List<_ExpiryAlertItem> urgentItems;
}

class _DailyPoint {
  const _DailyPoint({
    required this.label,
    required this.value,
  });

  final String label;
  final double value;
}

class _DonutItem {
  const _DonutItem({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

class _DashboardEmpty extends StatelessWidget {
  const _DashboardEmpty({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: const Color(0xFF9AABC5), size: 38),
          const SizedBox(height: 9),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF6B7B95),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesLineChart extends StatelessWidget {
  const _SalesLineChart({
    required this.points,
    required this.lineColor,
    required this.textDirection,
  });

  final List<_DailyPoint> points;
  final Color lineColor;
  final TextDirection textDirection;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SalesLinePainter(
        points: points,
        lineColor: lineColor,
        textDirection: textDirection,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _SalesLinePainter extends CustomPainter {
  const _SalesLinePainter({
    required this.points,
    required this.lineColor,
    required this.textDirection,
  });

  final List<_DailyPoint> points;
  final Color lineColor;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const left = 48.0;
    const right = 12.0;
    const top = 14.0;
    const bottom = 42.0;

    final chartWidth = math.max(1.0, size.width - left - right);
    final chartHeight = math.max(1.0, size.height - top - bottom);

    final gridPaint = Paint()
      ..color = const Color(0xFFE2EAF5)
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = top + (chartHeight * i / 4);
      canvas.drawLine(
        Offset(left, y),
        Offset(left + chartWidth, y),
        gridPaint,
      );
    }

    final maxValue = points.fold<double>(
      0,
      (current, point) => math.max(current, point.value),
    );
    final safeMax = maxValue <= 0 ? 1.0 : maxValue;

    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? left + chartWidth / 2
          : left + chartWidth * i / (points.length - 1);
      final ratio = points[i].value / safeMax;
      final y = top + chartHeight * (1 - ratio);
      offsets.add(Offset(x, y));
    }

    final area = Path();
    area.moveTo(offsets.first.dx, top + chartHeight);
    for (final point in offsets) {
      area.lineTo(point.dx, point.dy);
    }
    area.lineTo(offsets.last.dx, top + chartHeight);
    area.close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          lineColor.withValues(alpha: .30),
          lineColor.withValues(alpha: .03),
        ],
      ).createShader(Rect.fromLTWH(left, top, chartWidth, chartHeight));

    canvas.drawPath(area, areaPaint);

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (final point in offsets.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }

    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotPaint = Paint()..color = lineColor;
    final dotInside = Paint()..color = Colors.white;

    for (final point in offsets) {
      canvas.drawCircle(point, 5, dotPaint);
      canvas.drawCircle(point, 2.4, dotInside);
    }

    const labelStyle = TextStyle(
      color: Color(0xFF465976),
      fontSize: 9,
      fontWeight: FontWeight.w700,
    );

    for (var i = 0; i < points.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: points[i].label, style: labelStyle),
        textDirection: textDirection,
        maxLines: 1,
      )..layout(maxWidth: 80);

      painter.paint(
        canvas,
        Offset(
          offsets[i].dx - painter.width / 2,
          top + chartHeight + 12,
        ),
      );
    }

    for (var i = 0; i <= 4; i++) {
      final value = safeMax * (4 - i) / 4;
      final label = _compactNumber(value);
      final painter = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 42);

      final y = top + (chartHeight * i / 4) - painter.height / 2;
      painter.paint(canvas, Offset(2, y));
    }
  }

  static String _compactNumber(double value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(value >= 10000000 ? 0 : 1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}K';
    }
    return value.round().toString();
  }

  @override
  bool shouldRepaint(covariant _SalesLinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.textDirection != textDirection;
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.items);

  final List<_DonutItem> items;

  @override
  void paint(Canvas canvas, Size size) {
    if (items.isEmpty) return;

    final total = items.fold<double>(
      0,
      (sum, item) => sum + math.max(0, item.value),
    );
    if (total <= 0) return;

    final side = math.min(size.width, size.height) * .78;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: side,
      height: side,
    );

    final strokeWidth = side * .16;
    var start = -math.pi / 2;

    for (final item in items) {
      final sweep = math.pi * 2 * (item.value / total);
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = item.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.items != items;
  }
}


// ============================================================================
// GLOBAL QUICK SEARCH (Ctrl + K)
// ============================================================================

class _QuickSearchModule {
  const _QuickSearchModule({
    required this.view,
    required this.icon,
    required this.ku,
    required this.ar,
    required this.en,
  });

  final RenmaPharmacyView view;
  final IconData icon;
  final String ku;
  final String ar;
  final String en;

  String label(RenmaAppLanguage lang) => _trLang(lang, ku, ar, en);
}

class _RenmaQuickSearchDialog extends StatefulWidget {
  const _RenmaQuickSearchDialog({
    required this.lang,
    required this.pharmacyId,
    required this.onOpenView,
  });

  final RenmaAppLanguage lang;
  final String? pharmacyId;
  final ValueChanged<RenmaPharmacyView> onOpenView;

  @override
  State<_RenmaQuickSearchDialog> createState() =>
      _RenmaQuickSearchDialogState();
}

class _RenmaQuickSearchDialogState extends State<_RenmaQuickSearchDialog> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFE31D1A);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF6B7B95);
  static const Color _border = Color(0xFFDCE6F3);

  static const List<_QuickSearchModule> _modules = <_QuickSearchModule>[
    _QuickSearchModule(
      view: RenmaPharmacyView.overview,
      icon: Icons.grid_view_rounded,
      ku: 'داشبۆرد',
      ar: 'لوحة التحكم',
      en: 'Dashboard',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.pos,
      icon: Icons.point_of_sale_rounded,
      ku: 'فرۆشتن (POS)',
      ar: 'المبيعات (POS)',
      en: 'Sales (POS)',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.purchases,
      icon: Icons.shopping_cart_outlined,
      ku: 'کڕین و داخڵکردن',
      ar: 'المشتريات والإدخال',
      en: 'Purchases',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.archive,
      icon: Icons.archive_rounded,
      ku: 'ئەرشیف',
      ar: 'الأرشيف',
      en: 'Archive',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.inventory,
      icon: Icons.warehouse_outlined,
      ku: 'کۆگا / بەردەستی کاڵا',
      ar: 'المخزن / المخزون',
      en: 'Warehouse / Inventory',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.staff,
      icon: Icons.groups_2_outlined,
      ku: 'فرۆشیار / ستاف',
      ar: 'الموظفون',
      en: 'Staff',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.creditSales,
      icon: Icons.credit_score_rounded,
      ku: 'فرۆشتنی قەرز',
      ar: 'المبيعات الآجلة',
      en: 'Credit Sales',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.accounting,
      icon: Icons.account_balance_wallet_outlined,
      ku: 'حساب، دارایی و ڕاپۆرت',
      ar: 'الحسابات والمالية والتقارير',
      en: 'Accounting, Finance & Reports',
    ),
    _QuickSearchModule(
      view: RenmaPharmacyView.profile,
      icon: Icons.storefront_outlined,
      ku: 'دەرمانخانە / پرۆفایل',
      ar: 'ملف الصيدلية',
      en: 'Pharmacy Profile',
    ),
  ];

  final TextEditingController _query = TextEditingController();
  bool _loading = true;
  List<Map<String, dynamic>> _medicines = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _debtors = const <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _loadData();
    _query.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _rows(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _loadData() async {
    final pid = (widget.pharmacyId ?? '').trim();
    if (pid.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final client = Supabase.instance.client;

    Future<dynamic> loadMeds() async {
      try {
        return await client.rpc(
          'renma_pharmacy_pos_catalog_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pid,
            'p_search': null,
            'p_limit': 200,
            'p_offset': 0,
          },
        );
      } catch (_) {
        return const <dynamic>[];
      }
    }

    Future<dynamic> loadDebtors() async {
      try {
        return await client
            .from('renma_pharmacy_credit_customers')
            .select('id, full_name, phone, customer_type')
            .eq('pharmacy_id', pid)
            .limit(100);
      } catch (_) {
        return const <dynamic>[];
      }
    }

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      loadMeds(),
      loadDebtors(),
    ]);

    if (!mounted) return;
    setState(() {
      _medicines = _rows(results[0]);
      _debtors = _rows(results[1]);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final q = _query.text.trim().toLowerCase();

    final matchedModules = _modules.where((m) {
      if (q.isEmpty) return true;
      return '${m.ku} ${m.ar} ${m.en}'.toLowerCase().contains(q);
    }).toList(growable: false);

    final matchedMeds = _medicines
        .where((row) {
          if (q.isEmpty) return false;
          final hay =
              '${row['trade_name'] ?? ''} ${row['generic_name'] ?? ''} ${row['barcode'] ?? ''}'
                  .toLowerCase();
          return hay.contains(q);
        })
        .take(8)
        .toList(growable: false);

    final matchedDebtors = _debtors
        .where((row) {
          if (q.isEmpty) return false;
          final hay =
              '${row['full_name'] ?? ''} ${row['phone'] ?? ''}'.toLowerCase();
          return hay.contains(q);
        })
        .take(6)
        .toList(growable: false);

    return Directionality(
      textDirection: lang.textDirection,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 620,
          constraints: const BoxConstraints(maxHeight: 560),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _query,
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, color: _navy),
                  hintText: _trLang(
                    lang,
                    'بگەڕێ بۆ دەرمان، قەرزدار، یان هەر بەشێکی سیستەم...',
                    'ابحث عن دواء، عميل آجل، أو أي قسم في النظام...',
                    'Search medicines, credit customers, or modules...',
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF6F9FE),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _border),
                  ),
                  suffixIcon: _query.text.isEmpty
                      ? IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        )
                      : IconButton(
                          onPressed: _query.clear,
                          icon: const Icon(Icons.backspace_outlined, size: 19),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (_loading && q.isNotEmpty)
                const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: ListView(
                  children: <Widget>[
                    if (matchedMeds.isNotEmpty) ...<Widget>[
                      _sectionTitle(
                        _trLang(lang, 'دەرمانەکانی کۆگا', 'أدوية المخزون', 'Medicines in Stock'),
                      ),
                      ...matchedMeds.map((row) {
                        final name = (row['trade_name'] ?? '').toString();
                        final pkg = row['available_packages'] ?? 0;
                        final exp = (row['next_expiry_date'] ?? '').toString();
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: const Icon(
                            Icons.medication_outlined,
                            color: _blue,
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '$pkg ${_trLang(lang, 'پاکەت', 'علبة', 'pkg')}${exp.isNotEmpty ? ' • $exp' : ''}',
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 12,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: () =>
                                widget.onOpenView(RenmaPharmacyView.pos),
                            child: Text(
                              _trLang(lang, 'فرۆشتن', 'بيع', 'POS'),
                              style: const TextStyle(
                                color: _green,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          onTap: () =>
                              widget.onOpenView(RenmaPharmacyView.inventory),
                        );
                      }),
                      const SizedBox(height: 8),
                    ],
                    if (matchedDebtors.isNotEmpty) ...<Widget>[
                      _sectionTitle(
                        _trLang(lang, 'قەرزداران', 'حسابات الديون', 'Credit Accounts'),
                      ),
                      ...matchedDebtors.map((row) {
                        final name = (row['full_name'] ?? '').toString();
                        final phone = (row['phone'] ?? '').toString();
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: const Icon(
                            Icons.credit_score_rounded,
                            color: _red,
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: phone.isEmpty
                              ? null
                              : Text(
                                  phone,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                  ),
                                ),
                          onTap: () =>
                              widget.onOpenView(RenmaPharmacyView.creditSales),
                        );
                      }),
                      const SizedBox(height: 8),
                    ],
                    if (matchedModules.isNotEmpty) ...<Widget>[
                      _sectionTitle(
                        _trLang(lang, 'بەشەکانی سیستەم', 'أقسام النظام', 'Dashboard Modules'),
                      ),
                      ...matchedModules.map((m) {
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: Icon(m.icon, color: _navy),
                          title: Text(
                            m.label(lang),
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          trailing: Icon(
                            lang.textDirection == TextDirection.rtl
                                ? Icons.chevron_left_rounded
                                : Icons.chevron_right_rounded,
                            color: _muted,
                          ),
                          onTap: () => widget.onOpenView(m.view),
                        );
                      }),
                    ],
                    if (matchedModules.isEmpty &&
                        matchedMeds.isEmpty &&
                        matchedDebtors.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          _trLang(
                            lang,
                            'هیچ ئەنجامێک نەدۆزرایەوە.',
                            'لم يتم العثور على نتائج.',
                            'No matching results found.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Text(
        text,
        style: const TextStyle(
          color: _muted,
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
