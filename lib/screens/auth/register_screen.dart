import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/biometric_service.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/country_codes.dart';
import '../../core/widgets/country_picker_bottom_sheet.dart';
import '../../providers/auth_provider.dart';
import '../student/student_home_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _ageController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _qualificationController = TextEditingController();
  final _institutionNameController = TextEditingController();
  final _cityController = TextEditingController();
  final _licenseNumberController = TextEditingController();

  String _selectedCountryCode = '+20';
  String _selectedCountryFlag = '🇪🇬';
  String _selectedRole = 'student'; // 'student' | 'sheikh' | 'institution'
  String _institutionType = 'charity'; // 'charity' | 'center' | 'institute' | 'other'
  String? _selectedGender; // 'male' | 'female'
  DateTime? _selectedBirthDate;
  bool _wantsVolunteer = false;
  File? _idDocumentFile;
  File? _certificateDocumentFile;
  File? _proofDocumentFile;

  bool _agreeToTerms = true;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  int _currentStep = 0;

  @override
  void initState() {
    super.initState();
    final detected = CountryCodes.detectDeviceCountry();
    _selectedCountryCode = detected.dialCode;
    _selectedCountryFlag = detected.flag;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _ageController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _qualificationController.dispose();
    _institutionNameController.dispose();
    _cityController.dispose();
    _licenseNumberController.dispose();
    super.dispose();
  }

  Future<void> _pickDocument(void Function(File file) onPicked) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      );
      if (result != null && result.files.single.path != null && mounted) {
        setState(() => onPicked(File(result.files.single.path!)));
      }
    } catch (_) {}
  }

  Widget _buildDocUploadTile({
    required String title,
    required String subtitle,
    required File? file,
    required VoidCallback onTap,
  }) {
    final fileName = file?.path.split(RegExp(r'[/\\]')).last;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: file != null ? const Color(0xFFE8F5E9) : const Color(0xFFF9FAF8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: file != null ? const Color(0xFF00875A) : Colors.grey.shade300,
          ),
        ),
        child: Row(
          children: [
            Icon(
              file != null ? Icons.check_circle_rounded : Icons.upload_file_rounded,
              color: const Color(0xFF00875A),
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    fileName ?? subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 11,
                      color: file != null ? const Color(0xFF00875A) : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              file != null ? 'تغيير' : 'إرفاق',
              style: const TextStyle(
                fontFamily: 'Dubai',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF00875A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int? _calculateAgeFromBirthDate(DateTime? birthDate) {
    if (birthDate == null) return null;
    final now = DateTime.now();
    int age = now.year - birthDate.year;
    if (now.month < birthDate.month || (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial = _selectedBirthDate ?? DateTime(now.year - 18, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 100, 1, 1),
      lastDate: DateTime(now.year - 4, now.month, now.day),
      helpText: 'اختر تاريخ الميلاد',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF00875A),
              onPrimary: Colors.white,
              onSurface: Color(0xFF1E2822),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedBirthDate = picked);
    }
  }

  void _handleRegister() async {
    if (_selectedGender == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تحديد النوع (ذكر أو أنثى)',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final int? parsedAge = _calculateAgeFromBirthDate(_selectedBirthDate);
    if (parsedAge == null || parsedAge < 4 || parsedAge > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى اختيار تاريخ الميلاد (العمر من 4 إلى 100 سنة)',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_nameController.text.trim().isEmpty || _phoneController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى ملء جميع الحقول المطلوبة', style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال بريد إلكتروني صحيح (مطلوب لاستلام رمز التحقق)',
              style: TextStyle(fontFamily: 'Dubai')),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.register(
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      phone: _phoneController.text.trim(),
      password: _passwordController.text.isEmpty ? 'Pass#12345' : _passwordController.text,
      gender: _selectedGender!,
      age: parsedAge,
      countryCode: _selectedCountryCode,
      userType: _selectedRole,
      isParent: false,
      wantsVolunteer: _wantsVolunteer,
      institutionType: _selectedRole == 'institution' ? _institutionType : null,
      institutionName: _selectedRole == 'institution' ? _institutionNameController.text.trim() : null,
      city: _selectedRole == 'institution' ? _cityController.text.trim() : null,
      licenseNumber: _selectedRole == 'institution' ? _licenseNumberController.text.trim() : null,
      qualification: _selectedRole == 'sheikh' ? _qualificationController.text.trim() : null,
      idDocument: _selectedRole == 'sheikh' ? _idDocumentFile : null,
      certificateDocument: _selectedRole == 'sheikh' ? _certificateDocumentFile : null,
      proofDocument: _selectedRole == 'institution' ? _proofDocumentFile : null,
    );

    if (!mounted) return;
    if (success) {
      if (auth.pendingApproval) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.hourglass_top_rounded, color: Color(0xFF00875A), size: 28),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تم استلام طلبك بنجاح ✅',
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ),
              ],
            ),
            content: const Text(
              'تم استلام طلبك ومستنداتك بنجاح، وحسابك الآن قيد المراجعة من الإدارة. يمكنك الدخول والتصفح كزائر حتى يتم اعتماد صلاحيات العمل.',
              style: TextStyle(fontFamily: 'Dubai', height: 1.5),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00875A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(
                  auth.currentUser != null ? 'الدخول والتصفح كزائر' : 'العودة لتسجيل الدخول',
                  style: const TextStyle(fontFamily: 'Dubai', color: Colors.white),
                ),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (auth.currentUser != null) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
            (route) => false,
          );
        } else {
          Navigator.of(context).pop();
        }
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم إنشاء حسابك بنجاح! مرحباً بك في إتقان',
              style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          backgroundColor: Color(0xFF00875A),
        ),
      );

      // ربط البصمة بالمستخدم والجهاز بعد أول تسجيل فقط
      final canBio = await BiometricService.instance.isBiometricAvailable();
      final alreadyBound = await BiometricService.instance.isBoundToCurrentDevice();
      if (canBio && !alreadyBound && mounted && auth.currentUser != null && auth.token != null) {
        final enableBio = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.fingerprint_rounded, color: Color(0xFF00875A), size: 28),
                SizedBox(width: 8),
                Text('ربط البصمة بالجهاز', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
              ],
            ),
            content: const Text(
              'هل ترغب في ربط بصمة الإصبع أو الوجه بهذا الحساب والجهاز لتسجيل الدخول السريع لاحقاً؟',
              style: TextStyle(fontFamily: 'Dubai', height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('تخطي', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00875A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('ربط البصمة', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
              ),
            ],
          ),
        );
        if (enableBio == true) {
          final ok = await BiometricService.instance.authenticate(
            customReason: 'تأكيد ربط البصمة بحسابك على هذا الجهاز',
          );
          if (ok) {
            await BiometricService.instance.bindToUserAndDevice(
              userId: auth.currentUser!.id,
              identifier: auth.currentUser!.email.isNotEmpty
                  ? auth.currentUser!.email
                  : (auth.currentUser!.phone ?? _phoneController.text.trim()),
              token: auth.token!,
            );
          }
        }
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '❌ ${auth.errorMessage ?? "فشل إنشاء الحساب، تأكد من البيانات"}',
            style: const TextStyle(fontFamily: 'Dubai'),
          ),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _handleGoogleSignIn() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.signInWithGoogle();
    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
      );
    }
  }

  void _handleAppleSignIn() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.signInWithApple();
    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const deepGreen = Color(0xFF103525);
    const primaryGreen = Color(0xFF08623C);
    const warmPaper = Color(0xFFFBFAF5);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: warmPaper,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Modern Deep Green Hero Header with Arch & Emblem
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
                        left: -10,
                        bottom: -45,
                        child: Container(
                          width: 170,
                          height: 150,
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(90)),
                            border: Border.all(color: const Color(0xFFB4D6BD).withValues(alpha: 0.22)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    if (_currentStep > 0) {
                                      setState(() => _currentStep--);
                                    } else {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF214B38),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFFBDD5C4).withValues(alpha: 0.32)),
                                    ),
                                    child: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 18),
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  width: 86,
                                  height: 96,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFEF9),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Image.asset(
                                    'assets/logo/etqan_logo_original.png',
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Image.asset(AppAssets.logo, fit: BoxFit.contain),
                                  ),
                                ),
                                const Spacer(),
                                const SizedBox(width: 42),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'إنشاء حساب جديد',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'أكمل بياناتك في 3 خطوات بسيطة',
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
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 3-Step Progress Panel
                    _buildStepProgressPanel(primaryGreen),
                    const SizedBox(height: 16),

                    if (_currentStep == 0) ...[

              // Gender Selector: ذكر / أنثى
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _selectedGender == null ? Colors.grey.shade300 : const Color(0xFF00875A).withOpacity(0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'النوع',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF191919),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildGenderCard(
                          value: 'male',
                          title: 'ذكر',
                          icon: Icons.man_rounded,
                          activeColor: const Color(0xFF00875A),
                        ),
                        const SizedBox(width: 10),
                        _buildGenderCard(
                          value: 'female',
                          title: 'أنثى',
                          icon: Icons.woman_rounded,
                          activeColor: const Color(0xFF8E24AA),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Role Selector: دارس / ولي أمر / شيخ / مؤسسة (2x2 Grid)
              Column(
                children: [
                  Row(
                    children: [
                      _buildRoleCard(
                        value: 'student',
                        title: _selectedGender == 'female' ? 'دارسة' : 'دارس / طالب',
                        subtitle: 'حفظ ومراجعة',
                        icon: Icons.school_rounded,
                      ),
                      const SizedBox(width: 8),
                      _buildRoleCard(
                        value: 'parent',
                        title: _selectedGender == 'female' ? 'ولية أمر' : 'ولي أمر',
                        subtitle: 'متابعة وإضافة الأبناء',
                        icon: Icons.family_restroom_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildRoleCard(
                        value: 'sheikh',
                        title: _selectedGender == 'female' ? 'معلمة' : 'شيخ / معلم',
                        subtitle: 'إدارة الحلقات',
                        icon: Icons.menu_book_rounded,
                      ),
                      const SizedBox(width: 8),
                      _buildRoleCard(
                        value: 'institution',
                        title: 'مؤسسة',
                        subtitle: 'مقرأة أو جمعية',
                        icon: Icons.business_rounded,
                      ),
                    ],
                  ),
                ],
              ),
              if (_selectedRole == 'sheikh') ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF00875A).withOpacity(0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'بيانات ومستندات اعتماد الشيخ',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                      ),
                      const SizedBox(height: 10),
                      _buildFigmaField(
                        label: 'المؤهل العلمي / الإجازات القرآنية',
                        controller: _qualificationController,
                        hint: 'مثال: إجازة برواية حفص عن عاصم',
                      ),
                      const SizedBox(height: 10),
                      _buildDocUploadTile(
                        title: 'صورة الهوية / البطاقة / الباسبور',
                        subtitle: 'ارفع صورة واضحة أو ملف PDF',
                        file: _idDocumentFile,
                        onTap: () => _pickDocument((f) => _idDocumentFile = f),
                      ),
                      const SizedBox(height: 8),
                      _buildDocUploadTile(
                        title: 'الشهادات أو الإجازات (اختياري)',
                        subtitle: 'صورة الشهادة أو ملف PDF',
                        file: _certificateDocumentFile,
                        onTap: () => _pickDocument((f) => _certificateDocumentFile = f),
                      ),
                    ],
                  ),
                ),
              ] else if (_selectedRole == 'institution') ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF00875A).withOpacity(0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'بيانات وإثباتات المؤسسة / المدرسة / الجامع',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final opt in const [
                            ('charity', 'جمعية خيرية'),
                            ('center', 'مركز تحفيظ'),
                            ('institute', 'معهد / مدرسة'),
                            ('other', 'جامع / أخرى'),
                          ])
                            ChoiceChip(
                              label: Text(opt.$2, style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: _institutionType == opt.$1 ? Colors.white : Colors.black87)),
                              selected: _institutionType == opt.$1,
                              selectedColor: const Color(0xFF00875A),
                              onSelected: (_) => setState(() => _institutionType = opt.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildFigmaField(
                        label: 'اسم المؤسسة / المدرسة / الجامع',
                        controller: _institutionNameController,
                        hint: 'مثال: جمعية إتقان لتحفيظ القرآن',
                      ),
                      const SizedBox(height: 10),
                      _buildFigmaField(
                        label: 'المدينة',
                        controller: _cityController,
                        hint: 'مثال: الرياض / القاهرة',
                      ),
                      const SizedBox(height: 10),
                      _buildFigmaField(
                        label: 'رقم الترخيص أو السجل (إن وجد)',
                        controller: _licenseNumberController,
                        hint: 'أدخل رقم الترخيص الرسمي',
                      ),
                      const SizedBox(height: 10),
                      _buildDocUploadTile(
                        title: 'مستند الإثبات أو الترخيص الرسمي',
                        subtitle: 'ارفع ملف PDF أو صورة إثبات المؤسسة',
                        file: _proofDocumentFile,
                        onTap: () => _pickDocument((f) => _proofDocumentFile = f),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    elevation: 0,
                  ),
                  onPressed: () => setState(() => _currentStep = 1),
                  child: const Text(
                    'التالي: البيانات الشخصية',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
              ],
              if (_currentStep == 1) ...[

              // Field 1: الاسم
              _buildFigmaField(
                label: 'الاسم',
                controller: _nameController,
                hint: 'أدخل اسمك الكامل',
              ),
              const SizedBox(height: 12),

              // Field 1B: تاريخ الميلاد
              GestureDetector(
                onTap: _pickBirthDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'تاريخ الميلاد *',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _selectedBirthDate == null
                                  ? 'اضغط لاختيار تاريخ الميلاد (اليوم / الشهر / السنة)'
                                  : '${_selectedBirthDate!.year}-${_selectedBirthDate!.month.toString().padLeft(2, '0')}-${_selectedBirthDate!.day.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                color: _selectedBirthDate == null ? Colors.grey.shade400 : const Color(0xFF1E2822),
                                fontSize: 13,
                                fontWeight: _selectedBirthDate == null ? FontWeight.normal : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.calendar_today_rounded, color: Color(0xFF00875A), size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Field 2: رقم الجوال (With +966)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    // Flag chip with smart country picker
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
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF00875A).withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Text(_selectedCountryFlag, style: const TextStyle(fontSize: 14)),
                            const SizedBox(width: 4),
                            Text(
                              _selectedCountryCode,
                              style: const TextStyle(
                                color: Color(0xFF00875A),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_down, size: 16, color: Colors.grey),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'رقم الجوال',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          Text(
                            'الدولة: ${CountryCodes.all.firstWhere((c) => c.dialCode == _selectedCountryCode, orElse: () => CountryCodes.all.first).nameAr}',
                            style: const TextStyle(fontSize: 10.5, color: Color(0xFF00875A), fontWeight: FontWeight.w600),
                          ),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              hintText: '123456789',
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Field 3: البريد الالكتروني
              _buildFigmaField(
                label: 'البريد الالكتروني',
                controller: _emailController,
                hint: 'example@mail.com',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFC2D7C9)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: () => setState(() => _currentStep = 0),
                        child: const Text('السابق',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: primaryGreen)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                          elevation: 0,
                        ),
                        onPressed: () => setState(() => _currentStep = 2),
                        child: const Text(
                          'التالي: كلمة المرور والتأكيد',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              ],
              if (_currentStep == 2) ...[

              // Field 4: كلمة المرور
              _buildFigmaPasswordField(
                label: 'كلمة المرور',
                controller: _passwordController,
                obscureText: _obscurePassword,
                onToggle: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
              const SizedBox(height: 12),

              // Field 5: تأكيد كلمة المرور
              _buildFigmaPasswordField(
                label: 'تأكيد كلمة المرور',
                controller: _confirmPasswordController,
                obscureText: _obscureConfirm,
                onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              const SizedBox(height: 12),

              if (_selectedRole != 'parent')
                Row(
                  children: [
                    Checkbox(
                      value: _wantsVolunteer,
                      activeColor: const Color(0xFF00875A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                      onChanged: (val) => setState(() => _wantsVolunteer = val ?? false),
                    ),
                    const Expanded(
                      child: Text(
                        'أرغب بالتطوع في مبادرات إتقان الخيرية 🤝 (يمكن إكماله من داخل التطبيق)',
                        style: TextStyle(fontSize: 12, color: Colors.black87, fontFamily: 'Dubai'),
                      ),
                    ),
                  ],
                ),

              // Terms & Conditions Checkbox
              Row(
                children: [
                  Checkbox(
                    value: _agreeToTerms,
                    activeColor: const Color(0xFF00875A),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    onChanged: (val) => setState(() => _agreeToTerms = val ?? true),
                  ),
                  Expanded(
                    child: RichText(
                      text: const TextSpan(
                        style: TextStyle(fontSize: 12, color: Colors.black87, fontFamily: 'Dubai'),
                        children: [
                          TextSpan(text: 'لقد قرأت وأوافق على '),
                          TextSpan(
                            text: 'الشروط والأحكام',
                            style: TextStyle(
                              color: Color(0xFF00875A),
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Button: تسجيل
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFC2D7C9)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: () => setState(() => _currentStep = 1),
                        child: const Text('السابق',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: primaryGreen)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                          elevation: 0,
                        ),
                        onPressed: _handleRegister,
                        child: const Text(
                          'إنشاء الحساب',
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
                ],
              ),
              ],
              const SizedBox(height: 18),

              // Divider: أو من خلال
              Row(
                children: [
                  Expanded(child: Divider(color: Colors.grey.shade400)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('أو من خلال', style: TextStyle(color: Colors.black54, fontSize: 12)),
                  ),
                  Expanded(child: Divider(color: Colors.grey.shade400)),
                ],
              ),
              const SizedBox(height: 16),

              // Social Icons: Google & Apple
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _handleGoogleSignIn,
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey.shade300),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: SvgPicture.asset('assets/svgs/google_icon.svg', width: 22, height: 22),
                      ),
                    ),
                  ),
                  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                    const SizedBox(width: 16),
                    GestureDetector(
                      onTap: _handleAppleSignIn,
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade300),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: SvgPicture.asset('assets/svgs/apple_icon.svg', width: 22, height: 22),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),

              // Link: لديك حساب بالفعل؟ تسجيل الدخول
              Center(
                child: GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: RichText(
                    text: const TextSpan(
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Colors.black87),
                      children: [
                        TextSpan(text: 'لديك حساب بالفعل؟ '),
                        TextSpan(
                          text: 'تسجيل الدخول',
                          style: TextStyle(
                            color: Color(0xFF00875A),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ],
    ),
  ),
),
);
  }

  Widget _buildStepProgressPanel(Color primaryGreen) {
    final steps = ['نوع الحساب', 'البيانات', 'التأكيد'];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD6E4DA)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'مراحل التسجيل',
                style: TextStyle(fontFamily: 'Dubai', fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF182921)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF4EC),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'خطوة ${_currentStep + 1} من 3',
                  style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, fontWeight: FontWeight.bold, color: primaryGreen),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(steps.length, (i) {
              final isCurrent = i == _currentStep;
              final isDone = i < _currentStep;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _currentStep = i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? const Color(0xFFEDF7EF)
                          : (isDone ? const Color(0xFFE3F2E8) : const Color(0xFFF6F8F6)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isCurrent ? primaryGreen : (isDone ? const Color(0xFFBFDCC9) : const Color(0xFFD7E4D9)),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: isCurrent ? primaryGreen : (isDone ? const Color(0xFFE3F2E8) : const Color(0xFFEDF2ED)),
                            shape: BoxShape.circle,
                            border: Border.all(color: isCurrent ? primaryGreen : const Color(0xFFBFDCC9)),
                          ),
                          alignment: Alignment.center,
                          child: isDone
                              ? Icon(Icons.check, size: 15, color: primaryGreen)
                              : Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isCurrent ? Colors.white : const Color(0xFF46604F),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          steps[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isCurrent || isDone ? primaryGreen : const Color(0xFF4C6254),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildGenderCard({
    required String value,
    required String title,
    required IconData icon,
    required Color activeColor,
  }) {
    final bool selected = _selectedGender == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedGender = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? activeColor.withOpacity(0.10) : const Color(0xFFF9FAF8),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? activeColor : Colors.grey.shade300,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: selected ? activeColor : Colors.grey.shade600, size: 22),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: selected ? activeColor : const Color(0xFF191919),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle_rounded, size: 16, color: activeColor),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final bool selected = _selectedRole == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRole = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE8F5E9) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? const Color(0xFF00875A) : Colors.grey.shade300,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? const Color(0xFF00875A) : Colors.grey.shade600,
                size: 22,
              ),
              const SizedBox(height: 4),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: selected ? const Color(0xFF00875A) : const Color(0xFF191919),
                ),
              ),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 10,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFigmaField({
    required String label,
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFigmaPasswordField({
    required String label,
    required TextEditingController controller,
    required bool obscureText,
    required VoidCallback onToggle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: Colors.grey,
              size: 20,
            ),
            onPressed: onToggle,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
                TextField(
                  controller: controller,
                  obscureText: obscureText,
                  decoration: const InputDecoration(
                    hintText: '*****************',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
