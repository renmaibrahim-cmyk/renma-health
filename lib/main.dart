import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'facebook_home.dart';
import 'login_screen.dart';
import 'renma_language.dart';

final renmaLanguageController = RenmaLanguageController();
final GlobalKey<NavigatorState> renmaNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // زمانی هەڵبژێردراوی بەکارهێنەر بخوێنەرەوە.
  // لە Flutter Web ـدا لە browser localStorage پارێزراوە.
  await renmaLanguageController.load();

  // دەستپێکردنی پەیوەندی لەگەڵ داتابەیسی Supabase
  await Supabase.initialize(
    url: 'https://kbgkqhwfzjdxpcnjuigi.supabase.co',
    anonKey: 'sb_publishable_kX7esZ-t3gjTearSljkATw_1uIjSGT0',
  );

  runApp(
    RenmaLanguageScope(
      controller: renmaLanguageController,
      child: const RenmaHealthApp(),
    ),
  );
}

final supabase = Supabase.instance.client;

class _RenmaRouteTracker extends NavigatorObserver {
  String? currentRouteName;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRouteName = route.settings.name;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    currentRouteName = newRoute?.settings.name;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRouteName = previousRoute?.settings.name;
  }
}

class RenmaHealthApp extends StatefulWidget {
  const RenmaHealthApp({super.key});

  @override
  State<RenmaHealthApp> createState() => _RenmaHealthAppState();
}

class _RenmaHealthAppState extends State<RenmaHealthApp> {
  static const Color _whatsappDarkGreen = Color(0xFF075E54);
  static const Color _whatsappTealGreen = Color(0xFF128C7E);
  static const Color _whatsappLightBg = Color(0xFFEFF7F3);

  final _RenmaRouteTracker _routeTracker = _RenmaRouteTracker();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription = supabase.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut) {
        if (_routeTracker.currentRouteName == '/login') return;
        renmaNavigatorKey.currentState?.pushAndRemoveUntil<void>(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/login'),
            builder: (_) => const LoginScreen(),
          ),
          (route) => false,
        );
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  /// ئەگەر بەکارهێنەر (نەخۆش) پێشتر چووبێتە ژوورەوە، ڕاستەوخۆ وەک فەیسبووک
  /// دەچێتە ناو شاشەی سەرەکی (FacebookHome) بێ دووبارە داواکردنی Login.
  Widget _resolveInitialScreen() {
    final session = supabase.auth.currentSession;
    final user = session?.user;
    if (user != null) {
      final role = (user.userMetadata?['role'] ?? '').toString().trim();
      final email = (user.email ?? '').toLowerCase();
      final isPatient =
          role == 'patient' || email.endsWith('@patient.renma.app');
      if (isPatient) {
        return const FacebookHome();
      }
    }
    return const LoginScreen();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: renmaLanguageController,
      builder: (context, _) {
        final colorScheme = ColorScheme.fromSeed(
          seedColor: _whatsappTealGreen,
          primary: _whatsappDarkGreen,
          secondary: _whatsappTealGreen,
          surface: _whatsappLightBg,
        );

        return MaterialApp(
          navigatorKey: renmaNavigatorKey,
          navigatorObservers: <NavigatorObserver>[_routeTracker],
          title: 'ڕێنما هێڵس | RENMA HEALTH',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Segoe UI',
            useMaterial3: true,
            colorScheme: colorScheme,
            scaffoldBackgroundColor: _whatsappLightBg,
            appBarTheme: const AppBarTheme(
              backgroundColor: _whatsappDarkGreen,
              foregroundColor: Colors.white,
              elevation: 0.5,
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: _whatsappDarkGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: _whatsappTealGreen,
                foregroundColor: Colors.white,
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFFF6FBF8),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: _whatsappDarkGreen,
                  width: 2,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: Color(0xFF9AD3BC),
                  width: 1.4,
                ),
              ),
            ),
          ),

          // کوردی و عەرەبی RTL ـن، ئینگلیزی LTR ـە.
          // کاتێک زمان دەگۆڕدرێت، ئاراستەی سیستەمیش خۆکارانە دەگۆڕێت.
          builder: (context, child) {
            return Directionality(
              textDirection: renmaLanguageController.textDirection,
              child: child ?? const SizedBox.shrink(),
            );
          },

          home: _resolveInitialScreen(),
        );
      },
    );
  }
}
