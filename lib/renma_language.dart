// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

import 'package:flutter/material.dart';

enum RenmaAppLanguage {
  ku,
  ar,
  en,
}

extension RenmaAppLanguageInfo on RenmaAppLanguage {
  String get code {
    switch (this) {
      case RenmaAppLanguage.ku:
        return 'ku';
      case RenmaAppLanguage.ar:
        return 'ar';
      case RenmaAppLanguage.en:
        return 'en';
    }
  }

  String get shortLabel {
    switch (this) {
      case RenmaAppLanguage.ku:
        return 'KU';
      case RenmaAppLanguage.ar:
        return 'AR';
      case RenmaAppLanguage.en:
        return 'EN';
    }
  }

  String get displayName {
    switch (this) {
      case RenmaAppLanguage.ku:
        return 'کوردی';
      case RenmaAppLanguage.ar:
        return 'العربية';
      case RenmaAppLanguage.en:
        return 'English';
    }
  }

  TextDirection get textDirection {
    switch (this) {
      case RenmaAppLanguage.ku:
      case RenmaAppLanguage.ar:
        return TextDirection.rtl;
      case RenmaAppLanguage.en:
        return TextDirection.ltr;
    }
  }
}

class RenmaLanguageController extends ChangeNotifier {
  static const String _storageKey = 'renma_app_language';

  RenmaAppLanguage _language = RenmaAppLanguage.ku;

  RenmaAppLanguage get language => _language;
  String get languageCode => _language.code;
  String get shortLabel => _language.shortLabel;
  TextDirection get textDirection => _language.textDirection;

  Future<void> load() async {
    try {
      final saved = html.window.localStorage[_storageKey]?.trim();
      if (saved == null || saved.isEmpty) {
        _language = RenmaAppLanguage.ku;
        return;
      }
      _language = _fromCode(saved);
    } catch (_) {
      _language = RenmaAppLanguage.ku;
    }
  }

  Future<void> setLanguage(RenmaAppLanguage language) async {
    if (_language == language) return;
    _language = language;

    try {
      html.window.localStorage[_storageKey] = language.code;
    } catch (_) {}

    notifyListeners();
  }

  RenmaAppLanguage _fromCode(String code) {
    switch (code.toLowerCase()) {
      case 'ar':
        return RenmaAppLanguage.ar;
      case 'en':
        return RenmaAppLanguage.en;
      case 'ku':
      default:
        return RenmaAppLanguage.ku;
    }
  }
}

class RenmaLanguageScope extends InheritedNotifier<RenmaLanguageController> {
  const RenmaLanguageScope({
    super.key,
    required RenmaLanguageController controller,
    required super.child,
  }) : super(notifier: controller);

  static RenmaLanguageController watch(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<RenmaLanguageScope>();
    assert(scope != null, 'RenmaLanguageScope نەدۆزرایەوە.');
    return scope!.notifier!;
  }

  static RenmaLanguageController read(BuildContext context) {
    final element =
        context.getElementForInheritedWidgetOfExactType<RenmaLanguageScope>();
    final scope = element?.widget as RenmaLanguageScope?;
    assert(scope != null, 'RenmaLanguageScope نەدۆزرایەوە.');
    return scope!.notifier!;
  }
}
