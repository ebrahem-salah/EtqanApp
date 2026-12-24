import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../core/network/api_client.dart';
import '../core/services/biometric_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/secure_token_storage.dart';
import '../core/utils/age_stage_helper.dart';
import '../core/utils/app_feedback.dart';

class AuthProvider extends ChangeNotifier {
  final ApiClient _apiClient = ApiClient();

  UserModel? _currentUser;
  bool _isLoading = false;
  bool _pendingApproval = false;
  String? _errorMessage;
  String? _token;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get pendingApproval => _pendingApproval;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _currentUser != null || _token != null;
  String? get token => _token;

  AuthProvider() {
    _initCurrentUser();
  }

  Future<void> _persistSession(String token, String phone, {UserModel? user}) async {
    _token = token;
    await SecureTokenStorage.saveToken(token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_phone', phone);
    if (user != null) {
      await prefs.setInt('user_id', user.id);
      await prefs.setString('user_name', user.name);
      await prefs.setString('user_email', user.email);
      await prefs.setString('user_role', user.role.name);
      if (user.gender != null && user.gender!.isNotEmpty) {
        await prefs.setString('user_gender', user.gender!);
      } else {
        await prefs.remove('user_gender');
      }
      await prefs.setBool('user_gender_locked', user.genderLocked);
      if (user.age != null) {
        await prefs.setInt('user_age', user.age!);
      } else {
        await prefs.remove('user_age');
      }
    }
  }

  /// استرجاع بيانات المستخدم والتوكن المحفوظ تلقائياً عند فتح التطبيق (الجلسة الدائمة)
  Future<void> _initCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = await SecureTokenStorage.getToken();
      final savedId = prefs.getInt('user_id');
      final savedPhone = prefs.getString('user_phone');
      final savedName = prefs.getString('user_name');
      final savedEmail = prefs.getString('user_email');
      final savedRole = prefs.getString('user_role');
      final savedGender = AgeStageHelper.normalizeUserGender(prefs.getString('user_gender'));
      final savedGenderLocked = prefs.getBool('user_gender_locked') ?? (savedGender != null);
      final savedAge = prefs.getInt('user_age');

      if (_token != null &&
          _token!.isNotEmpty &&
          !_token!.startsWith('offline_session_') &&
          !_token!.startsWith('otp_session_') &&
          !_token!.startsWith('google_token_') &&
          !_token!.startsWith('apple_token_')) {
        // بناء المستخدم فوراً من الكاش لسرعة الدخول الفوري بدون انتظار
        _currentUser = UserModel(
          id: savedId ?? 1,
          name: savedName ?? 'مستخدم إتقان',
          email: savedEmail ?? (savedPhone != null ? '$savedPhone@etqan.com' : 'user@etqan.com'),
          phone: savedPhone,
          role: (savedRole == 'admin' || savedRole == 'super_admin' || savedRole == 'moderator')
              ? UserRole.admin
              : (savedRole == 'sheikh'
                  ? UserRole.sheikh
                  : (savedRole == 'supervisor'
                      ? UserRole.supervisor
                      : (savedRole == 'institution'
                          ? UserRole.institution
                          : (savedRole == 'parent' ? UserRole.parent : UserRole.student)))),
          avatar: '',
          walletBalance: 0.0,
          quranHifzAmount: '3 أجزاء',
          gender: savedGender,
          genderLocked: savedGenderLocked,
          age: savedAge,
        );
        notifyListeners();

        // فحص البروفايل في الخلفية لتحديث البيانات والتحقق من صلاحية الجلسة على السيرفر
        try {
          final response = await _apiClient.getProfile();
          if (response.statusCode == 200 && response.data != null) {
            final userData = response.data['data']?['user'] ?? response.data['data'];
            if (userData != null) {
              _currentUser = _mapJsonToUserModel(userData, fallbackRole: _currentUser?.role);
              await _persistSession(_token!, _currentUser!.phone ?? savedPhone ?? '', user: _currentUser);
              NotificationService().syncDeviceTokenWithServer();
              notifyListeners();
            }
          }
        } on DioException catch (e) {
          if (e.response?.statusCode == 401) {
            await SecureTokenStorage.clearToken();
            _token = null;
            _currentUser = null;
            notifyListeners();
          }
        } catch (_) {}
        return;
      } else if (_token != null && _token!.isNotEmpty) {
        // حذف التوكن الوهمي القديم لإجبار تسجيل دخول حقيقي على السيرفر
        await SecureTokenStorage.clearToken();
        _token = null;
      }
    } catch (_) {}
  }

  /// تسجيل الدخول الحقيقي عبر سيرفر لارافيل (POST /api/v1/login) بالهاتف أو البريد الإلكتروني
  Future<bool> login(
    String phoneOrEmail,
    String password, {
    String countryCode = '+966',
    bool isEmail = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final trimmed = phoneOrEmail.trim();
    final bool useEmail = isEmail || trimmed.contains('@');

    try {
      // 1. الاتصال المباشر بسيرفر لارافيل الرسمي
      final response = await _apiClient.login(
        countryCode: useEmail ? null : countryCode,
        phone: useEmail ? null : trimmed,
        email: useEmail ? trimmed : null,
        password: password,
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data['data'];
        _token = data?['token']?.toString();

        final userData = data?['user'];
        final prefs = await SharedPreferences.getInstance();
        final parentPhones = prefs.getStringList('etqan_parent_phones') ?? const [];
        final bool isMarkedParent = parentPhones.contains('$countryCode$trimmed') ||
            parentPhones.contains(trimmed);
        if (userData != null) {
          _currentUser = _mapJsonToUserModel(
            userData,
            fallbackType: data?['user_type']?.toString(),
            fallbackRole: isMarkedParent ? UserRole.parent : null,
          );
          if (isMarkedParent && _currentUser!.role == UserRole.student) {
            _currentUser = UserModel(
              id: _currentUser!.id,
              name: _currentUser!.name,
              email: _currentUser!.email,
              phone: _currentUser!.phone,
              role: UserRole.parent,
              avatar: _currentUser!.avatar,
              walletBalance: _currentUser!.walletBalance,
              quranHifzAmount: _currentUser!.quranHifzAmount,
              gender: _currentUser!.gender,
              genderLocked: _currentUser!.genderLocked,
              age: _currentUser!.age,
            );
          }
        } else {
          _errorMessage = 'تعذر استرجاع بيانات الحساب من السيرفر';
          _token = null;
          _isLoading = false;
          notifyListeners();
          return false;
        }

        if (_token == null || _token!.isEmpty) {
          _errorMessage = 'لم يتم استلام رمز الجلسة من السيرفر';
          _isLoading = false;
          notifyListeners();
          return false;
        }

        await _persistSession(
          _token!,
          _currentUser?.phone ?? trimmed,
          user: _currentUser,
        );
        NotificationService().syncDeviceTokenWithServer();
        _isLoading = false;
        notifyListeners();
        return true;
      }
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// إنشاء حساب جديد حقيقي عبر سيرفر لارافيل (POST /api/v1/register)
  Future<bool> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String gender,
    required int age,
    String countryCode = '+966',
    String userType = 'student',
    bool isParent = false,
    bool wantsVolunteer = false,
    String? institutionType,
    String? institutionName,
    String? city,
    String? licenseNumber,
    String? qualification,
    File? idDocument,
    File? certificateDocument,
    File? proofDocument,
  }) async {
    _isLoading = true;
    _pendingApproval = false;
    _errorMessage = null;
    notifyListeners();

    try {
      final serverType = isParent ? 'student' : userType;
      final normalizedGender = AgeStageHelper.normalizeUserGender(gender) ?? 'male';

      final response = await _apiClient.register(
        userType: serverType,
        name: name,
        countryCode: countryCode,
        phone: phone,
        email: email,
        password: password,
        gender: normalizedGender,
        age: age,
        institutionType: institutionType,
        institutionName: institutionName,
        city: city,
        licenseNumber: licenseNumber,
        qualification: qualification,
        idDocument: idDocument,
        certificateDocument: certificateDocument,
        proofDocument: proofDocument,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final resData = response.data is Map ? response.data['data'] : null;
        final bool isPending = (resData is Map && resData['pending_approval'] == true) ||
            (serverType != 'student' && (resData is! Map || resData['token'] == null));
        if (isPending) {
          _pendingApproval = true;
          final token = resData is Map ? resData['token']?.toString() : null;
          final userData = resData is Map ? resData['user'] : null;
          if (token != null && token.isNotEmpty && userData is Map<String, dynamic>) {
            _token = token;
            _currentUser = _mapJsonToUserModel({
              ...userData,
              'registration_status': 'pending',
            });
            await _persistSession(token, _currentUser!.phone ?? _currentUser!.email, user: _currentUser);
            NotificationService().syncDeviceTokenWithServer();
          }
          _isLoading = false;
          notifyListeners();
          return true;
        }

        if (isParent) {
          final prefs = await SharedPreferences.getInstance();
          final list = prefs.getStringList('etqan_parent_phones') ?? [];
          final fullPhone = '$countryCode${phone.trim()}';
          if (!list.contains(fullPhone)) list.add(fullPhone);
          if (!list.contains(phone.trim())) list.add(phone.trim());
          await prefs.setStringList('etqan_parent_phones', list);
        }
        final loggedIn = await login(phone, password, countryCode: countryCode);
        if (loggedIn && _currentUser != null && (!_currentUser!.hasGender || !_currentUser!.hasAge)) {
          _currentUser = UserModel(
            id: _currentUser!.id,
            name: _currentUser!.name,
            email: _currentUser!.email,
            phone: _currentUser!.phone,
            role: _currentUser!.role,
            avatar: _currentUser!.avatar,
            walletBalance: _currentUser!.walletBalance,
            quranHifzAmount: _currentUser!.quranHifzAmount,
            gender: _currentUser!.gender ?? normalizedGender,
            genderLocked: true,
            age: _currentUser!.age ?? age,
          );
          await _persistSession(_token ?? '', _currentUser!.phone ?? phone, user: _currentUser);
          notifyListeners();
        }
        if (loggedIn && wantsVolunteer && !isParent) {
          try {
            await _apiClient.submitVolunteerRequest({
              'name': name,
              'phone': '$countryCode$phone',
              'qualification': userType == 'sheikh'
                  ? (normalizedGender == 'female' ? 'معلمة / محفّظة متطوعة' : 'شيخ / محفّظ متطوع')
                  : (normalizedGender == 'female' ? 'طالبة متطوعة' : 'طالب متطوع'),
              'hours_per_week': '4',
              'category': 'تحفيظ وتلقين الصغار',
            });
          } catch (_) {}
        }
        return loggedIn;
      }
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// إكمال النوع (مرة واحدة فقط ويُقفل) والسن للمستخدمين الحاليين أو الدخول السريع
  Future<bool> completeRequiredGenderAndAge({
    String? gender,
    int? age,
  }) async {
    if (_currentUser == null) return false;
    final current = _currentUser!;
    // قفل صارم: لا يُسمح مطلقاً بتغيير النوع إذا كان محدداً مسبقاً
    final String? finalGender = current.hasGender
        ? current.gender
        : AgeStageHelper.normalizeUserGender(gender);
    final int? finalAge = age ?? current.age;

    try {
      await _apiClient.updateProfile(
        gender: current.hasGender ? null : finalGender,
        age: finalAge,
      );
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
      notifyListeners();
      return false;
    }

    _currentUser = UserModel(
      id: current.id,
      name: current.name,
      email: current.email,
      phone: current.phone,
      role: current.role,
      avatar: current.avatar,
      walletBalance: current.walletBalance,
      quranHifzAmount: current.quranHifzAmount,
      gender: finalGender,
      genderLocked: finalGender != null,
      age: finalAge,
    );
    await _persistSession(_token ?? '', current.phone ?? current.email, user: _currentUser);
    notifyListeners();
    return true;
  }

  /// Update current user data in memory (gender remains permanently locked once set)
  void updateUserData({String? name, String? phone, String? email, int? age, String? avatar}) {
    if (_currentUser != null) {
      final int? resolvedAge = age ?? _currentUser!.age;
      _currentUser = UserModel(
        id: _currentUser!.id,
        name: name ?? _currentUser!.name,
        email: email ?? _currentUser!.email,
        phone: phone ?? _currentUser!.phone,
        role: _currentUser!.role,
        avatar: avatar ?? _currentUser!.avatar,
        walletBalance: _currentUser!.walletBalance,
        quranHifzAmount: _currentUser!.quranHifzAmount,
        gender: _currentUser!.gender,
        genderLocked: _currentUser!.genderLocked,
        age: resolvedAge,
      );
      if (_token != null) {
        _persistSession(_token!, _currentUser!.phone ?? _currentUser!.email, user: _currentUser);
      }
      notifyListeners();
    }
  }

  /// إرسال كود التحقق عبر البريد الإلكتروني من السيرفر
  Future<bool> sendOtp({
    required String phone,
    String countryCode = '+966',
    String channel = 'email',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _apiClient.sendOtp(
        target: phone.trim(),
        countryCode: countryCode,
        channel: channel,
        purpose: 'login',
      );
      _isLoading = false;
      notifyListeners();
      return res.statusCode == 200;
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// استعادة الجلسة عبر البصمة المربوطة بالمستخدم والجهاز بعد التحقق من السيرفر
  Future<bool> loginWithBiometricToken(String savedToken) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await SecureTokenStorage.saveToken(savedToken);
      _token = savedToken;

      final response = await _apiClient.getProfile();
      if (response.statusCode == 200 && response.data != null) {
        final userData = response.data['data']?['user'] ?? response.data['data'];
        if (userData is Map<String, dynamic>) {
          _currentUser = _mapJsonToUserModel(userData);
          await _persistSession(
            savedToken,
            _currentUser!.phone ?? _currentUser!.email,
            user: _currentUser,
          );
          NotificationService().syncDeviceTokenWithServer();
          _isLoading = false;
          notifyListeners();
          return true;
        }
      }
      await SecureTokenStorage.clearToken();
      _token = null;
      _errorMessage = 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول بكلمة المرور';
    } catch (e) {
      await SecureTokenStorage.clearToken();
      _token = null;
      _errorMessage = AppFeedback.formatError(e);
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// التحقق من كود الـ OTP الحقيقي وتسجيل الدخول من السيرفر
  Future<bool> verifyOtpAndLogin({
    required String phone,
    required String otp,
    String countryCode = '+966',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _apiClient.verifyOtpLogin(
        target: phone.trim(),
        otp: otp.trim(),
        countryCode: countryCode,
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'];
        final token = data?['token']?.toString();
        final userData = data?['user'];
        if (token != null && token.isNotEmpty && userData is Map<String, dynamic>) {
          _currentUser = _mapJsonToUserModel(
            userData,
            fallbackType: data?['user_type']?.toString(),
          );
          await _persistSession(
            token,
            _currentUser!.phone ?? '$countryCode$phone',
            user: _currentUser,
          );
          NotificationService().syncDeviceTokenWithServer();
          _isLoading = false;
          notifyListeners();
          return true;
        }
      }
      _errorMessage = 'فشل التحقق من الحساب';
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// تسجيل الدخول عبر Google (يتطلب id_token حقيقي للتحقق منه على السيرفر)
  static const String _googleWebClientId =
      '335688923515-aq0ahjckraap60uv4jlojme7bd3r6kne.apps.googleusercontent.com';
  static const String _googleIosClientId =
      '335688923515-spsne007ukok8shdfid98st21mstrtau.apps.googleusercontent.com';

  /// تسجيل الدخول عبر Google OAuth (مع التحقق من id_token على السيرفر)
  Future<bool> signInWithGoogle({String? idToken}) async {
    if (idToken != null && idToken.trim().isNotEmpty) {
      return _signInWithSocialProvider('google', idToken);
    }
    try {
      final googleSignIn = GoogleSignIn(
        clientId: kIsWeb
            ? _googleWebClientId
            : (defaultTargetPlatform == TargetPlatform.iOS ? _googleIosClientId : null),
        serverClientId: kIsWeb ? null : _googleWebClientId,
        scopes: const ['email', 'profile'],
      );
      final account = await googleSignIn.signIn();
      if (account == null) {
        _errorMessage = 'تم إلغاء تسجيل الدخول بحساب Google.';
        notifyListeners();
        return false;
      }
      final googleAuth = await account.authentication;
      final token = (googleAuth.idToken != null && googleAuth.idToken!.trim().isNotEmpty)
          ? googleAuth.idToken
          : googleAuth.accessToken;
      if (token == null || token.trim().isEmpty) {
        _errorMessage = 'لم يتم استلام رمز التحقق من Google.';
        notifyListeners();
        return false;
      }
      return await _signInWithSocialProvider('google', token);
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
      notifyListeners();
      return false;
    }
  }

  /// تسجيل الدخول عبر Apple ID (يتطلب id_token حقيقي للتحقق منه على السيرفر)
  Future<bool> signInWithApple({String? idToken}) async {
    if (kIsWeb && (idToken == null || idToken.trim().isEmpty)) {
      _errorMessage = 'تسجيل الدخول بحساب Apple متاح على أجهزة الآيفون والآيباد فقط، يمكنك الدخول بالبريد أو الجوال أو Google.';
      notifyListeners();
      return false;
    }
    return _signInWithSocialProvider('apple', idToken);
  }

  Future<bool> _signInWithSocialProvider(String provider, String? idToken) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    if (idToken == null || idToken.trim().isEmpty) {
      _errorMessage = 'تسجيل الدخول الاجتماعي يتطلب ضبط عميل $provider الرسمي؛ يمكنك الدخول بالبريد أو الجوال وكلمة المرور.';
      _isLoading = false;
      notifyListeners();
      return false;
    }

    try {
      final res = await _apiClient.socialLogin(provider: provider, idToken: idToken.trim());
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'];
        final token = data?['token']?.toString();
        final userData = data?['user'];
        if (token != null && token.isNotEmpty && userData is Map<String, dynamic>) {
          _currentUser = _mapJsonToUserModel(userData);
          await _persistSession(token, _currentUser!.phone ?? _currentUser!.email, user: _currentUser);
          NotificationService().syncDeviceTokenWithServer();
          _isLoading = false;
          notifyListeners();
          return true;
        }
      }
    } catch (e) {
      _errorMessage = AppFeedback.formatError(e);
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// تسجيل الخروج وحذف التوكن والجلسة
  Future<void> logout() async {
    if (_token != null && _token!.isNotEmpty) {
      try {
        await _apiClient.logout();
      } catch (_) {}
    }
    _currentUser = null;
    _token = null;
    await SecureTokenStorage.clearToken();
    await SecureTokenStorage.deleteSecret('parent_backup_token');
    await BiometricService.instance.clearSession();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('parent_backup_token');
    await prefs.remove('user_id');
    await prefs.remove('user_email');
    await prefs.remove('user_phone');
    await prefs.remove('user_name');
    await prefs.remove('user_role');
    await prefs.remove('user_gender');
    await prefs.remove('user_gender_locked');
    await prefs.remove('user_age');
    await prefs.remove('user_age_group');
    notifyListeners();
  }

  UserModel _mapJsonToUserModel(
    Map<String, dynamic> json, {
    String? fallbackType,
    UserRole? fallbackRole,
  }) {
    UserRole role = fallbackRole ?? UserRole.student;
    final t = (json['type'] ?? json['user_type'] ?? fallbackType ?? json['role'])
        ?.toString()
        .toLowerCase();
    final roleField = json['role']?.toString().toLowerCase();
    if (t == 'admin' ||
        t == 'super_admin' ||
        t == 'moderator' ||
        roleField == 'admin' ||
        roleField == 'super_admin' ||
        roleField == 'moderator') {
      role = UserRole.admin;
    } else if (t == 'sheikh' || json['sheikh'] != null) {
      role = UserRole.sheikh;
    } else if (t == 'supervisor' || json['supervisor'] != null) {
      role = UserRole.supervisor;
    } else if (t == 'institution' || json['institution'] != null) {
      role = UserRole.institution;
    } else if (t == 'parent') {
      role = UserRole.parent;
    } else if (t == 'student') {
      role = fallbackRole == UserRole.parent ? UserRole.parent : UserRole.student;
    }

    double bal = 0.0;
    if (json['wallet'] != null && json['wallet']['balance'] != null) {
      bal = double.tryParse(json['wallet']['balance'].toString()) ?? 0.0;
    } else if (json['balance'] != null) {
      bal = double.tryParse(json['balance'].toString()) ?? 0.0;
    }

    final parsedGender = AgeStageHelper.normalizeUserGender(json['gender']);
    final parsedAge = int.tryParse('${json['age'] ?? ''}');
    final parsedRegStatus = (json['registration_status'] ??
            (json['sheikh'] is Map ? json['sheikh']['registration_status'] : null) ??
            (json['institution'] is Map ? json['institution']['registration_status'] : null))
        ?.toString()
        .toLowerCase();

    return UserModel(
      id: int.tryParse(json['id'].toString()) ?? 1,
      name: json['name'] ?? 'مستخدم إتقان',
      email: json['email'] ?? '',
      phone: json['phone']?.toString(),
      role: role,
      avatar: json['avatar_url'] ?? json['avatar'],
      walletBalance: bal,
      quranHifzAmount: json['quran_hifz_amount'] ?? '3 أجزاء',
      gender: parsedGender,
      genderLocked: parsedGender != null || json['gender_locked'] == true,
      age: parsedAge,
      registrationStatus: parsedRegStatus,
    );
  }
}
