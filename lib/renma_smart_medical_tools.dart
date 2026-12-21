// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

/// RENMA HEALTH — Phase 2 Smart Medical Tools (Self-contained Module)
/// 1. Drug Safety & Interaction Shield (قەڵغانی سەلامەتیی دەرمان)
/// 2. Voice-Assisted Clinical Entry (یاریدەدەری دەنگیی پزیشک)
/// 3. Dynamic Lab & Vitals Charting + Plain-Language Guide (هێڵکاریی فەحسەکان)
/// 4. Voice Medication Reminders (بیرخەرەوەی دەنگیی دەرمان)

class _SmartColors {
  static const Color teal = Color(0xFF0D534D);
  static const Color tealLight = Color(0xFFEBF5F4);
  static const Color navy = Color(0xFF071F73);
  static const Color navyLight = Color(0xFF0E52D9);
  static const Color danger = Color(0xFFC81E1E);
  static const Color dangerBg = Color(0xFFFEF2F2);
  static const Color warning = Color(0xFFB45309);
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color success = Color(0xFF079447);
  static const Color successBg = Color(0xFFECFDF3);
  static const Color surface = Color(0xFFF4F6FA);
  static const Color border = Color(0xFFDCE6F3);
  static const Color ink = Color(0xFF111827);
}

String _sTr(BuildContext context, String ku, String ar, String en) {
  try {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  } catch (_) {
    return ku;
  }
}

TextDirection _sDir(BuildContext context) {
  try {
    return RenmaLanguageScope.read(context).textDirection;
  } catch (_) {
    return TextDirection.rtl;
  }
}

// ============================================================================
// 1. DRUG SAFETY & INTERACTION SHIELD (قەڵغانی سەلامەتیی دەرمان)
// ============================================================================
class RenmaSafetyWarning {
  const RenmaSafetyWarning({
    required this.severity, // 'critical' or 'caution'
    required this.titleKu,
    required this.titleAr,
    required this.titleEn,
    required this.detailKu,
    required this.detailAr,
    required this.detailEn,
  });

  final String severity;
  final String titleKu;
  final String titleAr;
  final String titleEn;
  final String detailKu;
  final String detailAr;
  final String detailEn;

  bool get isCritical => severity == 'critical';
}

