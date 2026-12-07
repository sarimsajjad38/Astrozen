import 'package:astrozen/core/constants/entitlements.dart';
import 'package:astrozen/providers/subscription_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BillingProductIds & TierEntitlements', () {
    test('defines exact Google Play subscription and report product IDs', () {
      expect(BillingProductIds.subscriptionIds, {
        'astrozen_gold_monthly',
        'astrozen_gold_yearly',
        'astrozen_platinum_monthly',
        'astrozen_platinum_yearly',
        'astrozen_diamond_monthly',
        'astrozen_diamond_yearly',
      });
      expect(BillingProductIds.reportIds, {
        'kundli_detailed_report',
        'kundli_compatibility_report',
        'career_astrology_report',
        'personalised_astrology_report',
      });
    });

    test('free tier retains basic access and blocks premium features', () {
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.free,
          AstroZenFeature.dailyHoroscope,
        ),
        isTrue,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.free,
          AstroZenFeature.basicKundli,
        ),
        isTrue,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.free,
          AstroZenFeature.weeklyHoroscope,
        ),
        isFalse,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.free,
          AstroZenFeature.compatibilityAnalysis,
        ),
        isFalse,
      );
    });

    test('gold, platinum, and diamond unlock progressive entitlements', () {
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.gold,
          AstroZenFeature.weeklyHoroscope,
        ),
        isTrue,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.gold,
          AstroZenFeature.advancedKundli,
        ),
        isFalse,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.platinum,
          AstroZenFeature.advancedKundli,
        ),
        isTrue,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.platinum,
          AstroZenFeature.exclusiveReports,
        ),
        isFalse,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.diamond,
          AstroZenFeature.exclusiveReports,
        ),
        isTrue,
      );
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.diamond,
          AstroZenFeature.priorityAi,
        ),
        isTrue,
      );
    });

    test('one-time report unlocks compatibility even on free tier', () {
      expect(
        TierEntitlements.canAccess(
          SubscriptionTier.free,
          AstroZenFeature.compatibilityAnalysis,
          ownedReports: {BillingProductIds.kundliCompatibilityReport},
        ),
        isTrue,
      );
    });
  });

  group('SubscriptionProvider Server Entitlement Sync', () {
    test('applies verified server payload and handles canceled-until-expiry',
        () async {
      SharedPreferences.setMockInitialValues({});
      final sub = SubscriptionProvider();

      final futureExpiry = DateTime.now().add(const Duration(days: 10));
      await sub.applyServerPayload({
        'tier': 'platinum',
        'subscription': {
          'productId': BillingProductIds.platinumMonthly,
          'status': 'canceled',
          'autoRenew': false,
          'expiryDate': futureExpiry.toIso8601String(),
        },
        'purchasedReports': [BillingProductIds.careerAstrologyReport],
      });

      expect(sub.tier, SubscriptionTier.platinum);
      expect(sub.isSubscribed, isTrue);
      expect(sub.subscriptionStatus, 'canceled');
      expect(sub.autoRenew, isFalse);
      expect(sub.ownsReport(BillingProductIds.careerAstrologyReport), isTrue);
      expect(sub.canAccess(AstroZenFeature.advancedKundli), isTrue);

      await sub.clearOnLogout();
      expect(sub.tier, SubscriptionTier.free);
      expect(sub.isSubscribed, isFalse);
      expect(sub.ownedReports, isEmpty);
    });
  });
}
