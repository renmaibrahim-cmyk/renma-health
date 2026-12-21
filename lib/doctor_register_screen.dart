import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_specialties.dart';

class DoctorRegisterScreen extends StatefulWidget {
  const DoctorRegisterScreen({super.key});

  @override
  State<DoctorRegisterScreen> createState() =>
      _DoctorRegisterScreenState();
}

class _DoctorRegisterScreenState extends State<DoctorRegisterScreen> {
  static const Color primaryBlue = Color(0xFF0077B6);
  static const Color darkBlue = Color(0xFF023E8A);

  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _specialtyController = TextEditingController();
  final _specialty2Controller = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _hidePassword = true;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void dispose() {
    _nameController.dispose();
    _specialtyController.dispose();
    _specialty2Controller.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // =========================================================
  // CREATE / RECOVER AUTH ACCOUNT
  // =========================================================

  Future<User?> _createOrRecoverDoctorAccount({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    try {
      final response = await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': fullName,
          'phone': phone,
          'role': 'doctor',
        },
      );

      if (response.user == null) {
        throw Exception(
          'دروستکردنی ئەکاونت سەرکەوتوو نەبوو.',
        );
      }

      return response.user;
    } on AuthException catch (e) {
      final alreadyRegistered =
          e.code == 'user_already_exists' ||
          e.message
              .toLowerCase()
              .contains('already registered');

      if (!alreadyRegistered) {
        rethrow;
      }

      // ئەگەر لە هەوڵێکی پێشوو Auth user دروست بووبێت،
      // بە هەمان email/password Login دەکەین و
      // تۆمارکردنی doctor تەواو دەکەین.
      try {
        final login =
            await _supabase.auth.signInWithPassword(
          email: email,
          password: password,
        );

        if (login.user == null) {
          throw Exception(
            'نەتوانرا ئەکاونتە پێشووەکە بکرێتەوە.',
          );
        }

        return login.user;
      } on AuthException {
        throw Exception(
          'ئەم ئیمەیڵە پێشتر تۆمارکراوە.\n'
          'ئەگەر ئەمە هەمان ئەکاونتی تۆیە، '
          'وشەی نهێنی دروست بنووسە.\n'
          'ئەگەر ئەکاونتی تۆ نییە، ئیمەیڵێکی تر بەکاربهێنە.',
        );
      }
    }
  }

  // =========================================================
  // SAVE PROFILE + DOCTOR
  // =========================================================

  Future<void> _saveDoctorData({
    required String userId,
    required String fullName,
    required String email,
    required String phone,
    required String specialty,
    required String specialty2,
  }) async {
    // ---------------------------------------------
    // 1. Profile
    // ئەگەر trigger بە patient دروستی کردبێت،
    // لێرە دەگۆڕدرێت بۆ doctor.
    // ---------------------------------------------

    await _supabase.from('profiles').upsert(
      {
        'id': userId,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'role': 'doctor',
      },
      onConflict: 'id',
    );

    // ---------------------------------------------
    // 2. Doctor
    // ---------------------------------------------

    await _supabase.from('doctors').upsert(
      {
        'profile_id': userId,
        'name': fullName,
        'specialty': specialty,
        'specialty2':
            specialty2.isEmpty ? null : specialty2,
        'phone': phone,
      },
      onConflict: 'profile_id',
    );

    // ---------------------------------------------
    // 3. Verify doctor row
    // ---------------------------------------------

    final doctorCheck = await _supabase
        .from('doctors')
        .select('id, profile_id')
        .eq('profile_id', userId)
        .maybeSingle();

    if (doctorCheck == null) {
      throw Exception(
        'ئەکاونت دروست بوو، '
        'بەڵام زانیاری پزیشک لە doctors خەزن نەبوو.',
      );
    }
  }

  // =========================================================
  // FRIENDLY ERRORS
  // =========================================================

  String _friendlyError(Object error) {
    final text = error.toString();
    final lower = text.toLowerCase();

    if (text.contains('23505') ||
        lower.contains('duplicate key') ||
        lower.contains('unique constraint')) {
      if (lower.contains('phone')) {
        return 'ئەم ژمارەی مۆبایلە پێشتر '
            'بۆ ئەکاونتێکی تر بەکارهاتووە.';
      }

      if (lower.contains('email')) {
        return 'ئەم ئیمەیڵە پێشتر بەکارهاتووە.';
      }

      return 'ئەم زانیارییە پێشتر تۆمارکراوە.';
    }

    if (lower.contains('row-level security') ||
        text.contains('42501')) {
      return 'RLS ڕێگەی خەزنکردنی '
          'زانیارییەکانی پزیشک نەدا.';
    }

    if (lower.contains('invalid login credentials')) {
      return 'ئیمەیڵ یان وشەی نهێنی دروست نییە.';
    }

    if (lower.contains('email rate limit')) {
      return 'ژمارەی هەوڵەکان زۆر بووە. '
          'کەمێک دواتر هەوڵ بدەرەوە.';
    }

    return text.replaceFirst('Exception: ', '');
  }

