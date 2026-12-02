import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/country_codes.dart';
import '../../core/network/api_client.dart';
import '../../core/services/rtmp_relay_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import '../../core/widgets/country_picker_bottom_sheet.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../auth/login_screen.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final ApiClient _apiClient = ApiClient();
  int _selectedTab = 0; // 0: المعلومات الاساسية, 1: تغيير كلمة المرور

  // Tab 1 controllers
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _ageController;
  String _selectedCountryCode = '+966';

  // Tab 2 controllers
  final TextEditingController _currentPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  bool _isLoading = false;
  bool _isUploadingAvatar = false;
  File? _pickedAvatarFile;
  bool _rtmpEnabled = false;
  final TextEditingController _ytRtmpCtrl = TextEditingController();
  final TextEditingController _fbRtmpCtrl = TextEditingController();
  final TextEditingController _customRtmpCtrl = TextEditingController();

  Future<void> _pickAndUploadAvatar() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null || user.role == UserRole.student) return;

    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image);
      if (result == null || result.files.single.path == null) return;
      final file = File(result.files.single.path!);
      setState(() {
        _pickedAvatarFile = file;
        _isUploadingAvatar = true;
      });
      final res = await _apiClient.uploadProfileAvatar(file);
      final newAvatar = res.data?['data']?['user']?['avatar_url'] ??
          res.data?['data']?['avatar_url'] ??
          res.data?['data']?['avatar'];
      if (newAvatar != null && newAvatar.toString().isNotEmpty) {
        auth.updateUserData(avatar: newAvatar.toString());
      }
      if (mounted) {
        AppFeedback.showSuccess(context, 'تم تحديث الصورة الشخصية بنجاح');
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تعذر رفع الصورة الشخصية', e);
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    _nameController = TextEditingController(text: (user != null && user.name.isNotEmpty) ? user.name : 'مستخدم إتقان');
    _phoneController = TextEditingController(text: (user?.phone != null && user!.phone!.isNotEmpty) ? user.phone! : '966111111');
    final rawPhone = (user?.phone ?? '').trim();
    for (final c in CountryCodes.all) {
      if (rawPhone.startsWith(c.dialCode)) {
        _selectedCountryCode = c.dialCode;
        break;
      }
    }
    _emailController = TextEditingController(text: (user != null && user.email.isNotEmpty) ? user.email : 'supervisor3@test.com');
    _ageController = TextEditingController(text: user?.age != null ? '${user!.age}' : '');
    RtmpRelayService.load().then((cfg) {
      if (!mounted) return;
      setState(() {
        _rtmpEnabled = cfg.enabled;
        _ytRtmpCtrl.text = cfg.youtubeKeyOrUrl;
        _fbRtmpCtrl.text = cfg.facebookKeyOrUrl;
        _customRtmpCtrl.text = cfg.customRtmpUrl;
      });
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _ageController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _ytRtmpCtrl.dispose();
    _fbRtmpCtrl.dispose();
    _customRtmpCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveBasicInfo() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = auth.currentUser;
    int? oneTimeAge;
    if (currentUser != null && !currentUser.hasAge && _ageController.text.trim().isNotEmpty) {
      oneTimeAge = int.tryParse(_ageController.text.trim());
      if (oneTimeAge == null || oneTimeAge < 4 || oneTimeAge > 100) {
        AppFeedback.showError(context, 'حفظ البيانات', 'يرجى إدخال سن صحيح (من 4 إلى 100 سنة)');
        return;
      }
    }

    final existingPhone = (currentUser?.phone ?? '').trim();
    if (_phoneController.text.trim() != existingPhone) {
      final otpVerified = await _verifyEmailOtpDialog('تغيير رقم الهاتف');
      if (!otpVerified) return;
    }

    setState(() => _isLoading = true);
    try {
      if (currentUser != null && currentUser.role != UserRole.student) {
        await RtmpRelayService.save(RtmpRelayConfig(
          enabled: _rtmpEnabled,
          youtubeKeyOrUrl: _ytRtmpCtrl.text,
          facebookKeyOrUrl: _fbRtmpCtrl.text,
          customRtmpUrl: _customRtmpCtrl.text,
        ));
      }
      await _apiClient.updateProfile(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        countryCode: _selectedCountryCode,
        age: oneTimeAge,
      );

      if (auth.currentUser != null) {
        auth.updateUserData(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          phone: _phoneController.text.trim(),
          age: oneTimeAge,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ البيانات بنجاح', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Color(0xFF00875A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'فشل حفظ البيانات', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _savePassword() async {
    if (_newPasswordController.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('كلمة المرور يجب أن لا تقل عن 8 خانات', style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_newPasswordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('كلمتا المرور غير متطابقتين', style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final existingPhone = (currentUser?.phone ?? '').trim();
    if (_phoneController.text.trim() != existingPhone) {
      final otpVerified = await _verifyEmailOtpDialog('تغيير رقم الهاتف');
      if (!otpVerified) return;
    }

    setState(() => _isLoading = true);
    try {
      await _apiClient.changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
        confirmPassword: _confirmPasswordController.text,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تغيير كلمة المرور بنجاح!', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Color(0xFF00875A),
          ),
        );
        _currentPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'فشل تغيير كلمة المرور', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool> _verifyEmailOtpDialog(String actionLabel) async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      AppFeedback.showError(context, actionLabel, 'يرجى التأكد من وجود بريد إلكتروني صحيح في حسابك');
      return false;
    }

    try {
      await _apiClient.sendOtp(target: email, channel: 'email', purpose: 'login');
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'إرسال رمز التحقق', e);
      return false;
    }

    if (!mounted) return false;
    final otpCtrl = TextEditingController();
    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('تأكيد $actionLabel', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تم إرسال رمز تحقق (OTP) إلى بريدك الإلكتروني:\n$email',
                style: const TextStyle(fontFamily: 'Dubai', fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: otpCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  hintText: 'أدخل الرمز (4 أرقام)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: () async {
                final code = otpCtrl.text.trim();
                if (code.length < 4) return;
                try {
                  final res = await _apiClient.verifyOtpLogin(target: email, otp: code);
                  if (ctx.mounted && res.statusCode == 200) {
                    Navigator.pop(ctx, true);
                  }
                } catch (_) {
                  if (ctx.mounted) {
                    AppFeedback.showError(ctx, 'رمز التحقق', 'الرمز غير صحيح أو منتهي الصلاحية');
                  }
                }
              },
              child: const Text('تأكيد', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    otpCtrl.dispose();
    return verified == true;
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('حذف الحساب', textAlign: TextAlign.right, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
        content: const Text(
          'هل أنت متأكد من رغبتك في حذف الحساب نهائياً؟ سيتم حذف جميع بياناتك ولا يمكن استرجاعها.',
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Dubai'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف الحساب', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final otpVerified = await _verifyEmailOtpDialog('حذف الحساب نهائياً');
      if (!otpVerified) return;

      try {
        await _apiClient.deleteAccount();
      } catch (_) {}

      final auth = Provider.of<AuthProvider>(context, listen: false);
      await auth.logout();

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF191919)),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: const Text(
          'حسابي',
          style: TextStyle(
            fontFamily: 'Dubai',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF191919),
          ),
        ),
      ),
      body: Column(
        children: [
          // Tabs Bar matching screenshot 8 & 9 (media_1795163298752_240e7513.jpg & media_1795163325994_eeef3956.png)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
            child: Row(
              children: [
                // Tab 1: تغيير كلمة المرور
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 1),
                    child: Column(
                      children: [
                        Text(
                          'تغيير كلمة المرور',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: _selectedTab == 1 ? const Color(0xFF00875A) : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: _selectedTab == 1 ? const Color(0xFF00875A) : Colors.transparent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Tab 0: المعلومات الاساسية
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 0),
                    child: Column(
                      children: [
                        Text(
                          'المعلومات الاساسية',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: _selectedTab == 0 ? const Color(0xFF00875A) : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: _selectedTab == 0 ? const Color(0xFF00875A) : Colors.transparent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Body Form
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: _selectedTab == 0 ? _buildBasicInfoTab() : _buildPasswordTab(),
            ),
          ),
        ],
      ),
    );
  }

  // Tab 0: المعلومات الاساسية (media_1795163298752_240e7513.jpg)
  Widget _buildBasicInfoTab() {
    final user = Provider.of<AuthProvider>(context).currentUser;
    final bool canUploadAvatar = user != null && user.role != UserRole.student;
    final String? avatarUrl = user?.avatar;

    ImageProvider? avatarProvider;
    if (_pickedAvatarFile != null) {
      avatarProvider = FileImage(_pickedAvatarFile!);
    } else if (avatarUrl != null && avatarUrl.startsWith('http')) {
      avatarProvider = NetworkImage(avatarUrl);
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Avatar (Upload/Edit enabled ONLY for Sheikh / Supervisor / Institution — NOT Student)
          Center(
            child: GestureDetector(
              onTap: canUploadAvatar && !_isUploadingAvatar ? _pickAndUploadAvatar : null,
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 46,
                    backgroundColor: const Color(0xFFF9ECC9),
                    backgroundImage: avatarProvider,
                    child: avatarProvider == null
                        ? const Icon(Icons.person, size: 52, color: Color(0xFF8D6E63))
                        : null,
                  ),
                  if (canUploadAvatar)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF00875A),
                          shape: BoxShape.circle,
                        ),
                        child: _isUploadingAvatar
                            ? const Padding(
                                padding: EdgeInsets.all(7),
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.camera_alt_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Name field (الاسم)
          const Text(
            'الاسم',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF9FAF8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Phone field (رقم الجوال)
          const Text(
            'رقم الجوال',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              // Country code selector
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await CountryPickerBottomSheet.show(context);
                  if (picked != null && mounted) {
                    setState(() => _selectedCountryCode = picked.dialCode);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAF8),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_drop_down, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        _selectedCountryCode,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFFF9FAF8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Email field (البريد الالكتروني - ثابت لتسجيل الدخول)
          const Text(
            'البريد الإلكتروني (معرّف الدخول الثابت)',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _emailController,
            readOnly: true,
            keyboardType: TextInputType.emailAddress,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF1F3F0),
              helperText: 'يمكنك تسجيل الدخول بالبريد الإلكتروني أو الجوال، ويتطلب تغيير الجوال رمز تحقق على البريد.',
              helperStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.black54),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Locked Gender & Age Stage (مقفل ولا يمكن تغييره من التطبيق)
          Builder(builder: (ctx) {
            final user = Provider.of<AuthProvider>(ctx).currentUser;
            final bool isFemale = user?.isFemale == true;
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F6F4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        isFemale ? Icons.woman_rounded : Icons.man_rounded,
                        color: isFemale ? const Color(0xFF8E24AA) : const Color(0xFF00875A),
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'النوع: ${user?.genderLabel ?? "غير محدد"}',
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191919),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  if (user != null && user.hasAge) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'السن المسجل: ${user.age} سنة',
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5E9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'معتمد للمسابقات ✓',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00875A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    const Text(
                      'السن (يُضبط مرة واحدة للمسابقات)',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _ageController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.right,
                      decoration: InputDecoration(
                        hintText: 'أدخل سنك بالسنوات (4 - 100)',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),

          const SizedBox(height: 16),

          if (canUploadAvatar) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAF8),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _rtmpEnabled ? const Color(0xFF00875A) : Colors.grey.shade200,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Switch(
                        value: _rtmpEnabled,
                        activeColor: const Color(0xFF00875A),
                        onChanged: (val) => setState(() => _rtmpEnabled = val),
                      ),
                      const Expanded(
                        child: Text(
                          'إعدادات البث المتزامن الدائمة (يوتيوب / فيسبوك) 📡',
                          textAlign: TextAlign.right,
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'احفظ مفاتيحك هنا مرة واحدة لتُبث جميع حلقاتك تلقائياً على يوتيوب وفيسبوك دون إعادة كتابتها.',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.black54),
                  ),
                  if (_rtmpEnabled) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _ytRtmpCtrl,
                      decoration: InputDecoration(
                        labelText: 'مفتاح بث يوتيوب (YouTube Stream Key)',
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _fbRtmpCtrl,
                      decoration: InputDecoration(
                        labelText: 'مفتاح بث فيسبوك (Facebook Stream Key)',
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _customRtmpCtrl,
                      decoration: InputDecoration(
                        labelText: 'رابط RTMP إضافي (اختياري)',
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          const SizedBox(height: 8),

          // Save button (حفظ)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00875A),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isLoading ? null : _saveBasicInfo,
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text(
                    'حفظ',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
          ),

          const SizedBox(height: 16),

          // Delete account button (حذف الحساب)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.red, width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _confirmDeleteAccount,
            child: const Text(
              'حذف الحساب',
              style: TextStyle(
                fontFamily: 'Dubai',
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Tab 1: تغيير كلمة المرور (media_1795163325994_eeef3956.png)
  Widget _buildPasswordTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),

          // Current password (كلمة المرور الحالية)
          const Text(
            'كلمة المرور الحالية',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _currentPasswordController,
            obscureText: _obscureCurrent,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              prefixIcon: IconButton(
                icon: Icon(_obscureCurrent ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
              ),
              filled: true,
              fillColor: const Color(0xFFF9FAF8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // New password (كلمة المرور الجديدة)
          const Text(
            'كلمة المرور الجديدة',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _newPasswordController,
            obscureText: _obscureNew,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              prefixIcon: IconButton(
                icon: Icon(_obscureNew ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
              filled: true,
              fillColor: const Color(0xFFF9FAF8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Confirm new password (تأكيد كلمة المرور الجديدة)
          const Text(
            'تأكيد كلمة المرور الجديدة',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirm,
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              prefixIcon: IconButton(
                icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              filled: true,
              fillColor: const Color(0xFFF9FAF8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 30),

          // Save button (حفظ)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00875A),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isLoading ? null : _savePassword,
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text(
                    'حفظ',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