class RenmaDrugSafetyEngine {
  static String _norm(String input) {
    return input
        .toLowerCase()
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('ة', 'ە')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا');
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final n in needles) {
      if (haystack.contains(_norm(n))) return true;
    }
    return false;
  }

  static const _penicillins = [
    'penicillin',
    'amoxicillin',
    'amoxil',
    'augmentin',
    'co-amoxiclav',
    'ampicillin',
    'cloxacillin',
    'piperacillin',
    'پەنسیلین',
    'پەنسلین',
    'ئەمۆکسیسلین',
    'ئۆگمەنتین',
    'اموكسيسيلين',
    'اوغمنتين',
    'بنسلين',
  ];

  static const _cephalosporins = [
    'cephalosporin',
    'ceftriaxone',
    'cefixime',
    'cephalexin',
    'cefuroxime',
    'cefotaxime',
    'cefdinir',
    'سێفالۆسپۆرین',
    'سیفتریاکسۆن',
    'سیفیکسایم',
    'سيفالكسين',
  ];

  static const _nsaids = [
    'ibuprofen',
    'brufen',
    'diclofenac',
    'voltaren',
    'naproxen',
    'mefenamic',
    'ponstan',
    'meloxicam',
    'ketorolac',
    'indomethacin',
    'celecoxib',
    'nsaid',
    'ئایبۆپڕۆفین',
    'ئیبۆپڕۆفین',
    'پڕۆفین',
    'ڤۆڵتارین',
    'دیکلۆفیناک',
    'بونستان',
    'بروفين',
    'فولتارين',
  ];

  static const _aspirin = [
    'aspirin',
    'acetylsalicylic',
    'aspicot',
    'cardiprin',
    'ئەسپرین',
    'اسبرين',
  ];

  static const _sulfa = [
    'sulfa',
    'sulfamethoxazole',
    'bactrim',
    'septrin',
    'cotrimoxazole',
    'سولفا',
    'باکتریم',
  ];

  static const _warfarin = [
    'warfarin',
    'coumadin',
    'وارفارین',
    'وارفرين',
  ];

  static const _nitrates = [
    'nitroglycerin',
    'isosorbide',
    'angised',
    'monoket',
    'نیترات',
    'انجيسيد',
  ];

  static const _pde5 = [
    'sildenafil',
    'viagra',
    'tadalafil',
    'cialis',
    'vardenafil',
    'ڤیاگرا',
    'سیالیس',
    'فياغرا',
  ];

  static const _steroids = [
    'prednisolone',
    'prednisone',
    'dexamethasone',
    'hydrocortisone',
    'methylprednisolone',
    'betamethasone',
    'دیکادرۆن',
    'دێکسامیسازۆن',
    'پریدنیزۆلۆن',
    'کۆرتیزۆن',
  ];

  static const _betaBlockers = [
    'propranolol',
    'inderal',
    'atenolol',
    'carvedilol',
    'bisoprolol',
    'metoprolol',
    'ئیندێڕاڵ',
    'پڕۆپڕانۆلۆل',
  ];

  static const _aceInhibitors = [
    'lisinopril',
    'enalapril',
    'ramipril',
    'captopril',
    'perindopril',
    'کاپتۆپریل',
    'لیزینۆپریل',
  ];

  static const _potassiumSparing = [
    'spironolactone',
    'aldactone',
    'amiloride',
    'potassium chloride',
    'سپایرۆنۆلاکتۆن',
    'الدكتون',
  ];

  static const _clopidogrel = [
    'clopidogrel',
    'plavix',
    'پلاڤیکس',
    'بلافيكس',
  ];

  static const _omeprazole = [
    'omeprazole',
    'esomeprazole',
    'nexium',
    'ئۆمیپرازۆل',
    'نیکسیۆم',
  ];

  static const _fluoroquinolones = [
    'ciprofloxacin',
    'levofloxacin',
    'moxifloxacin',
    'سیپڕۆفلۆکساسین',
    'لیڤۆفلۆکساسین',
  ];

  static const _metformin = [
    'metformin',
    'glucophage',
    'گلوکۆفاژ',
    'میتفۆرمین',
  ];

  static List<RenmaSafetyWarning> evaluate({
    required String newMedicationsText,
    required List<String> existingMedicationsList,
    required List<String> patientAllergies,
    required List<String> patientChronicDiseases,
  }) {
    final warnings = <RenmaSafetyWarning>[];
    final newMed = _norm(newMedicationsText);
    if (newMed.trim().isEmpty && existingMedicationsList.isEmpty) {
      return warnings;
    }

    final combinedMeds = _norm(
      '$newMedicationsText ${existingMedicationsList.join(' ')}',
    );
    final allergyText = _norm(patientAllergies.join(' '));
    final chronicText = _norm(patientChronicDiseases.join(' '));

    // --- A) ALLERGY CROSS-REACTIVITY CHECKS ---
    if (_containsAny(allergyText, _penicillins) &&
        _containsAny(combinedMeds, _penicillins)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'مەترسیی هەستیاریی پەنسیلین!',
        titleAr: 'خطر حساسية البنسلين!',
        titleEn: 'Penicillin Allergy Alert!',
        detailKu:
            'نەخۆش هەستیاریی تۆمارکراوی بە پەنسیلین هەیە، بەڵام دەرمانێکی گرووپی پەنسیلین (وەک Amoxicillin یان Augmentin) لە ڕەچەتەکەدایە.',
        detailAr:
            'لدى المريض حساسية مسجلة للبنسلين، ويوجد دواء من نفس المجموعة (مثل Amoxicillin أو Augmentin) في الوصفة.',
        detailEn:
            'Patient has a recorded Penicillin allergy, and a penicillin-class drug (e.g., Amoxicillin/Augmentin) is present.',
      ));
    }

    if (_containsAny(allergyText, _penicillins) &&
        _containsAny(combinedMeds, _cephalosporins)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'ئاگاداریی هەستیاریی هاوبەش (پەنسیلین و سێفالۆسپۆرین)',
        titleAr: 'تنبيه حساسية متصالبة (البنسلين والسيفالوسبورين)',
        titleEn: 'Cross-Reactivity Caution (Penicillin / Cephalosporin)',
        detailKu:
            'نەخۆش هەستیاری بە پەنسیلین هەیە؛ لە پێدانی دەرمانی سێفالۆسپۆرین (وەک Ceftriaxone/Cefixime) وریا بە.',
        detailAr:
            'لدى المريض حساسية للبنسلين؛ يُرجى الحذر عند وصف السيفالوسبورينات.',
        detailEn:
            'Patient is allergic to Penicillin; use caution with Cephalosporins due to possible cross-reactivity.',
      ));
    }

    if (_containsAny(allergyText, [..._nsaids, ..._aspirin]) &&
        _containsAny(combinedMeds, [..._nsaids, ..._aspirin])) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'مەترسیی هەستیاریی NSAIDs / ئەسپرین!',
        titleAr: 'خطر حساسية مضادات الالتهاب / الأسبرين!',
        titleEn: 'NSAID / Aspirin Allergy Alert!',
        detailKu:
            'نەخۆش هەستیاری بە ئەسپرین یان NSAIDs هەیە، بەڵام دەرمانی ئازارشکێنی هەمان گرووپ (وەک Ibuprofen/Diclofenac/Aspirin) نووسراوە.',
        detailAr:
            'لدى المريض حساسية للأسبرين أو مضادات الالتهاب غير الستيرويدية، ويوجد دواء من نفس المجموعة.',
        detailEn:
            'Patient has an Aspirin/NSAID allergy, and a drug from this group is listed.',
      ));
    }

    if (_containsAny(allergyText, _sulfa) &&
        _containsAny(combinedMeds, _sulfa)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'مەترسیی هەستیاریی سولفا (Sulfa)!',
        titleAr: 'خطر حساسية السلفا!',
        titleEn: 'Sulfa Allergy Alert!',
        detailKu:
            'نەخۆش هەستیاریی تۆمارکراوی بە دەرمانی سولفا هەیە (وەک Bactrim/Septrin).',
        detailAr: 'لدى المريض حساسية مسجلة لأدوية السلفا.',
        detailEn: 'Patient has a documented Sulfonamide allergy.',
      ));
    }

    // --- B) CHRONIC CONDITION CONTRAINDICATIONS ---
    final hasKidney = _containsAny(
      chronicText,
      ['kidney', 'renal', 'گورچیلە', 'كلى', 'الكلى'],
    );
    final hasAsthma = _containsAny(
      chronicText,
      ['asthma', 'ڕەبۆ', 'الربو'],
    );
    final hasDiabetes = _containsAny(
      chronicText,
      ['diabetes', 'شەکرە', 'السكري'],
    );
    final hasHypertension = _containsAny(
      chronicText,
      ['hypertension', 'پەستانی خوێن', 'ضغط الدم'],
    );

    if (hasKidney && _containsAny(combinedMeds, _nsaids)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'ئاگاداریی گورچیلە: NSAIDs لەگەڵ سستی گورچیلە!',
        titleAr: 'تحذير الكلى: مضادات الالتهاب مع مرض الكلى المزمن!',
        titleEn: 'Renal Alert: NSAIDs with Chronic Kidney Disease!',
        detailKu:
            'نەخۆش کێشەی گورچیلەی هەیە؛ دەرمانەکانی NSAIDs (وەک Ibuprofen/Diclofenac) دەبنە هۆی زیانی زیاتر بۆ گورچیلە.',
        detailAr:
            'المريض يعاني من مرض الكلى المزمن؛ قد تسبب مضادات الالتهاب تدهور وظائف الكلى.',
        detailEn:
            'Patient has chronic kidney disease; NSAIDs carry significant nephrotoxicity risk.',
      ));
    }

    if (hasKidney && _containsAny(combinedMeds, _metformin)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'ئاگاداریی گورچیلە بۆ Metformin',
        titleAr: 'تنبيه الكلى لدواء Metformin',
        titleEn: 'Renal Caution for Metformin',
        detailKu:
            'نەخۆش کێشەی گورچیلەی هەیە؛ تکایە پێش پێدانی Metformin دڵنیابە لە ڕێژەی eGFR و Creatinine.',
        detailAr:
            'يرجى التحقق من وظائف الكلى (eGFR/Creatinine) قبل وصف Metformin.',
        detailEn:
            'Check eGFR/Creatinine before prescribing or continuing Metformin in kidney disease.',
      ));
    }

    if (hasAsthma &&
        _containsAny(combinedMeds, ['propranolol', 'inderal', 'ئیندێڕاڵ', 'پڕۆپڕانۆلۆل'])) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'مەترسیی تەنگەنەفەسی: Propranolol لەگەڵ ڕەبۆ!',
        titleAr: 'خطر تشنج القصبات: Propranolol مع الربو!',
        titleEn: 'Asthma Alert: Non-Selective Beta-Blocker!',
        detailKu:
            'نەخۆش ڕەبۆی هەیە؛ دەرمانی Propranolol/Inderal دەبێتە هۆی توندبوونی تەنگەنەفەسی.',
        detailAr:
            'المريض مصاب بالربو؛ قد يسبب Propranolol تضيقاً خطيراً في الشعب الهوائية.',
        detailEn:
            'Non-selective beta-blockers like Propranolol can trigger severe bronchospasm in Asthma.',
      ));
    }

    if (hasDiabetes && _containsAny(combinedMeds, _steroids)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'ئاگاداریی شەکرە: ستیرۆید (کۆرتیزۆن) شەکرە بەرز دەکاتەوە',
        titleAr: 'تنبيه السكري: الكورتيزون يرفع سكر الدم',
        titleEn: 'Diabetes Caution: Steroids Raise Blood Glucose',
        detailKu:
            'نەخۆش شەکرەی هەیە؛ بەکارهێنانی Prednisolone یان Dexamethasone پێویستی بە چاودێریی وردی شەکرە هەیە.',
        detailAr:
            'المريض مصاب بالسكري؛ استخدام الكورتيزون يتطلب مراقبة دقيقة لمستوى السكر.',
        detailEn:
            'Corticosteroids can significantly elevate blood glucose in diabetic patients.',
      ));
    }

    if (hasHypertension && _containsAny(combinedMeds, _nsaids)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'ئاگاداریی فشاری خوێن: NSAIDs فشار بەرز دەکەنەوە',
        titleAr: 'تنبيه ضغط الدم: مضادات الالتهاب ترفع الضغط',
        titleEn: 'Blood Pressure Caution: NSAIDs',
        detailKu:
            'بەکارهێنانی بەردەوامی NSAIDs لە نەخۆشی فشاری خوێندا کاریگەریی دەرمانەکانی زەخت کەم دەکاتەوە.',
        detailAr:
            'الاستخدام المتكرر لمضادات الالتهاب قد يرفع ضغط الدم ويقلل فعالية أدوية الضغط.',
        detailEn:
            'Frequent NSAID use can elevate blood pressure and blunt antihypertensive efficacy.',
      ));
    }

    // --- C) MAJOR DRUG-DRUG INTERACTIONS ---
    if (_containsAny(combinedMeds, _warfarin) &&
        _containsAny(combinedMeds, [..._aspirin, ..._nsaids])) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'کارلێکی مەترسیداری خوێنبەربوون: Warfarin + Aspirin/NSAIDs!',
        titleAr: 'تفاعل نزيف خطير: Warfarin مع الأسبرين أو مضادات الالتهاب!',
        titleEn: 'Major Bleeding Interaction: Warfarin + Aspirin/NSAIDs!',
        detailKu:
            'تێکەڵکردنی Warfarin لەگەڵ Aspirin یان NSAIDs مەترسیی خوێنبەربوونی ناوخۆیی زۆر زیاد دەکات.',
        detailAr:
            'الجمع بين Warfarin والأسبرين أو مضادات الالتهاب يرفع خطر النزيف بشكل خطير.',
        detailEn:
            'Combining Warfarin with Aspirin or NSAIDs sharply increases major bleeding risk.',
      ));
    }

    if (_containsAny(combinedMeds, _nitrates) &&
        _containsAny(combinedMeds, _pde5)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'critical',
        titleKu: 'کارلێکی زۆر مەترسیدار: Nitrates + Sildenafil/Tadalafil!',
        titleAr: 'تفاعل خطير جداً: النترات مع Sildenafil/Tadalafil!',
        titleEn: 'Life-Threatening Interaction: Nitrates + PDE5 Inhibitors!',
        detailKu:
            'بەکارهێنانی هاوکاتی Nitrates و Sildenafil/Tadalafil دەبێتە هۆی دابەزینی کتوپڕ و مەترسیداری پەستانی خوێن.',
        detailAr:
            'يمنع الجمع بين النترات و Sildenafil/Tadalafil لخطر هبوط الضغط الحاد.',
        detailEn:
            'Co-administration causes severe, potentially fatal hypotension.',
      ));
    }

    if (_containsAny(combinedMeds, _clopidogrel) &&
        _containsAny(combinedMeds, _omeprazole)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'کارلێکی دەرمان: Clopidogrel (Plavix) + Omeprazole',
        titleAr: 'تفاعل دوائي: Clopidogrel مع Omeprazole',
        titleEn: 'Drug Interaction: Clopidogrel + Omeprazole',
        detailKu:
            'دەرمانی Omeprazole/Esomeprazole کاریگەریی Plavix کەم دەکاتەوە؛ لەبری ئەوە Pantoprazole باشترە.',
        detailAr:
            'يقلل Omeprazole من فعالية Clopidogrel؛ يُفضل استخدام Pantoprazole كبديل.',
        detailEn:
            'Omeprazole/Esomeprazole can reduce Clopidogrel antiplatelet activation; consider Pantoprazole.',
      ));
    }

    if (_containsAny(combinedMeds, _aceInhibitors) &&
        _containsAny(combinedMeds, _potassiumSparing)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'کارلێکی پۆتاسیۆم: ACE Inhibitor + Spironolactone',
        titleAr: 'تنبيه البوتاسيوم: مثبط ACE مع Spironolactone',
        titleEn: 'Hyperkalemia Risk: ACE Inhibitor + Potassium-Sparing',
        detailKu:
            'بەیەکەوە بەکارهێنانیان ڕێژەی پۆتاسیۆم لە خوێندا بەرز دەکاتەوە؛ پێویستی بە پشکنینی خوێن هەیە.',
        detailAr:
            'الجمع بينهما قد يرفع البوتاسيوم في الدم؛ يُنصح بمراقبة مستويات البوتاسيوم.',
        detailEn:
            'Combination increases risk of hyperkalemia; monitor serum potassium.',
      ));
    }

    if (_containsAny(combinedMeds, _fluoroquinolones) &&
        _containsAny(combinedMeds, _steroids)) {
      warnings.add(const RenmaSafetyWarning(
        severity: 'caution',
        titleKu: 'ئاگاداریی کارلێک: Ciprofloxacin/Levofloxacin + ستیرۆید',
        titleAr: 'تحذير تفاعل: الفلوروكينولونات مع الكورتيزون',
        titleEn: 'Tendon Risk: Fluoroquinolone + Corticosteroid',
        detailKu:
            'تێکەڵکردنیان مەترسیی هەوکردن و پچڕانی ژێی ماسولکە (Tendinitis) زیاد دەکات بەتایبەت لە کەسانی بەتەمەندا.',
        detailAr:
            'يزيد الجمع بينهما من خطر التهاب أو تمزق الأوتار خاصة لدى كبار السن.',
        detailEn:
            'Concurrent fluoroquinolones and corticosteroids increase tendinitis/tendon rupture risk.',
      ));
    }

    return warnings;
  }
}

