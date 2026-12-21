import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login_screen.dart';
import 'renma_chat_voice_test.dart' as voice_chat;
import 'renma_pharmacy_high_density_dashboard.dart';

const _previewSupabaseUrl = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_URL',
  defaultValue: 'https://kbgkqhwfzjdxpcnjuigi.supabase.co',
);
const _previewSupabaseKey = String.fromEnvironment(
  'RENMA_CHAT_TEST_SUPABASE_KEY',
  defaultValue: 'sb_publishable_kX7esZ-t3gjTearSljkATw_1uIjSGT0',
);

const _navy = Color(0xFF071F73);
const _green = Color(0xFF009D70);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(
      url: _previewSupabaseUrl,
      anonKey: _previewSupabaseKey,
    );
    runApp(const RenmaPharmacyChatBridgePreviewApp());
  } catch (_) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'نەتوانرا پەیوەندی بە Supabase ـەوە دروست بکرێت. '
              'URL و Publishable Key بپشکنە.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ));
  }
}

class RenmaPharmacyChatBridgePreviewApp extends StatelessWidget {
  const RenmaPharmacyChatBridgePreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RENMA PHARMACY',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _green),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const _PharmacyWithChatPreview(),
    );
  }
}

class _PharmacyWithChatPreview extends StatefulWidget {
  const _PharmacyWithChatPreview();

  @override
  State<_PharmacyWithChatPreview> createState() =>
      _PharmacyWithChatPreviewState();
}

class _PharmacyWithChatPreviewState extends State<_PharmacyWithChatPreview> {
  bool _openingChat = false;
  bool _loggingOut = false;

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _logout() async {
    if (_loggingOut || _openingChat) return;
    setState(() => _loggingOut = true);

    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(),
        ),
        (_) => false,
      );
    } catch (error) {
      _notice('چوونەدەرەوە سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Future<void> _openChat() async {
    if (_openingChat) return;
    setState(() => _openingChat = true);
    try {
      final client = Supabase.instance.client;

      if (client.auth.currentUser == null) {
        final signedIn = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => const _TestAccountLogin(),
          ),
        );
        if (!mounted || signedIn != true) return;
      }

      final user = client.auth.currentUser;
      if (user == null) {
        _notice('بۆ چات سەرەتا بچۆ ژوورەوە.');
        return;
      }

      final allowed = await client.rpc(
        'renma_chat_is_pro',
        params: {'p_profile': user.id},
      );
      if (!mounted) return;
      if (allowed != true) {
        _notice('ئەم هەژمارە لەلایەن سێرڤەرەوە مۆڵەتی چاتی پیشەیی نییە.');
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const voice_chat.RenmaProfessionalChatScreen(),
        ),
      );
    } catch (error) {
      _notice('نەتوانرا چات بکرێتەوە: $error');
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RenmaPharmacyHighDensityDashboard(
      sidebarActions: <RenmaPharmacySidebarAction>[
        RenmaPharmacySidebarAction(
          icon: Icons.forum_outlined,
          label: _openingChat ? 'چاوەڕوان بە...' : 'چاتی پیشەیی',
          onPressed: _openingChat ? null : _openChat,
          color: _green,
        ),
      ],
      sidebarBottomActions: <RenmaPharmacySidebarAction>[
        RenmaPharmacySidebarAction(
          icon: Icons.logout_rounded,
          label: 'چوونەدەرەوە',
          onPressed: (_loggingOut || _openingChat) ? null : _logout,
          color: const Color(0xFFE31D1A),
        ),
      ],
    );
  }
}

class _TestAccountLogin extends StatefulWidget {
  const _TestAccountLogin();

  @override
  State<_TestAccountLogin> createState() => _TestAccountLoginState();
}

class _TestAccountLoginState extends State<_TestAccountLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'ئیمەیڵ و وشەی نهێنی بنووسە.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      _password.clear();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthException {
      if (mounted) {
        setState(() => _error = 'چوونەژوورەوە سەرکەوتوو نەبوو. زانیارییەکان بپشکنە.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'هەڵەی پەیوەندی. ئینتەرنێت و Supabase بپشکنە.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text('چوونەژوورەوەی هەژمار'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(Icons.shield_outlined, size: 44, color: _green),
              const SizedBox(height: 14),
              const Text(
                'هەژماری دکتۆر، دەرمانساز یان سکرتێری پەسەندکراو بەکاربهێنە.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'ئیمەیڵ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: !_showPassword,
                textDirection: TextDirection.ltr,
                onSubmitted: (_) => _signIn(),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: 'وشەی نهێنی',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () => setState(
                      () => _showPassword = !_showPassword,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _signIn,
                icon: const Icon(Icons.login),
                label: Text(_busy ? 'پشکنینی هەژمار...' : 'چوونەژوورەوە'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}