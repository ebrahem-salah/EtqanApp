import 'dart:math';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'secure_token_storage.dart';

class BiometricService {
  BiometricService._();
  static final BiometricService instance = BiometricService._();

  final LocalAuthentication _localAuth = LocalAuthentication();

  static const String _keyBiometricEnabled = 'etqan_biometric_enabled';
  static const String _keySavedPhone = 'etqan_saved_phone';
  static const String _keySavedToken = 'etqan_saved_token';
  static const String _keyBoundUserId = 'etqan_biometric_user_id';
  static const String _keyDeviceId = 'etqan_device_unique_id';
  static const String _keyBoundDeviceId = 'etqan_biometric_bound_device_id';

  /// Check if hardware supports biometrics and has enrolled fingerprints / face
  Future<bool> isBiometricAvailable() async {
    try {
      final canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      return canAuthenticateWithBiometrics || isDeviceSupported;
    } catch (_) {
      return false;
    }
  }

  /// Get list of available biometric types (fingerprint, face, etc.)
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } catch (_) {
      return [];
    }
  }

  /// Get or generate a persistent unique identifier for this device
  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var deviceId = prefs.getString(_keyDeviceId);
    if (deviceId == null || deviceId.isEmpty) {
      final rand = Random.secure();
      final hex = List.generate(16, (_) => rand.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      deviceId = 'dev_$hex';
      await prefs.setString(_keyDeviceId, deviceId);
    }
    return deviceId;
  }

  /// Bind biometric authentication to a specific user & current device after first registration/login
  Future<void> bindToUserAndDevice({
    required int userId,
    required String identifier,
    required String token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final deviceId = await getOrCreateDeviceId();
    await prefs.setBool(_keyBiometricEnabled, true);
    await prefs.setInt(_keyBoundUserId, userId);
    await prefs.setString(_keyBoundDeviceId, deviceId);
    await prefs.setString(_keySavedPhone, identifier);
    await SecureTokenStorage.saveSecret(_keySavedToken, token);
  }

  /// Verify that biometric login is enabled AND bound to this exact device + a valid user/token
  Future<bool> isBoundToCurrentDevice() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_keyBiometricEnabled) ?? false;
    if (!enabled) return false;
    final userId = prefs.getInt(_keyBoundUserId);
    final token = await SecureTokenStorage.getSecret(_keySavedToken);
    final boundDeviceId = prefs.getString(_keyBoundDeviceId);
    final currentDeviceId = await getOrCreateDeviceId();
    return userId != null &&
        userId > 0 &&
        token != null &&
        token.isNotEmpty &&
        boundDeviceId == currentDeviceId;
  }

  /// Check if user has opted in to biometric login
  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometricEnabled) ?? false;
  }

  /// Enable or disable biometric login
  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricEnabled, enabled);
  }

  /// Save phone/email identifier and session token for quick biometric resume
  Future<void> saveUserSession(String phone, {String? token, int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySavedPhone, phone);
    if (token != null && token.isNotEmpty) {
      await SecureTokenStorage.saveSecret(_keySavedToken, token);
    }
    if (userId != null && userId > 0) {
      await prefs.setInt(_keyBoundUserId, userId);
      final deviceId = await getOrCreateDeviceId();
      await prefs.setString(_keyBoundDeviceId, deviceId);
    }
  }

  /// Retrieve saved identifier (phone or email)
  Future<String?> getSavedPhone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keySavedPhone);
  }

  /// Retrieve saved auth token bound to biometrics
  Future<String?> getSavedToken() async {
    return SecureTokenStorage.getSecret(_keySavedToken);
  }

  /// Retrieve bound user ID
  Future<int?> getBoundUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyBoundUserId);
  }

  /// Clear saved credentials on full reset
  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyBiometricEnabled);
    await prefs.remove(_keySavedPhone);
    await prefs.remove(_keySavedToken);
    await SecureTokenStorage.deleteSecret(_keySavedToken);
    await prefs.remove(_keyBoundUserId);
    await prefs.remove(_keyBoundDeviceId);
  }

  /// Trigger biometric authentication prompt
  Future<bool> authenticate({String? customReason}) async {
    try {
      final isAvailable = await isBiometricAvailable();
      if (!isAvailable) return false;

      return await _localAuth.authenticate(
        localizedReason: customReason ?? 'يرجى تأكيد بصمة الإصبع أو FaceID لتسجيل الدخول إلى تطبيق إتقان',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