class RenmaDrugSafetyBanner extends StatelessWidget {
  const RenmaDrugSafetyBanner({
    super.key,
    required this.warnings,
    this.compact = false,
  });

  final List<RenmaSafetyWarning> warnings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) return const SizedBox.shrink();
    final hasCritical = warnings.any((w) => w.isCritical);
    final borderColor =
        hasCritical ? _SmartColors.danger : _SmartColors.warning;
    final bgColor =
        hasCritical ? _SmartColors.dangerBg : _SmartColors.warningBg;

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(top: compact ? 8 : 0, bottom: compact ? 6 : 14),
      padding: EdgeInsets.all(compact ? 11 : 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasCritical
                    ? Icons.gpp_bad_rounded
                    : Icons.shield_outlined,
                color: borderColor,
                size: compact ? 20 : 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _sTr(
                    context,
                    'قەڵغانی سەلامەتیی دەرمان (${warnings.length} هۆشداری)',
                    'درع سلامة الأدوية (${warnings.length} تنبيه)',
                    'Drug Safety Shield (${warnings.length} alerts)',
                  ),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: compact ? 13 : 14.5,
                    color: borderColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...warnings.map((w) {
            final c = w.isCritical ? _SmartColors.danger : _SmartColors.warning;
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _sTr(context, w.titleKu, w.titleAr, w.titleEn),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      color: c,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _sTr(context, w.detailKu, w.detailAr, w.detailEn),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.black87,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ============================================================================
// 2. VOICE-ASSISTED CLINICAL ENTRY (یاریدەدەری دەنگیی پزیشک — Web Speech API)
// ============================================================================
class RenmaVoiceDictationButton extends StatefulWidget {
  const RenmaVoiceDictationButton({
    super.key,
    required this.targetController,
    this.onTextAppended,
    this.langCode = 'ar-IQ',
  });

  final TextEditingController targetController;
  final VoidCallback? onTextAppended;
  final String langCode;

  @override
  State<RenmaVoiceDictationButton> createState() =>
      _RenmaVoiceDictationButtonState();
}

class _RenmaVoiceDictationButtonState extends State<RenmaVoiceDictationButton> {
  static bool _scriptInjected = false;
  static int _serial = 0;

  late final String _reqId;
  bool _listening = false;
  StreamSubscription<html.Event>? _resultSub;
  StreamSubscription<html.Event>? _endSub;
  StreamSubscription<html.Event>? _errorSub;

  @override
  void initState() {
    super.initState();
    _reqId = 'renma_voice_${_serial++}';
    _ensureSpeechScript();
  }

  void _ensureSpeechScript() {
    if (!kIsWeb || _scriptInjected) return;
    _scriptInjected = true;
    const id = 'renma_web_speech_helper_v1';
    if (html.document.getElementById(id) != null) return;
    final script = html.ScriptElement()
      ..id = id
      ..innerHtml = r'''
        window._renmaActiveRecognition = null;
        window.addEventListener('renma_voice_start', function(e) {
          try {
            const detail = e.detail || {};
            const reqId = detail.id || '';
            const lang = detail.lang || 'ar-IQ';
            const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
            if (!SR) {
              window.dispatchEvent(new CustomEvent('renma_voice_error', { detail: { id: reqId, code: 'unsupported' } }));
              return;
            }
            if (window._renmaActiveRecognition) {
              try { window._renmaActiveRecognition.stop(); } catch (_) {}
            }
            const rec = new SR();
            rec.lang = lang;
            rec.continuous = false;
            rec.interimResults = false;
            rec.onresult = function(ev) {
              let transcript = '';
              for (let i = ev.resultIndex; i < ev.results.length; i++) {
                transcript += ev.results[i][0].transcript;
              }
              window.dispatchEvent(new CustomEvent('renma_voice_result', { detail: { id: reqId, text: transcript } }));
            };
            rec.onerror = function(ev) {
              window.dispatchEvent(new CustomEvent('renma_voice_error', { detail: { id: reqId, code: ev.error || 'error' } }));
            };
            rec.onend = function() {
              window._renmaActiveRecognition = null;
              window.dispatchEvent(new CustomEvent('renma_voice_end', { detail: { id: reqId } }));
            };
            window._renmaActiveRecognition = rec;
            rec.start();
          } catch (err) {
            window.dispatchEvent(new CustomEvent('renma_voice_error', { detail: { id: (e.detail && e.detail.id) || '', code: 'exception' } }));
          }
        });
        window.addEventListener('renma_voice_stop', function() {
          if (window._renmaActiveRecognition) {
            try { window._renmaActiveRecognition.stop(); } catch (_) {}
            window._renmaActiveRecognition = null;
          }
        });
        window.addEventListener('renma_tts_speak', function(e) {
          try {
            if (!('speechSynthesis' in window)) return;
            window.speechSynthesis.cancel();
            const d = e.detail || {};
            const utter = new SpeechSynthesisUtterance(d.text || '');
            utter.lang = d.lang || 'ar-SA';
            utter.rate = 0.92;
            window.speechSynthesis.speak(utter);
          } catch (_) {}
        });
      ''';
    html.document.body?.children.add(script);
  }

  void _toggleListening() {
    if (!kIsWeb) return;
    if (_listening) {
      html.window.dispatchEvent(html.CustomEvent('renma_voice_stop'));
      setState(() => _listening = false);
      return;
    }

    _resultSub?.cancel();
    _endSub?.cancel();
    _errorSub?.cancel();

    _resultSub = html.window.on['renma_voice_result'].listen((event) {
      final ce = event as html.CustomEvent;
      final detail = ce.detail;
      if (detail is Map && detail['id'] == _reqId) {
        final spoken = (detail['text'] ?? '').toString().trim();
        if (spoken.isNotEmpty) {
          final current = widget.targetController.text.trim();
          widget.targetController.text =
              current.isEmpty ? spoken : '$current $spoken';
          widget.targetController.selection = TextSelection.collapsed(
            offset: widget.targetController.text.length,
          );
          widget.onTextAppended?.call();
        }
      }
    });

    _endSub = html.window.on['renma_voice_end'].listen((event) {
      final ce = event as html.CustomEvent;
      final detail = ce.detail;
      if (detail is Map && detail['id'] == _reqId && mounted) {
        setState(() => _listening = false);
      }
    });

    _errorSub = html.window.on['renma_voice_error'].listen((event) {
      final ce = event as html.CustomEvent;
      final detail = ce.detail;
      if (detail is Map && detail['id'] == _reqId && mounted) {
        setState(() => _listening = false);
        final code = (detail['code'] ?? '').toString();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            code == 'unsupported'
                ? _sTr(
                    context,
                    'وێبگەڕەکەت پشتگیری نووسینی دەنگی ناکات (لە Google Chrome تاقی بکەرەوە).',
                    'المتصفح لا يدعم الإملاء الصوتي (استخدم Google Chrome).',
                    'Voice dictation is not supported in this browser (use Chrome).',
                  )
                : _sTr(
                    context,
                    'مۆڵەتی مایکرۆفۆن بدە و دووبارە قسە بکە ($code).',
                    'اسمح باستخدام الميكروفون ثم تحدث مجدداً ($code).',
                    'Allow microphone access and speak again ($code).',
                  ),
          ),
          backgroundColor: Colors.orange.shade800,
        ));
      }
    });

    setState(() => _listening = true);
    html.window.dispatchEvent(
      html.CustomEvent('renma_voice_start', detail: {
        'id': _reqId,
        'lang': widget.langCode,
      }),
    );
  }

  @override
  void dispose() {
    _resultSub?.cancel();
    _endSub?.cancel();
    _errorSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();
    return Tooltip(
      message: _listening
          ? _sTr(context, 'گوێدەگرێت... بۆ وەستان کلیک بکە',
              'جارٍ الاستماع... اضغط للإيقاف', 'Listening... tap to stop')
          : _sTr(context, 'نووسین بە دەنگ (قسە بکە)',
              'الإملاء الصوتي (تحدث)', 'Voice dictation (speak)'),
      child: IconButton(
        onPressed: _toggleListening,
        icon: Icon(
          _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
          color: _listening ? _SmartColors.danger : _SmartColors.teal,
        ),
      ),
    );
  }
}

