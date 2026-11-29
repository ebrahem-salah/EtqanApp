import '../../models/user_model.dart';

class CompetitionEligibility {
  final bool eligible;
  final String? reason;
  final String rangeLabel;
  final bool isWomenOnly;

  const CompetitionEligibility({
    required this.eligible,
    this.reason,
    required this.rangeLabel,
    required this.isWomenOnly,
  });
}

class AgeStageHelper {
  AgeStageHelper._();

  static String? normalizeUserGender(dynamic raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    if (s == 'female' || s == 'women' || s == 'woman' || s == 'f' || s == 'أنثى' || s == 'انثي' || s == 'نساء') {
      return 'female';
    }
    if (s == 'male' || s == 'men' || s == 'man' || s == 'm' || s == 'ذكر' || s == 'رجال') {
      return 'male';
    }
    return null;
  }

  /// Resolves whether a circle/class is restricted strictly to women.
  /// Under Option (B), ANY circle opened by a female or marked 'women' is strictly women-only.
  static bool isWomenOnlyClass(Map<String, dynamic> cls) {
    final explicitClassGender = cls['gender'] ?? cls['target_gender'] ?? cls['audience_gender'];
    if (explicitClassGender != null && explicitClassGender.toString().trim().isNotEmpty) {
      return normalizeUserGender(explicitClassGender) == 'female';
    }
    final creatorCandidates = [
      cls['creator_gender'],
      cls['creator'] is Map ? cls['creator']['gender'] : null,
      cls['creator'] is Map && cls['creator']['user'] is Map ? cls['creator']['user']['gender'] : null,
      cls['sheikh'] is Map ? cls['sheikh']['gender'] : null,
      cls['sheikh'] is Map && cls['sheikh']['user'] is Map ? cls['sheikh']['user']['gender'] : null,
    ];
    for (final c in creatorCandidates) {
      if (normalizeUserGender(c) == 'female') return true;
    }
    return false;
  }

  static bool canUserViewClass(Map<String, dynamic> cls, UserModel? user) {
    if (isWomenOnlyClass(cls)) {
      return user?.isFemale == true;
    }
    return true;
  }

  static bool canUserViewSheikhOrVideo(dynamic creatorGender, UserModel? viewer) {
    if (normalizeUserGender(creatorGender) == 'female') {
      return viewer?.isFemale == true;
    }
    return true;
  }

  /// Resolves the custom age range label configured for a competition ("من X إلى Y سنة").
  static String resolveCompetitionRangeLabel(Map<String, dynamic> comp) {
    final int? minAge = int.tryParse('${comp['min_age'] ?? ''}');
    final int? maxAge = int.tryParse('${comp['max_age'] ?? ''}');
    final stageName = comp['age_stage_name']?.toString().trim();

    String bounds = '';
    if (minAge != null && maxAge != null) {
      bounds = 'من $minAge إلى $maxAge سنة';
    } else if (minAge != null) {
      bounds = 'من $minAge سنة فأكثر';
    } else if (maxAge != null) {
      bounds = 'حتى $maxAge سنة';
    }

    if (bounds.isNotEmpty) {
      if (stageName != null && stageName.isNotEmpty) {
        return '$stageName ($bounds)';
      }
      return bounds;
    }

    final explicit = (comp['age_range_label'] ?? comp['age_stage_label'])?.toString().trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (stageName != null && stageName.isNotEmpty) return stageName;
    return 'جميع الأعمار';
  }

  static CompetitionEligibility checkCompetitionEligibility(
    Map<String, dynamic> comp,
    UserModel? user,
  ) {
    final compGender = normalizeUserGender(comp['gender'] ?? comp['target_gender']);
    final bool isWomenOnly = compGender == 'female';
    final String rangeLabel = resolveCompetitionRangeLabel(comp);

    if (isWomenOnly && user?.isFemale != true) {
      return CompetitionEligibility(
        eligible: false,
        reason: 'هذه المسابقة مخصصة للنساء فقط',
        rangeLabel: rangeLabel,
        isWomenOnly: true,
      );
    }

    final int? minAge = int.tryParse('${comp['min_age'] ?? ''}');
    final int? maxAge = int.tryParse('${comp['max_age'] ?? ''}');

    if (minAge != null || maxAge != null) {
      final int? userAge = user?.age;
      if (userAge == null) {
        return CompetitionEligibility(
          eligible: false,
          reason: 'يرجى استكمال سنك أولاً للانضمام لمسابقات ($rangeLabel)',
          rangeLabel: rangeLabel,
          isWomenOnly: isWomenOnly,
        );
      }
      if ((minAge != null && userAge < minAge) || (maxAge != null && userAge > maxAge)) {
        return CompetitionEligibility(
          eligible: false,
          reason: 'عذراً، هذه المسابقة متاحة ($rangeLabel) وعمرك المسجل ($userAge سنة)',
          rangeLabel: rangeLabel,
          isWomenOnly: isWomenOnly,
        );
      }
    }

    return CompetitionEligibility(
      eligible: true,
      rangeLabel: rangeLabel,
      isWomenOnly: isWomenOnly,
    );
  }
}
