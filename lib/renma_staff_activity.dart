import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

String _trAct(RenmaAppLanguage lang, String ku, String ar, String en) {
  switch (lang) {
    case RenmaAppLanguage.ku:
      return ku;
    case RenmaAppLanguage.ar:
      return ar;
    case RenmaAppLanguage.en:
      return en;
  }
}

@immutable
class RenmaShiftSeller {
  const RenmaShiftSeller({
    required this.id,
    required this.pharmacyId,
    required this.name,
    required this.roleLabel,
    this.phone,
    this.pinCode,
    this.isAccountDefault = false,
  });

  factory RenmaShiftSeller.fromMap(Map<String, dynamic> map) {
    final pin = (map['pin_code'] ?? '').toString().trim();
    final phone = (map['phone'] ?? '').toString().trim();
    return RenmaShiftSeller(
      id: (map['id'] ?? '').toString(),
      pharmacyId: (map['pharmacy_id'] ?? '').toString(),
      name: (map['seller_name'] ?? '').toString().trim(),
      roleLabel: (map['role_label'] ?? '').toString().trim(),
      phone: phone.isEmpty ? null : phone,
      pinCode: pin.isEmpty ? null : pin,
    );
  }

  final String id;
  final String pharmacyId;
  final String name;
  final String roleLabel;
  final String? phone;
  final String? pinCode;
  final bool isAccountDefault;

  bool get hasPin => (pinCode ?? '').isNotEmpty;
}

class RenmaSellerLoadResult {
  const RenmaSellerLoadResult({
    required this.sellers,
    required this.tableMissing,
  });

  final List<RenmaShiftSeller> sellers;
  final bool tableMissing;
}

class RenmaSellerSession {
  RenmaSellerSession._();

  static final ValueNotifier<RenmaShiftSeller?> activeSeller =
      ValueNotifier<RenmaShiftSeller?>(null);

  static final ValueNotifier<int> activityRevision = ValueNotifier<int>(0);

  static String resolveActiveName({
    required String? pharmacyId,
    required String fallbackName,
  }) {
    final current = activeSeller.value;
    if (current != null &&
        current.name.trim().isNotEmpty &&
        (pharmacyId == null ||
            current.pharmacyId.isEmpty ||
            current.pharmacyId == pharmacyId)) {
      return current.name.trim();
    }
    return fallbackName.trim().isEmpty ? '—' : fallbackName.trim();
  }

  static String resolveActiveRole({
    required String? pharmacyId,
    required String fallbackRole,
  }) {
    final current = activeSeller.value;
    if (current != null &&
        current.roleLabel.trim().isNotEmpty &&
        (pharmacyId == null ||
            current.pharmacyId.isEmpty ||
            current.pharmacyId == pharmacyId)) {
      return current.roleLabel.trim();
    }
    return fallbackRole.trim();
  }

  static void setActive(RenmaShiftSeller? seller) {
    activeSeller.value = seller;
  }

  static void notifyActivityLogged() {
    activityRevision.value = activityRevision.value + 1;
  }

