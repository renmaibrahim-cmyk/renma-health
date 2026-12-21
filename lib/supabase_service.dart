import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  static final SupabaseClient client = Supabase.instance.client;

  // =========================================================
  // CURRENT USER
  // =========================================================

  static User? get currentUser => client.auth.currentUser;

  static String? get currentUserId => client.auth.currentUser?.id;

  // =========================================================
  // REGISTER DOCTOR ACCOUNT
  // =========================================================

  static Future<AuthResponse> registerDoctorAccount({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    return await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'role': 'doctor',
      },
    );
  }

  // =========================================================
  // SAVE DOCTOR PROFILE
  // =========================================================

  static Future<void> saveDoctorProfile({
    required String userId,
    required String fullName,
    required String email,
    required String phone,
  }) async {
    await client.from('profiles').upsert({
      'id': userId,
      'full_name': fullName.trim(),
      'email': email.trim(),
      'phone': phone.trim(),
      'role': 'doctor',
    });
  }

  // =========================================================
  // SAVE DOCTOR
  // =========================================================

  static Future<Map<String, dynamic>> saveDoctor({
    required String profileId,
    required String fullName,
    required String specialty,
    String? specialty2,
    required String city,
    required String district,
    required String clinicAddress,
    required String sittingDays,
    required String sittingHours,
    required String phone,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final user = client.auth.currentUser;

      if (user == null) {
        throw Exception('No logged-in user found.');
      }

      if (user.id != profileId) {
        throw Exception(
          'Profile ID does not match logged-in user.',
        );
      }

      final data = <String, dynamic>{
        'profile_id': user.id,
        'name': fullName.trim(),
        'specialty': specialty.trim(),
        'specialty2':
            specialty2 != null &&
                    specialty2.trim().isNotEmpty
                ? specialty2.trim()
                : null,
        'city': city.trim(),
        'district': district.trim(),
        'clinic_address': clinicAddress.trim(),
        'sitting_days': sittingDays.trim(),
        'sitting_hours': sittingHours.trim(),
        'phone': phone.trim(),
        'latitude': latitude,
        'longitude': longitude,
      };

      print('Saving doctor data: $data');

      final response = await client
          .from('doctors')
          .upsert(
            data,
            onConflict: 'profile_id',
          )
          .select()
          .single();

      print('Doctor saved successfully: $response');

      return Map<String, dynamic>.from(response);
    } catch (e, stackTrace) {
      print('SAVE DOCTOR ERROR: $e');
      print(stackTrace);
      rethrow;
    }
  }

  // =========================================================
  // GET ALL REGISTERED DOCTORS
  // =========================================================

  static Future<List<Map<String, dynamic>>>
      getDoctors() async {
    try {
      final response = await client
          .from('doctors')
          .select(
            'id, profile_id, name, specialty, specialty2, '
            'city, district, clinic_address, sitting_days, '
            'sitting_hours, phone, latitude, longitude, '
            'created_at',
          )
          .order(
            'created_at',
            ascending: false,
          );

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('GET DOCTORS ERROR: $e');
      rethrow;
    }
  }

  // =========================================================
  // GET DOCTOR BY PROFILE ID
  // =========================================================

  static Future<Map<String, dynamic>?>
      getDoctorByProfileId(
    String profileId,
  ) async {
    final response = await client
        .from('doctors')
        .select()
        .eq(
          'profile_id',
          profileId,
        )
        .maybeSingle();

    if (response == null) {
      return null;
    }

    return Map<String, dynamic>.from(response);
  }

  // =========================================================
  // GET MY DOCTOR PROFILE
  // =========================================================

  static Future<Map<String, dynamic>?>
      getMyDoctorProfile() async {
    final user = client.auth.currentUser;

    if (user == null) {
      return null;
    }

    final response = await client
        .from('doctors')
        .select()
        .eq(
          'profile_id',
          user.id,
        )
        .maybeSingle();

    if (response == null) {
      return null;
    }

    return Map<String, dynamic>.from(response);
  }

  // =========================================================
  // LOGIN
  // =========================================================

  static Future<AuthResponse> doctorLogin({
    required String email,
    required String password,
  }) async {
    return await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  // =========================================================
  // LOGOUT
  // =========================================================

  static Future<void> logout() async {
    await client.auth.signOut();
  }
}