// ============================================================================
// 3. DYNAMIC LAB & VITALS CHARTING (هێڵکاریی فەحسەکان + فەحسەکەم چییە؟)
// ============================================================================
class _LabMetricDef {
  const _LabMetricDef({
    required this.key,
    required this.nameKu,
    required this.nameAr,
    required this.nameEn,
    required this.unit,
    required this.minNormal,
    required this.maxNormal,
    required this.hasSecondary,
    required this.explainKu,
    required this.explainAr,
    required this.explainEn,
    required this.color,
  });

  final String key;
  final String nameKu;
  final String nameAr;
  final String nameEn;
  final String unit;
  final double minNormal;
  final double maxNormal;
  final bool hasSecondary;
  final String explainKu;
  final String explainAr;
  final String explainEn;
  final Color color;
}

const List<_LabMetricDef> _kLabMetrics = [
  _LabMetricDef(
    key: 'glucose_fasting',
    nameKu: 'شەکرەی خوێن (بێ نان)',
    nameAr: 'سكر الدم الصائم',
    nameEn: 'Fasting Glucose',
    unit: 'mg/dL',
    minNormal: 70,
    maxNormal: 100,
    hasSecondary: false,
    explainKu:
        'ڕێژەی شەکر لە خوێندا دوای ٨ کاتژمێر نان نەخواردن. نێوان ٧٠ تا ١٠٠ ئاساییە، سەروو ١٢٦ نیشانەی بەرزیی شەکرەیە و پێویستی بە بەدواداچوونی پزیشکە.',
    explainAr:
        'مستوى السكر بعد صيام ٨ ساعات. المعدل الطبيعي ٧٠–١٠٠ ملغ/دسل.',
    explainEn:
        'Blood sugar after 8 hours fasting. Typical normal range is 70–100 mg/dL.',
    color: Color(0xFF0E52D9),
  ),
  _LabMetricDef(
    key: 'hba1c',
    nameKu: 'شەکرەی سێ مانگە (HbA1c)',
    nameAr: 'السكر التراكمي (HbA1c)',
    nameEn: 'HbA1c',
    unit: '%',
    minNormal: 4.0,
    maxNormal: 5.6,
    hasSecondary: false,
    explainKu:
        'تێکڕای شەکرەی خوێن لە ماوەی ٣ مانگی ڕابردوودا نیشان دەدات. خوار ٥.٧٪ ئاساییە، ٥.٧–٦.٤٪ قۆناغی پێش شەکرەیە.',
    explainAr:
        'يقيس متوسط سكر الدم خلال آخر ٣ أشهر. أقل من ٥.٧٪ طبيعي.',
    explainEn:
        'Reflects average blood sugar over the past 3 months. Below 5.7% is normal.',
    color: Color(0xFF7C3AED),
  ),
  _LabMetricDef(
    key: 'blood_pressure',
    nameKu: 'پەستانی خوێن (زەخت)',
    nameAr: 'ضغط الدم',
    nameEn: 'Blood Pressure',
    unit: 'mmHg',
    minNormal: 90,
    maxNormal: 120,
    hasSecondary: true,
    explainKu:
        'ژمارەی سەرەوە (Systolic) ئاساییە خوار ١٢٠ بێت و خوارەوە (Diastolic) خوار ٨٠. بەرزیی بەردەوام پێویستی بە ڕاوێژی پزیشکە.',
    explainAr:
        'الضغط الطبيعي أقل من ١٢٠/٨٠ ملم زئبق.',
    explainEn:
        'Normal blood pressure is below 120/80 mmHg.',
    color: Color(0xFFC81E1E),
  ),
  _LabMetricDef(
    key: 'cholesterol',
    nameKu: 'چەوری خوێن (Cholesterol)',
    nameAr: 'الكوليسترول الكلي',
    nameEn: 'Total Cholesterol',
    unit: 'mg/dL',
    minNormal: 120,
    maxNormal: 200,
    hasSecondary: false,
    explainKu:
        'ڕێژەی چەوریی گشتی لە خوێندا. خوار ٢٠٠ باشە؛ بەرزیی چەوری مەترسیی گیرانی بۆرییەکانی دڵ زیاد دەکات.',
    explainAr: 'المستوى المرغوب أقل من ٢٠٠ ملغ/دسل للحفاظ على صحة القلب.',
    explainEn: 'Desirable total cholesterol is below 200 mg/dL.',
    color: Color(0xFFD97706),
  ),
  _LabMetricDef(
    key: 'tsh',
    nameKu: 'غوددەی دەرەقی (TSH)',
    nameAr: 'هرمون الغدة الدرقية (TSH)',
    nameEn: 'Thyroid (TSH)',
    unit: 'mIU/L',
    minNormal: 0.4,
    maxNormal: 4.0,
    hasSecondary: false,
    explainKu:
        'چالاکیی غوددەی دەرەقی پێوانە دەکات. نێوان ٠.٤ تا ٤.٠ ئاساییە؛ بەرزییەکەی نیشانەی تەمەڵیی غوددە و نزمییەکەی نیشانەی زێدەچالاکییە.',
    explainAr: 'يقيس نشاط الغدة الدرقية. المعدل الطبيعي ٠.٤ إلى ٤.٠.',
    explainEn: 'Measures thyroid activity. Typical normal range is 0.4–4.0 mIU/L.',
    color: Color(0xFF0D9488),
  ),
  _LabMetricDef(
    key: 'hemoglobin',
    nameKu: 'خوێن (Hemoglobin)',
    nameAr: 'الهيموغلوبين (Hb)',
    nameEn: 'Hemoglobin (Hb)',
    unit: 'g/dL',
    minNormal: 12.0,
    maxNormal: 16.5,
    hasSecondary: false,
    explainKu:
        'ئاستی هیمۆگڵۆبینی خوێن نیشان دەدات. نزمییەکەی نیشانەی کەمخوێنی و ماندوێتییە (ئاسایی: ١٢–١٦.٥).',
    explainAr: 'يقيس قوة الدم؛ انخفاضه يشير إلى فقر الدم.',
    explainEn: 'Measures red blood cell oxygen-carrying protein (normal ~12–16.5 g/dL).',
    color: Color(0xFFBE123C),
  ),
  _LabMetricDef(
    key: 'vitamin_d',
    nameKu: 'ڤیتامین D',
    nameAr: 'فيتامين D',
    nameEn: 'Vitamin D',
    unit: 'ng/mL',
    minNormal: 30,
    maxNormal: 100,
    hasSecondary: false,
    explainKu:
        'گرنگە بۆ ئێسک، بەرگری و وزەی جەستە. نێوان ٣٠ تا ١٠٠ ئاساییە و خوار ٢٠ کەمیی توندە.',
    explainAr: 'ضروري لصحة العظام والمناعة. الطبيعي ٣٠–١٠٠ نانوغرام/مل.',
    explainEn: 'Essential for bone & immune health. Sufficient range is 30–100 ng/mL.',
    color: Color(0xFFEA580C),
  ),
  _LabMetricDef(
    key: 'creatinine',
    nameKu: 'فەحسی گورچیلە (Creatinine)',
    nameAr: 'وظيفة الكلى (Creatinine)',
    nameEn: 'Kidney (Creatinine)',
    unit: 'mg/dL',
    minNormal: 0.6,
    maxNormal: 1.3,
    hasSecondary: false,
    explainKu:
        'توانای پاڵاوتنی گورچیلەکان پیشان دەدات. نێوان ٠.٦ تا ١.٣ ئاساییە.',
    explainAr: 'يعكس كفاءة عمل الكلى. الطبيعي ٠.٦–١.٣ ملغ/دسل.',
    explainEn: 'Reflects kidney filtration efficiency. Typical normal is 0.6–1.3 mg/dL.',
    color: Color(0xFF0369A1),
  ),
];