  // =========================================================
  // REGISTER DOCTOR
  // =========================================================

  Future<void> _registerDoctor() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final fullName =
          _nameController.text.trim();

      final specialty =
          _specialtyController.text.trim();

      final specialty2 =
          _specialty2Controller.text.trim();

      final phone =
          _phoneController.text.trim();

      final email =
          _emailController.text
              .trim()
              .toLowerCase();

      final password =
          _passwordController.text;

      // ---------------------------------------------
      // 1. Auth
      // ---------------------------------------------

      final user =
          await _createOrRecoverDoctorAccount(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
      );

      if (user == null) {
        throw Exception(
          'دروستکردنی ئەکاونت سەرکەوتوو نەبوو.',
        );
      }

      // ---------------------------------------------
      // Email confirmation
      // ---------------------------------------------

      if (_supabase.auth.currentSession == null) {
        if (!mounted) return;

        await showDialog(
          context: context,
          builder: (ctx) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(18),
                ),
                title: const Row(
                  children: [
                    Icon(
                      Icons.mark_email_read_outlined,
                      color: primaryBlue,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'پشتڕاستکردنەوەی ئیمەیڵ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                content: Text(
                  'ئەکاونتەکەت دروست بوو.\n\n'
                  'نامەی پشتڕاستکردنەوە بۆ:\n'
                  '$email\n\n'
                  'نێردراوە.\n\n'
                  'دوای پشتڕاستکردنەوە، '
                  'بە هەمان ئیمەیڵ و وشەی نهێنی '
                  'دووبارە تۆمارکردنەکە بکە '
                  'تا سیستەم تەواوی بکات.',
                ),
                actions: [
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                    },
                    child: const Text('باشە'),
                  ),
                ],
              ),
            );
          },
        );

        return;
      }

      // ---------------------------------------------
      // 2. Profile + Doctor
      // ---------------------------------------------

      await _saveDoctorData(
        userId: user.id,
        fullName: fullName,
        email: email,
        phone: phone,
        specialty: specialty,
        specialty2: specialty2,
      );

      if (!mounted) return;

      // ---------------------------------------------
      // Success
      // ---------------------------------------------

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    color: Colors.green,
                    size: 28,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تۆمارکردن سەرکەوتوو بوو',
                      style: TextStyle(
                        fontWeight:
                            FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize:
                    MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    fullName,
                    style: const TextStyle(
                      fontWeight:
                          FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'پسپۆڕی یەکەم: $specialty',
                  ),

                  if (specialty2.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      'پسپۆڕی دووەم: $specialty2',
                    ),
                  ],

                ],
              ),
              actions: [
                ElevatedButton(
                  style:
                      ElevatedButton.styleFrom(
                    backgroundColor: darkBlue,
                    foregroundColor:
                        Colors.white,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                  },
                  child:
                      const Text('باشە'),
                ),
              ],
            ),
          );
        },
      );

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تۆمارکردن سەرکەوتوو نەبوو:\n'
            '${_friendlyError(e)}',
          ),
          backgroundColor:
              Colors.redAccent,
          duration:
              const Duration(seconds: 8),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // UI
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor:
            const Color(0xFFF4F6F9),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: const Text(
            'تۆمارکردنی پزیشک',
            style: TextStyle(
              color: darkBlue,
              fontWeight:
                  FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding:
                const EdgeInsets.all(18),
            child: Container(
              constraints:
                  const BoxConstraints(
                maxWidth: 560,
              ),
              padding:
                  const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius:
                    BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(
                    color:
                        Color(0x10000000),
                    blurRadius: 15,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons
                              .medical_services_rounded,
                          color: primaryBlue,
                          size: 28,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'زانیاری پزیشک',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.bold,
                              color: darkBlue,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 22),

                    _textField(
                      controller:
                          _nameController,
                      label:
                          'ناوی سیانی پزیشک',
                      icon:
                          Icons.person_outline,
                    ),

                    const SizedBox(height: 12),

                    // پسپۆڕی یەکەم: تەنها لە لیستی ستاندارد هەڵدەبژێرێت.
                    DropdownButtonFormField<String>(
                      initialValue: _specialtyController.text.isEmpty
                          ? null
                          : _specialtyController.text,
                      isExpanded: true,
                      decoration: _decoration(
                        'پسپۆڕی یەکەم',
                        Icons.medical_information_outlined,
                      ),
                      hint: const Text('پسپۆڕی یەکەم هەڵبژێرە'),
                      items: renmaSpecialties
                          .map(
                            (specialty) => DropdownMenuItem<String>(
                              value: specialty,
                              child: Text(specialty),
                            ),
                          )
                          .toList(),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'تکایە پسپۆڕی یەکەم هەڵبژێرە';
                        }
                        return null;
                      },
                      onChanged: (value) {
                        _specialtyController.text = value ?? '';
                        if (_specialty2Controller.text == value) {
                          setState(() {
                            _specialty2Controller.clear();
                          });
                        }
                      },
                    ),

                    const SizedBox(height: 12),

                    // پسپۆڕی دووەم: ئارەزوومەندانە و هەمان لیستی ستاندارد.
                    DropdownButtonFormField<String>(
                      initialValue: _specialty2Controller.text.isEmpty
                          ? ''
                          : _specialty2Controller.text,
                      isExpanded: true,
                      decoration: _decoration(
                        'پسپۆڕی دووەم (ئارەزوومەندانە)',
                        Icons.add_circle_outline,
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('بێ پسپۆڕی دووەم'),
                        ),
                        ...renmaSpecialties.map(
                          (specialty) => DropdownMenuItem<String>(
                            value: specialty,
                            child: Text(specialty),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        _specialty2Controller.text = value ?? '';
                      },
                    ),

                    const SizedBox(height: 12),

                    _textField(
                      controller:
                          _phoneController,
                      label:
                          'ژمارەی مۆبایل',
                      icon:
                          Icons.phone_outlined,
                      keyboardType:
                          TextInputType.phone,
                    ),

                    const SizedBox(height: 12),

                    _emailField(),

                    const SizedBox(height: 12),

                    _passwordField(),

                    const SizedBox(height: 24),

                    SizedBox(
                      width:
                          double.infinity,
                      height: 52,
                      child:
                          ElevatedButton.icon(
                        onPressed:
                            _isLoading
                                ? null
                                : _registerDoctor,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth:
                                      2.5,
                                  color:
                                      Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons
                                    .app_registration_rounded,
                              ),
                        label: Text(
                          _isLoading
                              ? 'چاوەڕێ بکە...'
                              : 'تۆمارکردنی پزیشک',
                          style:
                              const TextStyle(
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),
                        style:
                            ElevatedButton
                                .styleFrom(
                          backgroundColor:
                              darkBlue,
                          foregroundColor:
                              Colors.white,
                          shape:
                              RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius
                                    .circular(
                              14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // DECORATION
  // =========================================================

  InputDecoration _decoration(
    String label,
    IconData icon,
  ) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(
        icon,
        color: primaryBlue,
      ),
      filled: true,
      fillColor:
          const Color(0xFFFBFBFB),
      border: OutlineInputBorder(
        borderRadius:
            BorderRadius.circular(12),
      ),
    );
  }

  // =========================================================
  // REQUIRED TEXT FIELD
  // =========================================================

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType keyboardType =
        TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: (value) {
        if (value == null ||
            value.trim().isEmpty) {
          return 'تکایە ئەم خانەیە پڕبکەرەوە';
        }

        return null;
      },
      decoration:
          _decoration(
        label,
        icon,
      ).copyWith(
        hintText: hint,
      ),
    );
  }

  // =========================================================
  // OPTIONAL FIELD
  // =========================================================

  Widget _optionalTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return TextFormField(
      controller: controller,
      decoration:
          _decoration(
        label,
        icon,
      ).copyWith(
        hintText: hint,
      ),
    );
  }

  // =========================================================
  // EMAIL
  // =========================================================

  Widget _emailField() {
    return TextFormField(
      controller:
          _emailController,
      keyboardType:
          TextInputType.emailAddress,
      validator: (value) {
        final email =
            value?.trim() ?? '';

        if (email.isEmpty) {
          return 'ئیمەیڵ بنووسە';
        }

        final validEmail =
            RegExp(
          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
        );

        if (!validEmail
            .hasMatch(email)) {
          return 'ئیمەیڵەکە دروست نییە';
        }

        return null;
      },
      decoration:
          _decoration(
        'ئیمەیڵ',
        Icons.email_outlined,
      ),
    );
  }

  // =========================================================
  // PASSWORD
  // =========================================================

  Widget _passwordField() {
    return TextFormField(
      controller:
          _passwordController,
      obscureText:
          _hidePassword,
      validator: (value) {
        if (value == null ||
            value.isEmpty) {
          return 'وشەی نهێنی بنووسە';
        }

        if (value.length < 6) {
          return 'وشەی نهێنی لانیکەم '
              '٦ پیت/ژمارە بێت';
        }

        return null;
      },
      decoration:
          _decoration(
        'وشەی نهێنی',
        Icons.lock_outline,
      ).copyWith(
        suffixIcon: IconButton(
          onPressed: () {
            setState(() {
              _hidePassword =
                  !_hidePassword;
            });
          },
          icon: Icon(
            _hidePassword
                ? Icons
                    .visibility_outlined
                : Icons
                    .visibility_off_outlined,
          ),
        ),
      ),
    );
  }
}