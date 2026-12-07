enum SubscriptionTier {
  free,
  gold,
  platinum,
  diamond,
}

enum AstroZenFeature {
  dailyHoroscope,
  weeklyHoroscope,
  basicKundli,
  advancedKundli,
  compatibilityAnalysis,
  aiAstrologer,
  priorityAi,
  exclusiveReports,
}

class BillingProductIds {
  // Subscriptions (Monthly & Yearly with ₹11 / 7-day paid intro offer in Play Console)
  static const String goldMonthly = 'astrozen_gold_monthly';
  static const String goldYearly = 'astrozen_gold_yearly';
  static const String platinumMonthly = 'astrozen_platinum_monthly';
  static const String platinumYearly = 'astrozen_platinum_yearly';
  static const String diamondMonthly = 'astrozen_diamond_monthly';
  static const String diamondYearly = 'astrozen_diamond_yearly';

  static const Set<String> subscriptionIds = {
    goldMonthly,
    goldYearly,
    platinumMonthly,
    platinumYearly,
    diamondMonthly,
    diamondYearly,
  };

  // One-Time Digital Astrology Reports (Non-consumable permanent/stated unlocks)
  static const String kundliDetailedReport = 'kundli_detailed_report';
  static const String kundliCompatibilityReport = 'kundli_compatibility_report';
  static const String careerAstrologyReport = 'career_astrology_report';
  static const String personalisedAstrologyReport = 'personalised_astrology_report';

  static const Set<String> reportIds = {
    kundliDetailedReport,
    kundliCompatibilityReport,
    careerAstrologyReport,
    personalisedAstrologyReport,
  };

  static Set<String> get allProductIds => {...subscriptionIds, ...reportIds};

  static String subscriptionIdFor(SubscriptionTier tier, {required bool yearly}) {
    switch (tier) {
      case SubscriptionTier.gold:
        return yearly ? goldYearly : goldMonthly;
      case SubscriptionTier.platinum:
        return yearly ? platinumYearly : platinumMonthly;
      case SubscriptionTier.diamond:
        return yearly ? diamondYearly : diamondMonthly;
      case SubscriptionTier.free:
        return goldMonthly;
    }
  }
}

class TierEntitlements {
  static SubscriptionTier parseTier(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'gold':
        return SubscriptionTier.gold;
      case 'platinum':
        return SubscriptionTier.platinum;
      case 'diamond':
        return SubscriptionTier.diamond;
      default:
        return SubscriptionTier.free;
    }
  }

  static String displayName(SubscriptionTier tier) {
    switch (tier) {
      case SubscriptionTier.gold:
        return 'Gold';
      case SubscriptionTier.platinum:
        return 'Platinum';
      case SubscriptionTier.diamond:
        return 'Diamond';
      case SubscriptionTier.free:
        return 'Free';
    }
  }

  static int aiQuestionLimit(SubscriptionTier tier) {
    switch (tier) {
      case SubscriptionTier.free:
        return 2;
      case SubscriptionTier.gold:
        return 10;
      case SubscriptionTier.platinum:
        return 30;
      case SubscriptionTier.diamond:
        return -1; // Expanded / unlimited
    }
  }

  static bool canAccess(
    SubscriptionTier tier,
    AstroZenFeature feature, {
    Set<String> ownedReports = const {},
  }) {
    switch (feature) {
      case AstroZenFeature.dailyHoroscope:
      case AstroZenFeature.basicKundli:
      case AstroZenFeature.aiAstrologer:
        return true;
      case AstroZenFeature.weeklyHoroscope:
        return tier.index >= SubscriptionTier.gold.index;
      case AstroZenFeature.advancedKundli:
        return tier.index >= SubscriptionTier.platinum.index ||
            ownedReports.contains(BillingProductIds.kundliDetailedReport);
      case AstroZenFeature.compatibilityAnalysis:
        return tier.index >= SubscriptionTier.platinum.index ||
            ownedReports.contains(BillingProductIds.kundliCompatibilityReport);
      case AstroZenFeature.priorityAi:
      case AstroZenFeature.exclusiveReports:
        return tier == SubscriptionTier.diamond;
    }
  }
}