class RenmaLabTrendsScreen extends StatefulWidget {
  const RenmaLabTrendsScreen({
    super.key,
    required this.patientPhone,
    required this.patientName,
    this.isDoctorUnlocked = false,
  });

  final String patientPhone;
  final String patientName;
  final bool isDoctorUnlocked;

  @override
  State<RenmaLabTrendsScreen> createState() => _RenmaLabTrendsScreenState();
}

class _RenmaLabTrendsScreenState extends State<RenmaLabTrendsScreen> {
  static const String _table = 'renma_patient_lab_trends';
  String _selectedKey = _kLabMetrics.first.key;
  List<Map<String, dynamic>> _allReadings = [];
  bool _loading = true;

  String get _localKey => 'renma_lab_trends_${widget.patientPhone.trim()}';

  _LabMetricDef get _currentMetric =>
      _kLabMetrics.firstWhere((m) => m.key == _selectedKey,
          orElse: () => _kLabMetrics.first);

  @override
  void initState() {
    super.initState();
    _loadReadings();
  }

  Future<void> _loadReadings() async {
    List<Map<String, dynamic>> loaded = [];
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_localKey];
        if (raw != null && raw.trim().isNotEmpty) {
          final dec = jsonDecode(raw);
          if (dec is List) {
            loaded = dec
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      } catch (_) {}
    }

    try {
      final rows = await Supabase.instance.client
          .from(_table)
          .select()
          .eq('patient_phone', widget.patientPhone.trim())
          .order('reading_date', ascending: true)
          .order('created_at', ascending: true);
      loaded = List<Map<String, dynamic>>.from(rows);
      if (kIsWeb) {
        html.window.localStorage[_localKey] = jsonEncode(loaded);
      }
    } catch (_) {
      // Offline or SQL not run yet — localStorage works seamlessly
    }