  static bool isMissingTableError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('renma_pharmacy_shift_sellers') ||
        msg.contains('renma_pharmacy_staff_activity_logs') ||
        msg.contains('42p01') ||
        msg.contains('does not exist') ||
        msg.contains('could not find the table');
  }

  static Future<RenmaSellerLoadResult> loadSellers(
    SupabaseClient client,
    String pharmacyId,
  ) async {
    try {
      final List<dynamic> raw = await client
          .from('renma_pharmacy_shift_sellers')
          .select('id, pharmacy_id, seller_name, phone, role_label, pin_code')
          .eq('pharmacy_id', pharmacyId)
          .eq('is_active', true)
          .order('seller_name');

      final sellers = raw
          .whereType<Map>()
          .map((e) => RenmaShiftSeller.fromMap(Map<String, dynamic>.from(e)))
          .where((s) => s.name.isNotEmpty)
          .toList(growable: false);

      return RenmaSellerLoadResult(sellers: sellers, tableMissing: false);
    } catch (error) {
      return RenmaSellerLoadResult(
        sellers: const <RenmaShiftSeller>[],
        tableMissing: isMissingTableError(error),
      );
    }
  }

  static Future<void> logActivity({
    required SupabaseClient client,
    required String pharmacyId,
    required String actorName,
    required String actorRole,
    required String actionType,
    String? referenceNo,
    int amountMinor = 0,
    int discountMinor = 0,
    int itemsCount = 0,
    String currencyCode = 'IQD',
    String? notes,
  }) async {
    try {
      final userId = client.auth.currentUser?.id;
      await client.from('renma_pharmacy_staff_activity_logs').insert(
        <String, dynamic>{
          'pharmacy_id': pharmacyId,
          'actor_name': actorName.trim().isEmpty ? '—' : actorName.trim(),
          'actor_role': actorRole.trim(),
          if (userId != null) 'actor_user_id': userId,
          'action_type': actionType,
          if (referenceNo != null && referenceNo.trim().isNotEmpty)
            'reference_no': referenceNo.trim(),
          'amount_minor': amountMinor,
          'discount_minor': discountMinor,
          'items_count': itemsCount,
          'currency_code': currencyCode.trim().isEmpty ? 'IQD' : currencyCode.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      notifyActivityLogged();
    } catch (_) {
      // Never block POS sales or purchases if the audit SQL table is not created yet.
    }
  }

  static Future<void> openSellerSelectorDialog({
    required BuildContext context,
    required SupabaseClient client,
    required RenmaAppLanguage lang,
    required String pharmacyId,
    required String accountStaffName,
    required String accountStaffRole,
    required bool isOwner,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _RenmaSellerSelectorDialog(
        client: client,
        lang: lang,
        pharmacyId: pharmacyId,
        accountStaffName: accountStaffName,
        accountStaffRole: accountStaffRole,
        isOwner: isOwner,
      ),
    );
  }
}

/// Compact banner shown at top of POS Checkout and Purchase Form
/// so every seller can register/select their name in 1 click.
class RenmaActiveSellerBanner extends StatelessWidget {
  const RenmaActiveSellerBanner({
    super.key,
    required this.lang,
    required this.pharmacyId,
    required this.accountStaffName,
    required this.accountStaffRole,
    required this.isOwner,
    required this.labelKu,
    required this.labelAr,
    required this.labelEn,
    this.enabled = true,
  });

  final RenmaAppLanguage lang;
  final String? pharmacyId;
  final String accountStaffName;
  final String accountStaffRole;
  final bool isOwner;
  final String labelKu;
  final String labelAr;
  final String labelEn;
  final bool enabled;

  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RenmaShiftSeller?>(
      valueListenable: RenmaSellerSession.activeSeller,
      builder: (context, selected, _) {
        final activeName = RenmaSellerSession.resolveActiveName(
          pharmacyId: pharmacyId,
          fallbackName: accountStaffName,
        );
        final activeRole = RenmaSellerSession.resolveActiveRole(
          pharmacyId: pharmacyId,
          fallbackRole: accountStaffRole,
        );
        final isCustom = selected != null &&
            !selected.isAccountDefault &&
            (pharmacyId == null ||
                selected.pharmacyId.isEmpty ||
                selected.pharmacyId == pharmacyId);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: isCustom ? const Color(0xFFEAF2FF) : const Color(0xFFF7F9FD),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCustom ? const Color(0xFFB5D0FF) : _border,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isCustom ? _navy : const Color(0xFFE5EEFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.badge_outlined,
                  size: 19,
                  color: isCustom ? Colors.white : _navy,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _trAct(lang, labelKu, labelAr, labelEn),
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      activeRole.isEmpty
                          ? activeName
                          : '$activeName • $activeRole',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: (!enabled || (pharmacyId ?? '').isEmpty)
                    ? null
                    : () => RenmaSellerSession.openSellerSelectorDialog(
                          context: context,
                          client: Supabase.instance.client,
                          lang: lang,
                          pharmacyId: pharmacyId!,
                          accountStaffName: accountStaffName,
                          accountStaffRole: accountStaffRole,
                          isOwner: isOwner,
                        ),
                style: TextButton.styleFrom(
                  foregroundColor: _blue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: Text(
                  _trAct(lang, 'تۆمار / گۆڕین', 'تسجيل / تغيير', 'Switch / Add'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RenmaSellerSelectorDialog extends StatefulWidget {
  const _RenmaSellerSelectorDialog({
    required this.client,
    required this.lang,
    required this.pharmacyId,
    required this.accountStaffName,
    required this.accountStaffRole,
    required this.isOwner,
  });

  final SupabaseClient client;
  final RenmaAppLanguage lang;
  final String pharmacyId;
  final String accountStaffName;
  final String accountStaffRole;
  final bool isOwner;

  @override
  State<_RenmaSellerSelectorDialog> createState() =>
      _RenmaSellerSelectorDialogState();
}

class _RenmaSellerSelectorDialogState
    extends State<_RenmaSellerSelectorDialog> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFD63D4F);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _tableMissing = false;
  String? _error;
  List<RenmaShiftSeller> _sellers = const <RenmaShiftSeller>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await RenmaSellerSession.loadSellers(
      widget.client,
      widget.pharmacyId,
    );
    if (!mounted) return;
    setState(() {
      _sellers = res.sellers;
      _tableMissing = res.tableMissing;
      _loading = false;
    });
  }

  Future<void> _selectSeller(RenmaShiftSeller seller) async {
    final lang = widget.lang;
    if (seller.hasPin) {
      final pinOk = await _askForPin(seller);
      if (pinOk != true || !mounted) return;
    }
    RenmaSellerSession.setActive(seller);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _trAct(
            lang,
            'فرۆشیاری چالاک گۆڕدرا بۆ «${seller.name}» — هەموو کارەکان بە ناوی ئەوەوە لە ڕاپۆرت تۆمار دەکرێن.',
            'تم التبديل إلى البائع «${seller.name}» — ستُسجل جميع العمليات باسمه في التقرير.',
            'Active seller switched to "${seller.name}" — all actions will be logged under their name.',
          ),
        ),
      ),
    );
  }

  Future<bool?> _askForPin(RenmaShiftSeller seller) async {
    final lang = widget.lang;
    final ctrl = TextEditingController();
    String? pinError;

    final result = await showDialog<bool>(
      context: context,
      builder: (pinCtx) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(
            '${_trAct(lang, 'کۆدی نهێنی (PIN)', 'الرمز السري (PIN)', 'Seller PIN')} — ${seller.name}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: ctrl,
                autofocus: true,
                obscureText: true,
                maxLength: 4,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: InputDecoration(
                  labelText: _trAct(
                    lang,
                    'کۆدی ٤ ژمارەیی بنووسە',
                    'أدخل الرمز المكون من 4 أرقام',
                    'Enter 4-digit PIN',
                  ),
                  errorText: pinError,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  if (ctrl.text.trim() == seller.pinCode) {
                    Navigator.of(pinCtx).pop(true);
                  } else {
                    setLocal(
                      () => pinError = _trAct(
                        lang,
                        'کۆدەکە هەڵەیە.',
                        'الرمز غير صحيح.',
                        'Incorrect PIN.',
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(pinCtx).pop(false),
              child: Text(_trAct(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim() == seller.pinCode) {
                  Navigator.of(pinCtx).pop(true);
                } else {
                  setLocal(
                    () => pinError = _trAct(
                      lang,
                      'کۆدەکە هەڵەیە.',
                      'الرمز غير صحيح.',
                      'Incorrect PIN.',
                    ),
                  );
                }
              },
              child: Text(_trAct(lang, 'چوونەسەر ناو', 'تأكيد', 'Confirm')),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    return result;
  }

  Future<void> _registerAndActivate() async {
    final lang = widget.lang;
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final pin = _pinCtrl.text.trim();

    if (name.length < 2) {
      setState(
        () => _error = _trAct(
          lang,
          'تکایە ناوی فرۆشیار بنووسە (بەلایەنی کەم ٢ پیت).',
          'يرجى كتابة اسم البائع (حرفان على الأقل).',
          'Please enter the seller name (at least 2 characters).',
        ),
      );
      return;
    }

    if (pin.isNotEmpty && !RegExp(r'^[0-9]{4}$').hasMatch(pin)) {
      setState(
        () => _error = _trAct(
          lang,
          'کۆدی PIN دەبێت ڕێک ٤ ژمارە بێت یان بە بەتاڵی بهێڵدرێتەوە.',
          'يجب أن يكون رمز PIN مكوناً من 4 أرقام بالضبط أو يُترك فارغاً.',
          'PIN must be exactly 4 digits or left blank.',
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final roleLabel = _trAct(lang, 'فرۆشیار', 'بائع', 'Seller');

    if (_tableMissing) {
      // Fallback: activate in session memory even before SQL table is created
      final localSeller = RenmaShiftSeller(
        id: 'local-${DateTime.now().millisecondsSinceEpoch}',
        pharmacyId: widget.pharmacyId,
        name: name,
        roleLabel: roleLabel,
        phone: phone.isEmpty ? null : phone,
        pinCode: pin.isEmpty ? null : pin,
      );
      RenmaSellerSession.setActive(localSeller);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    try {
      final inserted = await widget.client
          .from('renma_pharmacy_shift_sellers')
          .insert(<String, dynamic>{
            'pharmacy_id': widget.pharmacyId,
            'seller_name': name,
            if (phone.isNotEmpty) 'phone': phone,
            'role_label': roleLabel,
            if (pin.isNotEmpty) 'pin_code': pin,
            if (widget.client.auth.currentUser?.id != null)
              'created_by': widget.client.auth.currentUser!.id,
          })
          .select('id, pharmacy_id, seller_name, phone, role_label, pin_code')
          .single();

      final seller = RenmaShiftSeller.fromMap(
        Map<String, dynamic>.from(inserted),
      );
      RenmaSellerSession.setActive(seller);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _trAct(
              lang,
              'ناوی «${seller.name}» تۆمار کرا و وەک فرۆشیاری چالاک دیاری کرا.',
              'تم تسجيل «${seller.name}» وتفعيله كبائع نشط.',
              '"${seller.name}" registered and set as active seller.',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final msg = error.toString().toLowerCase();
      if (msg.contains('duplicate') || msg.contains('unique')) {
        setState(
          () => _error = _trAct(
            lang,
            'ئەم ناوە پێشتر تۆمار کراوە — لە لیستی سەرەوە هەڵیبژێرە.',
            'هذا الاسم مسجل مسبقاً — اختره من القائمة أعلاه.',
            'This seller name is already registered — select it from the list above.',
          ),
        );
      } else {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deactivateSeller(RenmaShiftSeller seller) async {
    if (!widget.isOwner) return;
    try {
      await widget.client
          .from('renma_pharmacy_shift_sellers')
          .update(<String, dynamic>{'is_active': false})
          .eq('id', seller.id)
          .eq('pharmacy_id', widget.pharmacyId);
      if (RenmaSellerSession.activeSeller.value?.id == seller.id) {
        RenmaSellerSession.setActive(null);
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final activeName = RenmaSellerSession.resolveActiveName(
      pharmacyId: widget.pharmacyId,
      fallbackName: widget.accountStaffName,
    );

    return Directionality(
      textDirection: lang.textDirection,
      child: AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.badge_outlined, color: _navy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _trAct(
                  lang,
                  'تۆمارکردن و هەڵبژاردنی فرۆشیار',
                  'تسجيل واختيار البائع النشط',
                  'Register & Select Active Seller',
                ),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _trAct(
                    lang,
                    'هەر فرۆشیارێک ناوی خۆی هەڵدەبژێرێت یان تۆماری دەکات؛ هەموو فرۆشتن، داشکاندن و کڕینەکانی ڕاستەوخۆ بە ناوی ئەوەوە لە «دارایی و ڕاپۆرت» تۆمار دەکرێن.',
                    'يختار كل بائع اسمه أو يسجله؛ وتُسجّل جميع المبيعات والخصومات والمشتريات باسمه تلقائياً في «المالية والتقارير».',
                    'Each seller selects or registers their name; every sale, discount, and purchase is logged under their name in Finance & Reports.',
                  ),
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                if (_tableMissing) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF4E1A1)),
                    ),
                    child: Text(
                      _trAct(
                        lang,
                        'بۆ خەزنکردنی هەمیشەیی ناوەکان و تۆماری ڕاپۆرت، فایلی renma_pharmacy_staff_activity.sql جارێک لە Supabase ڕەن بکە.',
                        'لحفظ الأسماء وسجل التقارير بشكل دائم، شغّل renma_pharmacy_staff_activity.sql مرة واحدة في Supabase.',
                        'Run renma_pharmacy_staff_activity.sql once in Supabase to save sellers and activity logs permanently.',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Default account option
                ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: activeName == widget.accountStaffName
                          ? _green
                          : _border,
                    ),
                  ),
                  tileColor: activeName == widget.accountStaffName
                      ? const Color(0xFFEAF8EF)
                      : const Color(0xFFFBFCFF),
                  leading: const Icon(Icons.verified_user_outlined, color: _navy),
                  title: Text(
                    widget.accountStaffName.isEmpty
                        ? _trAct(lang, 'هەژماری سەرەکی', 'الحساب الرئيسي', 'Primary Account')
                        : widget.accountStaffName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                  subtitle: Text(
                    '${_trAct(lang, 'هەژماری چووەتەژوورەوە', 'الحساب المسجل دخوله', 'Logged-in account')}'
                    '${widget.accountStaffRole.isEmpty ? '' : ' • ${widget.accountStaffRole}'}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: activeName == widget.accountStaffName
                      ? const Icon(Icons.check_circle_rounded, color: _green)
                      : null,
                  onTap: () {
                    RenmaSellerSession.setActive(
                      RenmaShiftSeller(
                        id: 'account-default',
                        pharmacyId: widget.pharmacyId,
                        name: widget.accountStaffName,
                        roleLabel: widget.accountStaffRole,
                        isAccountDefault: true,
                      ),
                    );
                    Navigator.of(context).pop();
                  },
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_sellers.isNotEmpty) ...<Widget>[
                  Text(
                    _trAct(
                      lang,
                      'فرۆشیارە تۆمارکراوەکان:',
                      'البائعون المسجلون:',
                      'Registered Sellers:',
                    ),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ..._sellers.map((seller) {
                    final isCurrent = activeName == seller.name;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isCurrent ? _green : _border,
                          ),
                        ),
                        tileColor: isCurrent
                            ? const Color(0xFFEAF8EF)
                            : Colors.white,
                        leading: Icon(
                          seller.hasPin
                              ? Icons.lock_person_outlined
                              : Icons.person_outline_rounded,
                          color: isCurrent ? _green : _navy,
                        ),
                        title: Text(
                          seller.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: _ink,
                          ),
                        ),
                        subtitle: Text(
                          <String>[
                            if (seller.roleLabel.isNotEmpty) seller.roleLabel,
                            if ((seller.phone ?? '').isNotEmpty) seller.phone!,
                            if (seller.hasPin) 'PIN 🔒',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (isCurrent)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: _green,
                              ),
                            if (widget.isOwner)
                              IconButton(
                                tooltip: _trAct(lang, 'سڕینەوە', 'حذف', 'Remove'),
                                onPressed: () => _deactivateSeller(seller),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: _red,
                                  size: 19,
                                ),
                              ),
                          ],
                        ),
                        onTap: () => _selectSeller(seller),
                      ),
                    );
                  }),
                ],
                const Divider(height: 24),
                Text(
                  _trAct(
                    lang,
                    'تۆمارکردنی ناوی فرۆشیاری نوێ:',
                    'تسجيل اسم بائع جديد:',
                    'Register New Seller Name:',
                  ),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameCtrl,
                  enabled: !_saving,
                  decoration: InputDecoration(
                    labelText: _trAct(
                      lang,
                      'ناوی تەواوی فرۆشیار *',
                      'الاسم الكامل للبائع *',
                      'Seller Full Name *',
                    ),
                    prefixIcon: const Icon(Icons.person_add_outlined),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _phoneCtrl,
                        enabled: !_saving,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: _trAct(
                            lang,
                            'مۆبایل (ئارەزوومەندانە)',
                            'الهاتف (اختياري)',
                            'Phone (optional)',
                          ),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _pinCtrl,
                        enabled: !_saving,
                        obscureText: true,
                        maxLength: 4,
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          counterText: '',
                          labelText: _trAct(
                            lang,
                            'PIN ٤ ژمارە (ئارەزوو)',
                            'PIN 4 أرقام (اختياري)',
                            '4-digit PIN (opt)',
                          ),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: _red,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: _saving ? null : _registerAndActivate,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(
                    _trAct(
                      lang,
                      'تۆمارکردن و دەستپێکردن بەم ناوەوە',
                      'تسجيل والبدء بهذا الاسم',
                      'Register & Start Working Under This Name',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_trAct(lang, 'داخستن', 'إغلاق', 'Close')),
          ),
        ],
      ),
    );
  }
}
