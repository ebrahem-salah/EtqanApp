import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/country_codes.dart';
import '../../core/widgets/country_picker_bottom_sheet.dart';
import '../../core/services/biometric_service.dart';
import '../../providers/auth_provider.dart';
import '../student/student_home_screen.dart';
import 'register_screen.dart';
import 'forgot_password_screen.dart';
import 'otp_verification_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool skipAutoBiometric;
  const LoginScreen({super.key, this.skipAutoBiometric = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loginByEmail = false;
  bool _rememberMe = true;
  bool _obscurePassword = true;
  String _selectedCountryCode = '+20';
  String _selectedCountryFlag = '🇪🇬';

  bool _canUseBiometrics = false;
  bool _isBiometricEnabled = false;

  @override
  void initState() {
    super.initState();
    // الالتقاط التلقائي لكود الدولة حسب موقع وجهاز المستخدم
    final detectedCountry = CountryCodes.detectDeviceCountry();
    _selectedCountryCode = detectedCountry.dialCode;
    _selectedCountryFlag = detectedCountry.flag;
    _initBiometrics();
  }

  Future<void> _initBiometrics() async {
    final available = await BiometricService.instance.isBiometricAvailable();
    final enabled = await BiometricService.instance.isBoundToCurrentDevice();
    final savedPhone = await BiometricService.instance.getSavedPhone();

    if (mounted) {
      setState(() {
        _canUseBiometrics = available;
        _isBiometricEnabled = enabled;
        if (savedPhone != null && savedPhone.isNotEmpty) {
          if (savedPhone.contains('@') && _emailController.text.isEmpty) {
            _emailController.text = savedPhone;
          } else if (!savedPhone.contains('@') && _phoneController.text.isEmpty) {
            _phoneController.text = savedPhone;
          }
        }
      });
    }

    // If biometric login is enabled & bound to this user+device, prompt authentication automatically
    if (!widget.skipAutoBiometric && available && enabled && savedPhone != null && savedPhone.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _handleBiometricLogin();
      });
    }
  }

  Future<void> _handleBiometricLogin() async {
    final isBound = await BiometricService.instance.isBoundToCurrentDevice();
    final savedToken = await BiometricService.instance.getSavedToken();
    if (!isBound || savedToken == null || savedToken.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى تسجيل الدخول بكلمة المرور أولاً لربط البصمة بهذا الجهاز',
                style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    final authenticated = await BiometricService.instance.authenticate(
      customReason: 'يرجى تأكيد بصمة الإصبع أو FaceID لتسجيل الدخول إلى تطبيق إتقان',
    );

    if (authenticated && mounted) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final ok = await auth.loginWithBiometricToken(savedToken);
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ تم التحقق من البصمة بنجاح! مرحباً بك في إتقان',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            backgroundColor: Color(0xFF00875A),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(auth.errorMessage ?? 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول بكلمة المرور',
                style: const TextStyle(fontFamily: 'Dubai')),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _showBiometricOptInBottomSheet(String phone) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 28.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFF00875A).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.fingerprint_rounded, size: 44, color: Color(0xFF00875A)),
            ),
            const SizedBox(height: 18),
            const Text(
              'تسجيل الدخول السريع بالبصمة',
              style: TextStyle(
                fontFamily: 'Dubai',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF191919),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'هل ترغب في تفعيل بصمة الإصبع أو التعرف على الوجه (FaceID) لتسجيل الدخول بلمسة واحدة في المرات القادمة؟',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Dubai',
                fontSize: 14,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00875A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final ok = await BiometricService.instance.authenticate(
                    customReason: 'تأكيد تفعيل البصمة لتطبيق إتقان',
                  );
                  if (ok) {
                    final auth = Provider.of<AuthProvider>(context, listen: false);
                    final userId = auth.currentUser?.id;
                    final token = auth.token;
                    if (userId != null && token != null && token.isNotEmpty) {
                      await BiometricService.instance.bindToUserAndDevice(
                        userId: userId,
                        identifier: phone,
                        token: token,
                      );
                    }
                  }
                  if (mounted) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
                    );
                  }
                },
                icon: const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
                label: const Text(
                  'تفعيل البصمة الآن',
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                if (_rememberMe) {
                  await BiometricService.instance.saveUserSession(phone);
                }
                if (mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
                  );
                }
              },
              child: const Text(
                'ليس الآن، المتابعة كالمعتاد',
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 13,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    final identifier = _loginByEmail ? _emailController.text.trim() : _phoneController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_loginByEmail
              ? 'يرجى إدخال البريد الإلكتروني وكلمة المرور'
              : 'يرجى إدخال رقم الجوال وكلمة المرور'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.login(
      identifier,
      password,
      countryCode: _selectedCountryCode,
      isEmail: _loginByEmail,
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم تسجيل الدخول بنجاح!', style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: Color(0xFF00875A),
          duration: Duration(seconds: 2),
        ),
      );
      final sessionKey = auth.currentUser?.phone ?? identifier;
      if (_canUseBiometrics && !_isBiometricEnabled) {
        _showBiometricOptInBottomSheet(sessionKey);
      } else {
        if (_rememberMe) {
          await BiometricService.instance.saveUserSession(sessionKey);
        }
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
        );
      }
    } else if (mounted) {
      final rawErr = auth.errorMessage ?? '';
      final isInvalidCreds = rawErr.contains('401') ||
          rawErr.contains('غير صحيحة') ||
          rawErr.toLowerCase().contains('invalid') ||
          rawErr.toLowerCase().contains('unauthorized');
      final displayErr = isInvalidCreds
          ? (_loginByEmail
              ? 'البريد الإلكتروني أو كلمة المرور غير صحيحة'
              : 'رقم الجوال أو كلمة المرور غير صحيحة')
          : (rawErr.isNotEmpty ? rawErr : 'بيانات الدخول غير صحيحة');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '❌ $displayErr',
            style: const TextStyle(fontFamily: 'Dubai'),
          ),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _navigateToOtp() async {
    final target = _emailController.text.trim();
    if (target.isEmpty || !target.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال البريد الإلكتروني لإرسال رمز التحقق (OTP)',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ok = await auth.sendOtp(phone: target, countryCode: _selectedCountryCode, channel: 'email');

    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            auth.errorMessage ?? 'تعذر إرسال رمز التحقق إلى البريد الإلكتروني حالياً',
            style: const TextStyle(fontFamily: 'Dubai'),
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OtpVerificationScreen(
          phone: target,
          countryCode: _selectedCountryCode,
          initialViaWhatsApp: false,
        ),
      ),
    );
  }

  void _handleGoogleSignIn() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.signInWithGoogle();
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم تسجيل الدخول بحساب Google بنجاح!',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: Color(0xFF00875A),
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            auth.errorMessage ?? 'يرجى تسجيل الدخول بالبريد الإلكتروني أو الجوال وكلمة المرور',
            style: const TextStyle(fontFamily: 'Dubai'),
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _handleAppleSignIn() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.signInWithApple();
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم تسجيل الدخول بـ Apple ID بنجاح!',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: Color(0xFF00875A),
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            auth.errorMessage ?? 'يرجى تسجيل الدخول بالبريد الإلكتروني أو الجوال وكلمة المرور',
            style: const TextStyle(fontFamily: 'Dubai'),
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    const deepGreen = Color(0xFF103525);
    const primaryGreen = Color(0xFF08623C);
    const warmPaper = Color(0xFFFBFAF5);
    const mintBg = Color(0xFFE9F4ED);
    const lineBorder = Color(0xFFCCD9D0);
    const inkColor = Color(0xFF182921);
    const mutedColor = Color(0xFF53665C);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: warmPaper,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Modern Deep Green Arch Hero Header
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: deepGreen,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Stack(
                    children: [
                      Positioned(
                        left: -20,
                        bottom: -45,
                        child: Container(
                          width: 170,
                          height: 150,
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(90)),
                            border: Border.all(color: const Color(0xFF9DC3A6).withValues(alpha: 0.25)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                        child: Row(
                          children: [
                            Container(
                              width: 88,
                              height: 98,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFEF9),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/logo/etqan_logo_original.png',
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Image.asset(AppAssets.logo, fit: BoxFit.contain),
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'إتقان',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFF4F9F2),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'حلقات القرآن والسنة والعلوم الشرعية',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 12.5,
                                      color: Color(0xFFC4D9CB),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'تسجيل الدخول',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: inkColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'أدخل بياناتك للمتابعة إلى حلقاتك وسجل الحفظ',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: mutedColor),
                    ),
                    const SizedBox(height: 16),

                    // Segmented Switch: رقم الجوال / البريد الإلكتروني
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDF2EC),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFFDCE7DF)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _loginByEmail = false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: !_loginByEmail ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                  boxShadow: !_loginByEmail
                                      ? [BoxShadow(color: deepGreen.withValues(alpha: 0.06), blurRadius: 4)]
                                      : null,
                                ),
                                child: Center(
                                  child: Text(
                                    'رقم الجوال',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: !_loginByEmail ? primaryGreen : mutedColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _loginByEmail = true),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: _loginByEmail ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                  boxShadow: _loginByEmail
                                      ? [BoxShadow(color: deepGreen.withValues(alpha: 0.06), blurRadius: 4)]
                                      : null,
                                ),
                                child: Center(
                                  child: Text(
                                    'البريد الإلكتروني',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: _loginByEmail ? primaryGreen : mutedColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (_loginByEmail)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('البريد الإلكتروني',
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: inkColor)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: lineBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.email_outlined, color: primaryGreen, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    textDirection: TextDirection.ltr,
                                    decoration: const InputDecoration(
                                      hintText: 'example@mail.com',
                                      border: InputBorder.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('رقم الجوال',
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: inkColor)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: lineBorder),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: () async {
                                    final selected = await CountryPickerBottomSheet.show(context);
                                    if (selected != null) {
                                      setState(() {
                                        _selectedCountryCode = selected.dialCode;
                                        _selectedCountryFlag = selected.flag;
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: mintBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFD7E7DA)),
                                    ),
                                    child: Row(
                                      children: [
                                        Text(_selectedCountryFlag, style: const TextStyle(fontSize: 15)),
                                        const SizedBox(width: 4),
                                        Text(
                                          _selectedCountryCode,
                                          style: const TextStyle(
                                            color: primaryGreen,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const Icon(Icons.keyboard_arrow_down, size: 16, color: primaryGreen),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _phoneController,
                                    keyboardType: TextInputType.phone,
                                    decoration: const InputDecoration(
                                      hintText: '123456789',
                                      border: InputBorder.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),

                    const Text('كلمة المرور',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: inkColor)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: lineBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              decoration: const InputDecoration(
                                hintText: '••••••••',
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              color: mutedColor,
                              size: 20,
                            ),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Remember me + Forgot password inline
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              value: _rememberMe,
                              activeColor: primaryGreen,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              onChanged: (val) => setState(() => _rememberMe = val ?? true),
                            ),
                            const Text('تذكرني',
                                style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: inkColor)),
                          ],
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                            );
                          },
                          child: const Text(
                            'نسيت كلمة المرور؟',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              color: primaryGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Primary Login + Biometric
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                                elevation: 0,
                              ),
                              onPressed: auth.isLoading ? null : _handleLogin,
                              child: auth.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Text(
                                      'دخول',
                                      style: TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        if (_canUseBiometrics) ...[
                          const SizedBox(width: 8),
                          Container(
                            height: 48,
                            width: 52,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2F1E8),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: const Color(0xFFBCD9C7)),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.fingerprint_rounded, color: Color(0xFF075437), size: 28),
                              tooltip: 'تسجيل الدخول بالبصمة أو الوجه',
                              onPressed: _handleBiometricLogin,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Secondary OTP button
                    SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          side: const BorderSide(color: Color(0xFFC2D7C9)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: _navigateToOtp,
                        icon: const Icon(Icons.chat_bubble_outline_rounded, color: primaryGreen, size: 18),
                        label: const Text(
                          'الدخول السريع برمز التحقق (OTP)',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            color: primaryGreen,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Divider
                    Row(
                      children: [
                        const Expanded(child: Divider(color: Color(0xFFDCE5DC))),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Text('أو من خلال', style: TextStyle(fontFamily: 'Dubai', color: mutedColor, fontSize: 12)),
                        ),
                        const Expanded(child: Divider(color: Color(0xFFDCE5DC))),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Providers Row (Google + Apple)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(46),
                              side: const BorderSide(color: lineBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                            ),
                            onPressed: _handleGoogleSignIn,
                            icon: SvgPicture.asset('assets/svgs/google_icon.svg', width: 18, height: 18),
                            label: const Text('Google',
                                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: inkColor)),
                          ),
                        ),
                        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(46),
                                side: const BorderSide(color: lineBorder),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                              ),
                              onPressed: _handleAppleSignIn,
                              icon: SvgPicture.asset('assets/svgs/apple_icon.svg', width: 18, height: 18),
                              label: const Text('Apple',
                                  style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: inkColor)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Create account
                    SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: mintBg,
                          side: const BorderSide(color: Color(0xFFC2D7C9)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const RegisterScreen()),
                          );
                        },
                        child: const Text(
                          'لا تمتلك حساب؟ قم بإنشاء حساب',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            color: primaryGreen,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      height: 46,
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFFDF5),
                          side: const BorderSide(color: Color(0xFFD4AF37), width: 1.3),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
                          );
                        },
                        icon: const Icon(Icons.visibility_outlined, color: Color(0xFF0E683B), size: 20),
                        label: const Text(
                          'تصفح التطبيق كزائر (بدون تسجيل)',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            color: Color(0xFF0E683B),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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

  Widget _buildSocialCircle({required Widget icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }
}