    if (mounted) {
      setState(() {
        _allReadings = loaded;
        _loading = false;
      });
    }
  }

  void _saveLocal() {
    if (!kIsWeb) return;
    try {
      html.window.localStorage[_localKey] = jsonEncode(_allReadings);
    } catch (_) {}
  }

  double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse((v ?? '').toString()) ?? 0.0;
  }

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _showAddReadingDialog() async {
    final metric = _currentMetric;
    final valCtrl = TextEditingController();
    final secCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    DateTime pickedDate = DateTime.now();
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: _sDir(context),
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              title: Text(
                '${_sTr(context, 'تۆمارکردنی ژمارەی نوێ', 'إضافة قراءة جديدة', 'Add new reading')}: ${_sTr(context, metric.nameKu, metric.nameAr, metric.nameEn)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: _SmartColors.navy,
                ),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: valCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: metric.hasSecondary
                            ? _sTr(context, 'ژمارەی سەرەوە (Systolic)',
                                'الضغط الأعلى', 'Systolic')
                            : '${_sTr(context, 'ئەنجام', 'النتيجة', 'Result')} (${metric.unit})',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    if (metric.hasSecondary) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: secCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: _sTr(context, 'ژمارەی خوارەوە (Diastolic)',
                              'الضغط الأدنى', 'Diastolic'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final p = await showDatePicker(
                          context: dialogCtx,
                          initialDate: pickedDate,
                          firstDate: DateTime(2018),
                          lastDate: DateTime(2035),
                        );
                        if (p != null) setDialogState(() => pickedDate = p);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F9FE),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _SmartColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded,
                                color: _SmartColors.navy),
                            const SizedBox(width: 8),
                            Text(
                              '${_sTr(context, 'بەروار', 'التاريخ', 'Date')}: ${_dateStr(pickedDate)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        labelText: _sTr(context, 'تێبینی (ئارەزوومەندانە)',
                            'ملاحظة (اختياري)', 'Note (optional)'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_sTr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: _SmartColors.teal),
                  onPressed: saving
                      ? null
                      : () async {
                          final rawV =
                              valCtrl.text.trim().replaceAll(',', '.');
                          final v = double.tryParse(rawV);
                          if (v == null || v <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(_sTr(
                                  context,
                                  'تکایە ژمارەیەکی دروست بنووسە.',
                                  'يرجى إدخال رقم صحيح.',
                                  'Please enter a valid number.')),
                              backgroundColor: Colors.orange,
                            ));
                            return;
                          }
                          final secV = metric.hasSecondary
                              ? double.tryParse(
                                  secCtrl.text.trim().replaceAll(',', '.'))
                              : null;

                          setDialogState(() => saving = true);
                          final rec = <String, dynamic>{
                            'patient_phone': widget.patientPhone.trim(),
                            'metric_key': metric.key,
                            'metric_value': v,
                            'secondary_value': secV,
                            'reading_date': _dateStr(pickedDate),
                            'note': noteCtrl.text.trim(),
                            'recorded_by_role':
                                widget.isDoctorUnlocked ? 'doctor' : 'patient',
                          };

                          bool cloudOk = false;
                          try {
                            await Supabase.instance.client
                                .from(_table)
                                .insert(rec);
                            cloudOk = true;
                          } catch (_) {}

                          if (cloudOk) {
                            await _loadReadings();
                          } else {
                            setState(() {
                              _allReadings.add({
                                'id':
                                    'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
                                ...rec,
                              });
                              _allReadings.sort((a, b) =>
                                  (a['reading_date'] ?? '')
                                      .toString()
                                      .compareTo((b['reading_date'] ?? '')
                                          .toString()));
                            });
                            _saveLocal();
                          }
                          if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        },
                  icon: const Icon(Icons.check_rounded),
                  label: Text(_sTr(context, 'تۆمارکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      valCtrl.dispose();
      secCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  Future<void> _deleteReading(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    try {
      if (!id.startsWith('LOCAL-')) {
        await Supabase.instance.client.from(_table).delete().eq('id', id);
      }
    } catch (_) {}
    setState(() {
      _allReadings.removeWhere((r) => r['id'].toString() == id);
    });
    _saveLocal();
  }

  @override
  Widget build(BuildContext context) {
    final metric = _currentMetric;
    final series = _allReadings
        .where((r) => (r['metric_key'] ?? '').toString() == metric.key)
        .toList()
      ..sort((a, b) => (a['reading_date'] ?? '')
          .toString()
          .compareTo((b['reading_date'] ?? '').toString()));

    final latest = series.isNotEmpty ? series.last : null;
    final latestVal = latest != null ? _asDouble(latest['metric_value']) : null;
    final latestSec = (latest != null && latest['secondary_value'] != null)
        ? _asDouble(latest['secondary_value'])
        : null;

    String statusText = '';
    Color statusColor = _SmartColors.success;
    if (latestVal != null) {
      if (latestVal > metric.maxNormal) {
        statusText = _sTr(context, 'بەرزە لە سنووری ئاسایی ↑',
            'أعلى من الطبيعي ↑', 'Above normal range ↑');
        statusColor = _SmartColors.danger;
      } else if (latestVal < metric.minNormal) {
        statusText = _sTr(context, 'نزمە لە سنووری ئاسایی ↓',
            'أقل من الطبيعي ↓', 'Below normal range ↓');
        statusColor = _SmartColors.warning;
      } else {
        statusText = _sTr(
            context, 'لە سنووری ئاساییدایە ✓', 'ضمن الطبيعي ✓', 'Within normal ✓');
        statusColor = _SmartColors.success;
      }
    }

    return Directionality(
      textDirection: _sDir(context),
      child: Scaffold(
        backgroundColor: _SmartColors.surface,
        appBar: AppBar(
          backgroundColor: _SmartColors.teal,
          foregroundColor: Colors.white,
          title: Text(
            _sTr(context, 'هێڵکاریی فەحسەکان (فەحسەکەم چییە؟)',
                'الرسوم البيانية للفحوصات', 'Smart Lab Charts & Guide'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddReadingDialog,
          backgroundColor: _SmartColors.teal,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_chart_rounded),
          label: Text(
            _sTr(context, 'تۆمارکردنی ئەنجامی نوێ', 'إضافة نتيجة', 'Add Reading'),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 780),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Metric Selector Chips
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _kLabMetrics.map((m) {
                            final selected = m.key == _selectedKey;
                            final count = _allReadings
                                .where((r) => r['metric_key'] == m.key)
                                .length;
                            return ChoiceChip(
                              selected: selected,
                              selectedColor: m.color,
                              label: Text(
                                '${_sTr(context, m.nameKu, m.nameAr, m.nameEn)}${count > 0 ? ' ($count)' : ''}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? Colors.white
                                      : _SmartColors.ink,
                                ),
                              ),
                              onSelected: (_) =>
                                  setState(() => _selectedKey = m.key),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),

                        // 2. Latest Value + Plain-Language Guide ("فەحسەکەم چییە؟")
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: metric.color, width: 1.6),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      _sTr(context, metric.nameKu, metric.nameAr,
                                          metric.nameEn),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: metric.color,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _SmartColors.successBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${_sTr(context, 'ئاسایی', 'الطبيعي', 'Normal')}: ${metric.minNormal}–${metric.maxNormal} ${metric.unit}',
                                      style: const TextStyle(
                                        color: _SmartColors.success,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _sTr(context, metric.explainKu,
                                    metric.explainAr, metric.explainEn),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.black87,
                                  height: 1.5,
                                ),
                              ),
                              if (latestVal != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: statusColor
                                            .withValues(alpha: 0.45)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${_sTr(context, 'دوایین پێوانە', 'آخر قراءة', 'Latest')}: ${latestVal.toStringAsFixed(latestVal == latestVal.roundToDouble() ? 0 : 1)}${latestSec != null ? '/${latestSec.toStringAsFixed(0)}' : ''} ${metric.unit}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 16,
                                          color: statusColor,
                                        ),
                                      ),
                                      Text(
                                        statusText,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 3. Visual Trend Graph (CustomPainter)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: _SmartColors.border, width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _sTr(
                                  context,
                                  'هێڵکاریی گۆڕانکاری بەپێی کات (ناوچەی سەوز = سنووری ئاسایی)',
                                  'الرسم البياني للتطور الزمني (المنطقة الخضراء = الطبيعي)',
                                  'Trend Graph Over Time (Green band = Normal range)',
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5,
                                  color: _SmartColors.navy,
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (series.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 34),
                                  child: Center(
                                    child: Text(
                                      _sTr(
                                        context,
                                        'هێشتا هیچ ئەنجامێک بۆ ئەم فەحسە تۆمار نەکراوە. کلیک لە «تۆمارکردنی ئەنجامی نوێ» بکە.',
                                        'لا توجد قراءات لهذا الفحص بعد.',
                                        'No readings logged yet. Tap Add Reading below.',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.black54,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                )
                              else
                                SizedBox(
                                  height: 230,
                                  width: double.infinity,
                                  child: CustomPaint(
                                    painter: _RenmaLabChartPainter(
                                      points: series
                                          .map((e) => _asDouble(e['metric_value']))
                                          .toList(),
                                      labels: series
                                          .map((e) => (e['reading_date'] ?? '')
                                              .toString())
                                          .toList(),
                                      minNormal: metric.minNormal,
                                      maxNormal: metric.maxNormal,
                                      lineColor: metric.color,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        if (series.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _SmartColors.border, width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _sTr(context, 'مێژووی پێوانەکان',
                                      'سجل القراءات', 'Reading History'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15.5,
                                    color: _SmartColors.navy,
                                  ),
                                ),
                                const Divider(),
                                ...series.reversed.map((r) {
                                  final v = _asDouble(r['metric_value']);
                                  final sec = r['secondary_value'] != null
                                      ? _asDouble(r['secondary_value'])
                                      : null;
                                  final outOfRange = v > metric.maxNormal ||
                                      v < metric.minNormal;
                                  return ListTile(
                                    dense: true,
                                    leading: CircleAvatar(
                                      radius: 16,
                                      backgroundColor: outOfRange
                                          ? _SmartColors.danger
                                          : _SmartColors.success,
                                      child: Icon(
                                        outOfRange
                                            ? Icons.priority_high_rounded
                                            : Icons.check_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                    title: Text(
                                      '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)}${sec != null ? '/${sec.toStringAsFixed(0)}' : ''} ${metric.unit}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: outOfRange
                                            ? _SmartColors.danger
                                            : _SmartColors.ink,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${r['reading_date'] ?? ''}${(r['note'] ?? '').toString().isNotEmpty ? ' • ${r['note']}' : ''}',
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Colors.redAccent,
                                          size: 20),
                                      onPressed: () => _deleteReading(r),
                                    ),
                                  );
                                }),
                              ],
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
}

class _RenmaLabChartPainter extends CustomPainter {
  const _RenmaLabChartPainter({
    required this.points,
    required this.labels,
    required this.minNormal,
    required this.maxNormal,
    required this.lineColor,
  });

  final List<double> points;
  final List<String> labels;
  final double minNormal;
  final double maxNormal;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const double padLeft = 42;
    const double padRight = 18;
    const double padTop = 18;
    const double padBottom = 30;
    final chartW = size.width - padLeft - padRight;
    final chartH = size.height - padTop - padBottom;
    if (chartW <= 0 || chartH <= 0) return;

    double minY = math.min(minNormal, points.reduce(math.min));
    double maxY = math.max(maxNormal, points.reduce(math.max));
    final span = math.max(1.0, maxY - minY);
    minY = math.max(0.0, minY - span * 0.15);
    maxY = maxY + span * 0.15;

    double yFor(double v) =>
        padTop + chartH - ((v - minY) / (maxY - minY)) * chartH;

    // 1. Shaded Normal Band
    final bandTop = yFor(maxNormal).clamp(padTop, padTop + chartH);
    final bandBottom = yFor(minNormal).clamp(padTop, padTop + chartH);
    canvas.drawRect(
      Rect.fromLTRB(padLeft, bandTop, padLeft + chartW, bandBottom),
      Paint()..color = const Color(0xFF16A34A).withValues(alpha: 0.12),
    );

    // 2. Grid lines + Y labels
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (int i = 0; i <= 4; i++) {
      final frac = i / 4.0;
      final val = minY + (maxY - minY) * frac;
      final y = yFor(val);
      canvas.drawLine(
          Offset(padLeft, y), Offset(padLeft + chartW, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: val.toStringAsFixed(val >= 10 ? 0 : 1),
          style: const TextStyle(fontSize: 10, color: Colors.black54),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - tp.height / 2));
    }

    // 3. Line & Points
    final path = Path();
    final coords = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? padLeft + chartW / 2
          : padLeft + (chartW * i / (points.length - 1));
      final y = yFor(points[i]);
      coords.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    if (coords.length > 1) {
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (int i = 0; i < coords.length; i++) {
      final pt = coords[i];
      final val = points[i];
      final outOfRange = val > maxNormal || val < minNormal;
      canvas.drawCircle(
        pt,
        6,
        Paint()..color = outOfRange ? const Color(0xFFC81E1E) : lineColor,
      );
      canvas.drawCircle(pt, 3, Paint()..color = Colors.white);

      final vTp = TextPainter(
        text: TextSpan(
          text: val.toStringAsFixed(val == val.roundToDouble() ? 0 : 1),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: outOfRange ? const Color(0xFFC81E1E) : Colors.black87,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      vTp.paint(canvas, Offset(pt.dx - vTp.width / 2, pt.dy - 19));

      // Date label at bottom (show first, last, and every few points)
      if (i == 0 ||
          i == coords.length - 1 ||
          coords.length <= 5 ||
          i % 2 == 0) {
        final rawDate = labels[i];
        final shortDate =
            rawDate.length >= 10 ? rawDate.substring(5) : rawDate;
        final dTp = TextPainter(
          text: TextSpan(
            text: shortDate,
            style: const TextStyle(fontSize: 9.5, color: Colors.black54),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        dTp.paint(
            canvas, Offset(pt.dx - dTp.width / 2, padTop + chartH + 8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RenmaLabChartPainter oldDelegate) => true;
}

// ============================================================================
// 4. VOICE MEDICATION REMINDERS (بیرخەرەوەی دەنگیی دەرمان بۆ نەخۆش)
// ============================================================================
class RenmaMedicationReminderScreen extends StatefulWidget {
  const RenmaMedicationReminderScreen({
    super.key,
    required this.patientPhone,
    required this.patientName,
    this.suggestedMedications = const [],
  });

  final String patientPhone;
  final String patientName;
  final List<String> suggestedMedications;

  @override
  State<RenmaMedicationReminderScreen> createState() =>
      _RenmaMedicationReminderScreenState();
}

class _RenmaMedicationReminderScreenState
    extends State<RenmaMedicationReminderScreen> {
  static const String _table = 'renma_medication_reminders';
  static const List<String> _slots = ['بەیانی', 'نیوەڕۆ', 'ئێوارە', 'شەو'];

  List<Map<String, dynamic>> _reminders = [];
  bool _loading = true;

  String get _localKey =>
      'renma_med_reminders_${widget.patientPhone.trim()}';

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _ensureTtsHelper();
    _loadReminders();
  }

  void _ensureTtsHelper() {
    if (!kIsWeb) return;
    const id = 'renma_tts_helper_v1';
    if (html.document.getElementById(id) != null) return;
    final script = html.ScriptElement()
      ..id = id
      ..innerHtml = r'''
        window.addEventListener('renma_tts_speak', function(e) {
          try {
            if (!('speechSynthesis' in window)) return;
            window.speechSynthesis.cancel();
            const d = e.detail || {};
            const utter = new SpeechSynthesisUtterance(d.text || '');
            utter.lang = d.lang || 'ar-SA';
            utter.rate = 0.9;
            window.speechSynthesis.speak(utter);
          } catch (_) {}
        });
      ''';
    html.document.body?.children.add(script);
  }

  void _speakReminder(Map<String, dynamic> r) {
    if (!kIsWeb) return;
    final med = (r['medication_name'] ?? '').toString();
    final dose = (r['dosage'] ?? '').toString();
    final slot = (r['schedule_slot'] ?? '').toString();
    final time = (r['reminder_time'] ?? '').toString();
    final inst = (r['instruction'] ?? '').toString();
    final text = '$med. $dose. $slot $time. $inst';
    html.window.dispatchEvent(
      html.CustomEvent('renma_tts_speak', detail: {
        'text': text,
        'lang': 'ar-SA',
      }),
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_sTr(
        context,
        '🔊 خوێندنەوەی دەنگی: $med ($slot • $time)',
        '🔊 قراءة صوتية: $med ($slot • $time)',
        '🔊 Speaking: $med ($slot • $time)',
      )),
      duration: const Duration(seconds: 3),
    ));
  }

  Future<void> _loadReminders() async {
    List<Map<String, dynamic>> loaded = [];
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_localKey];
        if (raw != null && raw.trim().isNotEmpty) {
          final dec = jsonDecode(raw);
          if (dec is List) {
            loaded = dec
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      } catch (_) {}
    }

    try {
      final rows = await Supabase.instance.client
          .from(_table)
          .select()
          .eq('patient_phone', widget.patientPhone.trim())
          .order('created_at', ascending: false);
      loaded = List<Map<String, dynamic>>.from(rows);
      if (kIsWeb) {
        html.window.localStorage[_localKey] = jsonEncode(loaded);
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _reminders = loaded;
        _loading = false;
      });
    }
  }

  void _saveLocal() {
    if (!kIsWeb) return;
    try {
      html.window.localStorage[_localKey] = jsonEncode(_reminders);
    } catch (_) {}
  }

  Future<void> _toggleTakenToday(Map<String, dynamic> r) async {
    final today = _todayIso();
    final alreadyTaken = (r['taken_today_date'] ?? '').toString() == today;
    final newVal = alreadyTaken ? null : today;
    final id = (r['id'] ?? '').toString();

    setState(() {
      final idx = _reminders.indexWhere((e) => e['id'].toString() == id);
      if (idx >= 0) {
        _reminders[idx] = {..._reminders[idx], 'taken_today_date': newVal};
      }
    });
    _saveLocal();

    try {
      if (!id.startsWith('LOCAL-')) {
        await Supabase.instance.client
            .from(_table)
            .update({'taken_today_date': newVal})
            .eq('id', id);
      }
    } catch (_) {}
  }

  Future<void> _showAddReminderDialog({String? prefillMed}) async {
    final nameCtrl = TextEditingController(text: prefillMed ?? '');
    final doseCtrl = TextEditingController(text: '١ حەب');
    final timeCtrl = TextEditingController(text: '08:00');
    final instCtrl = TextEditingController(text: 'دوای نان خواردن');
    String slot = _slots.first;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: _sDir(context),
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              title: Text(
                _sTr(context, 'زیادکردنی بیرخەرەوەی دەرمان',
                    'إضافة تذكير دواء', 'Add Medication Reminder'),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: _SmartColors.teal,
                  fontSize: 16.5,
                ),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: _sTr(context, 'ناوی دەرمان',
                              'اسم الدواء', 'Medication name'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: doseCtrl,
                              decoration: InputDecoration(
                                labelText: _sTr(context, 'بڕ (بۆ نموونە ١ حەب)',
                                    'الجرعة', 'Dosage'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: timeCtrl,
                              decoration: InputDecoration(
                                labelText: _sTr(
                                    context, 'کاتژمێر', 'الوقت', 'Time'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: _slots.map((s) {
                          final sel = slot == s;
                          return ChoiceChip(
                            selected: sel,
                            selectedColor: _SmartColors.teal,
                            label: Text(
                              s,
                              style: TextStyle(
                                color: sel ? Colors.white : _SmartColors.ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onSelected: (_) => setDialogState(() {
                              slot = s;
                              if (s == 'بەیانی') timeCtrl.text = '08:00';
                              if (s == 'نیوەڕۆ') timeCtrl.text = '13:00';
                              if (s == 'ئێوارە') timeCtrl.text = '18:00';
                              if (s == 'شەو') timeCtrl.text = '22:00';
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: instCtrl,
                        decoration: InputDecoration(
                          labelText: _sTr(
                              context,
                              'ڕێنمایی (پێش نان / دوای نان)',
                              'التعليمات (قبل/بعد الأكل)',
                              'Instruction (before/after meal)'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child:
                      Text(_sTr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: _SmartColors.teal),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    final rec = <String, dynamic>{
                      'patient_phone': widget.patientPhone.trim(),
                      'medication_name': nameCtrl.text.trim(),
                      'dosage': doseCtrl.text.trim(),
                      'schedule_slot': slot,
                      'reminder_time': timeCtrl.text.trim(),
                      'instruction': instCtrl.text.trim(),
                      'taken_today_date': null,
                    };
                    bool cloudOk = false;
                    try {
                      await Supabase.instance.client.from(_table).insert(rec);
                      cloudOk = true;
                    } catch (_) {}
                    if (cloudOk) {
                      await _loadReminders();
                    } else {
                      setState(() {
                        _reminders.insert(0, {
                          'id':
                              'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
                          ...rec,
                        });
                      });
                      _saveLocal();
                    }
                    if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  },
                  child: Text(_sTr(context, 'زیادکردن', 'إضافة', 'Add')),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
      doseCtrl.dispose();
      timeCtrl.dispose();
      instCtrl.dispose();
    }
  }

  Future<void> _deleteReminder(Map<String, dynamic> r) async {
    final id = (r['id'] ?? '').toString();
    try {
      if (!id.startsWith('LOCAL-')) {
        await Supabase.instance.client.from(_table).delete().eq('id', id);
      }
    } catch (_) {}
    setState(() {
      _reminders.removeWhere((e) => e['id'].toString() == id);
    });
    _saveLocal();
  }

  @override
  Widget build(BuildContext context) {
    final today = _todayIso();
    return Directionality(
      textDirection: _sDir(context),
      child: Scaffold(
        backgroundColor: _SmartColors.surface,
        appBar: AppBar(
          backgroundColor: _SmartColors.teal,
          foregroundColor: Colors.white,
          title: Text(
            _sTr(context, 'بیرخەرەوەی دەنگیی دەرمانەکان',
                'تذكير الأدوية الصوتي', 'Voice Medication Reminders'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showAddReminderDialog(),
          backgroundColor: _SmartColors.teal,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.alarm_add_rounded),
          label: Text(
            _sTr(context, 'دەرمانی نوێ', 'دواء جديد', 'Add Medicine'),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.suggestedMedications.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                  color: _SmartColors.teal, width: 1.3),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _sTr(
                                    context,
                                    'دەرمانە نووسراوەکانی ڕەچەتەکانت (کلیک بکە بۆ دانانی بیرخەرەوە):',
                                    'الأدوية من وصفاتك (اضغط لإضافة تذكير):',
                                    'Medications from your prescriptions (tap to schedule):',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                    color: _SmartColors.teal,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: widget.suggestedMedications
                                      .take(8)
                                      .map((med) => ActionChip(
                                            avatar: const Icon(
                                                Icons.add_alarm_rounded,
                                                size: 16,
                                                color: _SmartColors.teal),
                                            label: Text(
                                              med.length > 36
                                                  ? '${med.substring(0, 36)}...'
                                                  : med,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12),
                                            ),
                                            onPressed: () =>
                                                _showAddReminderDialog(
                                                    prefillMed: med),
                                          ))
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (_reminders.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _SmartColors.border),
                            ),
                            child: Column(
                              children: [
                                const Icon(Icons.medication_liquid_rounded,
                                    size: 50, color: _SmartColors.teal),
                                const SizedBox(height: 10),
                                Text(
                                  _sTr(
                                    context,
                                    'هێشتا هیچ بیرخەرەوەیەکی دەرمانت دانەناوە',
                                    'لم تقم بإضافة أي تذكير دواء بعد',
                                    'No medication reminders scheduled yet',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15.5,
                                    color: _SmartColors.teal,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._reminders.map((r) {
                            final taken =
                                (r['taken_today_date'] ?? '').toString() ==
                                    today;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: taken
                                    ? _SmartColors.successBg
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: taken
                                      ? _SmartColors.success
                                      : _SmartColors.navy,
                                  width: 1.5,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 23,
                                        backgroundColor: taken
                                            ? _SmartColors.success
                                            : _SmartColors.teal,
                                        child: Icon(
                                          taken
                                              ? Icons.check_rounded
                                              : Icons.medication_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              (r['medication_name'] ?? '')
                                                  .toString(),
                                              style: const TextStyle(
                                                fontSize: 16.5,
                                                fontWeight: FontWeight.w900,
                                                color: _SmartColors.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${r['schedule_slot'] ?? ''} • ${r['reminder_time'] ?? ''} • ${r['dosage'] ?? ''} • ${r['instruction'] ?? ''}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Colors.black54,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: _sTr(context, 'سڕینەوە',
                                            'حذف', 'Delete'),
                                        onPressed: () => _deleteReminder(r),
                                        icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: Colors.redAccent),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _toggleTakenToday(r),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: taken
                                              ? _SmartColors.success
                                              : _SmartColors.navy,
                                        ),
                                        icon: Icon(
                                          taken
                                              ? Icons.check_circle_rounded
                                              : Icons
                                                  .radio_button_unchecked_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          taken
                                              ? _sTr(context, 'ئەمڕۆ خواردم ✓',
                                                  'تم التناول اليوم ✓', 'Taken today ✓')
                                              : _sTr(context, 'خواردم',
                                                  'تم التناول', 'Mark taken'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _speakReminder(r),
                                        icon: const Icon(
                                            Icons.volume_up_rounded,
                                            size: 18),
                                        label: Text(
                                          _sTr(context, 'گوێگرتن بە دەنگ',
                                              'استماع صوتي', 'Listen aloud'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
