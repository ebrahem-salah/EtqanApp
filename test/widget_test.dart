import 'package:flutter_test/flutter_test.dart';
import 'package:etqan/core/services/moderation_service.dart';
import 'package:etqan/core/services/rtmp_relay_service.dart';
import 'package:etqan/core/services/store_billing_service.dart';
import 'package:etqan/core/utils/age_stage_helper.dart';
import 'package:etqan/models/user_model.dart';

void main() {
  group('StoreBillingService tier resolution', () {
    test('maps private circle prices to fixed Store IAP tiers (\$2 / \$5 / \$10)', () {
      final billing = StoreBillingService.instance;
      expect(billing.resolveTierForPrice(1), 'session_tier_1');
      expect(billing.resolveTierForPrice(2), 'session_tier_1');
      expect(billing.resolveTierForPrice(5), 'session_tier_2');
      expect(billing.resolveTierForPrice(10), 'session_tier_3');
      expect(billing.resolveTierForPrice(15), 'session_tier_3');
    });

    test('exposes all 5 Support Etqan IAP tiers (\$5 / \$10 / \$25 / \$50 / \$100)', () {
      expect(StoreBillingService.supportTierIds, [
        'support_tier_1',
        'support_tier_2',
        'support_tier_3',
        'support_tier_4',
        'support_tier_5',
      ]);
      expect(StoreBillingService.defaultSupportPricesUsd['support_tier_1'], 5.0);
      expect(StoreBillingService.defaultSupportPricesUsd['support_tier_2'], 10.0);
      expect(StoreBillingService.defaultSupportPricesUsd['support_tier_3'], 25.0);
      expect(StoreBillingService.defaultSupportPricesUsd['support_tier_4'], 50.0);
      expect(StoreBillingService.defaultSupportPricesUsd['support_tier_5'], 100.0);
      expect(StoreBillingService.sheikhMultiStreamPlanId, 'sheikh_multistream_monthly');
    });
  });

  group('SheikhStreamChannel multi-platform RTMP resolution', () {
    test('resolves YouTube, Facebook, Twitch, and TikTok RTMP endpoints properly', () {
      expect(
        SheikhStreamChannel.resolveUrl('youtube', '', 'yt-key-123'),
        'rtmp://a.rtmp.youtube.com/live2/yt-key-123',
      );
      expect(
        SheikhStreamChannel.resolveUrl('facebook', '', 'fb-key-456'),
        'rtmps://live-api-s.facebook.com:443/rtmp/fb-key-456',
      );
      expect(
        SheikhStreamChannel.resolveUrl('twitch', '', 'tw-key-789'),
        'rtmp://live.twitch.tv/app/tw-key-789',
      );
      expect(
        SheikhStreamChannel.resolveUrl('tiktok', 'rtmp://push.tiktok.com/live', 'tk-key-000'),
        'rtmp://push.tiktok.com/live/tk-key-000',
      );
    });
  });

  group('AgeStageHelper competition eligibility', () {
    final maleAdult = UserModel(
      id: 1,
      name: 'طالب',
      email: 'student@etqan.com',
      role: UserRole.student,
      gender: 'male',
      age: 22,
    );

    final femaleYoung = UserModel(
      id: 2,
      name: 'طالبة',
      email: 'female@etqan.com',
      role: UserRole.student,
      gender: 'female',
      age: 14,
    );

    test('blocks male user from women-only competition', () {
      final res = AgeStageHelper.checkCompetitionEligibility(
        {'gender': 'female', 'min_age': 10, 'max_age': 30},
        maleAdult,
      );
      expect(res.eligible, isFalse);
      expect(res.isWomenOnly, isTrue);
    });

    test('blocks user older than max_age', () {
      final res = AgeStageHelper.checkCompetitionEligibility(
        {'gender': 'all', 'min_age': 8, 'max_age': 18},
        maleAdult,
      );
      expect(res.eligible, isFalse);
    });

    test('allows eligible female user within age range', () {
      final res = AgeStageHelper.checkCompetitionEligibility(
        {'gender': 'female', 'min_age': 10, 'max_age': 18},
        femaleYoung,
      );
      expect(res.eligible, isTrue);
      expect(res.isWomenOnly, isTrue);
    });
  });

  group('UserModel serialization', () {
    test('preserves admin role in json round-trip', () {
      final admin = UserModel(
        id: 129,
        name: 'Admin',
        email: 'admin@etqan.com',
        role: UserRole.admin,
      );
      final restored = UserModel.fromJson(admin.toJson());
      expect(restored.role, UserRole.admin);
      expect(restored.id, 129);
    });
  });

  group('ModerationService profanity filter', () {
    test('blocks Arabic and English insults including elongated and spaced variants', () {
      final mod = ModerationService.instance;
      expect(mod.containsProfanity('يااا حمممااار'), isTrue);
      expect(mod.containsProfanity('ع ر ص'), isTrue);
      expect(mod.containsProfanity('يلعن أبوك'), isTrue);
      expect(mod.containsProfanity('shut up bitch'), isTrue);
    });

    test('allows normal Islamic and Quranic study messages', () {
      final mod = ModerationService.instance;
      expect(mod.containsProfanity('بسم الله الرحمن الرحيم، السلام عليكم يا شيخ'), isFalse);
      expect(mod.containsProfanity('حلقة مراجعة الثلاثين جزءاً وفمي بشوق'), isFalse);
      expect(mod.containsProfanity('جزاكم الله خيراً على تصحيح التلاوة'), isFalse);
    });
  });
}
