import '../core/utils/age_stage_helper.dart';

enum UserRole { student, sheikh, supervisor, parent, institution, admin }

class UserModel {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final UserRole role;
  final String? avatar;
  final double walletBalance;
  final String? quranHifzAmount; // مقدار الحفظ
  final String? gender; // 'male' | 'female' | null
  final bool genderLocked;
  final int? age;
  final String? registrationStatus; // 'pending' | 'approved' | 'rejected'

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.role,
    this.avatar,
    this.walletBalance = 0.0,
    this.quranHifzAmount,
    this.gender,
    this.genderLocked = false,
    this.age,
    this.registrationStatus,
  });

  bool get isFemale => gender == 'female';
  bool get isMale => gender == 'male';
  bool get hasGender => gender == 'male' || gender == 'female';
  bool get hasAge => age != null && age! >= 4;
  bool get isChild => role == UserRole.student && age != null && age! < 13;
  bool get isPendingApproval =>
      (role == UserRole.sheikh || role == UserRole.institution) &&
      registrationStatus == 'pending';
  String get genderLabel => isFemale ? 'أنثى' : (isMale ? 'ذكر' : 'غير محدد');

  factory UserModel.fromJson(Map<String, dynamic> json) {
    UserRole parsedRole = UserRole.student;
    final roleStr = json['role']?.toString().toLowerCase();
    if (roleStr == 'sheikh' || roleStr == 'teacher') {
      parsedRole = UserRole.sheikh;
    } else if (roleStr == 'supervisor') {
      parsedRole = UserRole.supervisor;
    } else if (roleStr == 'parent') {
      parsedRole = UserRole.parent;
    } else if (roleStr == 'institution') {
      parsedRole = UserRole.institution;
    } else if (roleStr == 'admin' || roleStr == 'super_admin') {
      parsedRole = UserRole.admin;
    }

    final parsedGender = AgeStageHelper.normalizeUserGender(json['gender']);
    final parsedAge = int.tryParse('${json['age'] ?? ''}');

    return UserModel(
      id: json['id'] ?? 0,
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      phone: json['phone'],
      role: parsedRole,
      avatar: json['avatar'],
      walletBalance: (json['wallet_balance'] ?? 0).toDouble(),
      quranHifzAmount: json['quran_hifz_amount'],
      gender: parsedGender,
      genderLocked: parsedGender != null || json['gender_locked'] == true,
      age: parsedAge,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'role': role.name,
      'avatar': avatar,
      'wallet_balance': walletBalance,
      'quran_hifz_amount': quranHifzAmount,
      'gender': gender,
      'gender_locked': genderLocked,
      'age': age,
    };
  }
}
