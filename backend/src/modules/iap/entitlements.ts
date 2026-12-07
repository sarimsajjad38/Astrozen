export type SubscriptionTier = 'free' | 'gold' | 'platinum' | 'diamond';

export interface EntitlementFeatures {
  dailyHoroscope: boolean;
  weeklyHoroscope: boolean;
  basicKundli: boolean;
  advancedKundli: boolean;
  compatibilityAnalysis: boolean;
  aiQuestionsLimit: number; // -1 = expanded/unlimited
  priorityAi: boolean;
  exclusiveReports: boolean;
}

export interface SubscriptionCatalogItem {
  productId: string;
  planName: 'Gold' | 'Platinum' | 'Diamond';
  tier: 'gold' | 'platinum' | 'diamond';
  tierRank: number;
  billingPeriod: 'monthly' | 'yearly';
  introOffer: {
    priceInr: number;
    durationDays: number;
    isPaidIntroOffer: boolean;
  };
}

export const SUBSCRIPTION_PRODUCT_CATALOG: Record<string, SubscriptionCatalogItem> = {
  astrozen_gold_monthly: {
    productId: 'astrozen_gold_monthly',
    planName: 'Gold',
    tier: 'gold',
    tierRank: 1,
    billingPeriod: 'monthly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
  astrozen_gold_yearly: {
    productId: 'astrozen_gold_yearly',
    planName: 'Gold',
    tier: 'gold',
    tierRank: 1,
    billingPeriod: 'yearly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
  astrozen_platinum_monthly: {
    productId: 'astrozen_platinum_monthly',
    planName: 'Platinum',
    tier: 'platinum',
    tierRank: 2,
    billingPeriod: 'monthly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
  astrozen_platinum_yearly: {
    productId: 'astrozen_platinum_yearly',
    planName: 'Platinum',
    tier: 'platinum',
    tierRank: 2,
    billingPeriod: 'yearly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
  astrozen_diamond_monthly: {
    productId: 'astrozen_diamond_monthly',
    planName: 'Diamond',
    tier: 'diamond',
    tierRank: 3,
    billingPeriod: 'monthly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
  astrozen_diamond_yearly: {
    productId: 'astrozen_diamond_yearly',
    planName: 'Diamond',
    tier: 'diamond',
    tierRank: 3,
    billingPeriod: 'yearly',
    introOffer: { priceInr: 11, durationDays: 7, isPaidIntroOffer: true },
  },
};

export const REPORT_PRODUCT_IDS = new Set<string>([
  'kundli_detailed_report',
  'kundli_compatibility_report',
  'career_astrology_report',
  'personalised_astrology_report',
]);

export function getFeaturesForTier(tier: SubscriptionTier): EntitlementFeatures {
  switch (tier) {
    case 'gold':
      return {
        dailyHoroscope: true,
        weeklyHoroscope: true,
        basicKundli: true,
        advancedKundli: false,
        compatibilityAnalysis: false,
        aiQuestionsLimit: 10,
        priorityAi: false,
        exclusiveReports: false,
      };
    case 'platinum':
      return {
        dailyHoroscope: true,
        weeklyHoroscope: true,
        basicKundli: true,
        advancedKundli: true,
        compatibilityAnalysis: true,
        aiQuestionsLimit: 30,
        priorityAi: false,
        exclusiveReports: false,
      };
    case 'diamond':
      return {
        dailyHoroscope: true,
        weeklyHoroscope: true,
        basicKundli: true,
        advancedKundli: true,
        compatibilityAnalysis: true,
        aiQuestionsLimit: -1,
        priorityAi: true,
        exclusiveReports: true,
      };
    case 'free':
    default:
      return {
        dailyHoroscope: true,
        weeklyHoroscope: false,
        basicKundli: true,
        advancedKundli: false,
        compatibilityAnalysis: false,
        aiQuestionsLimit: 2,
        priorityAi: false,
        exclusiveReports: false,
      };
  }
}

export function isCatalogSubscription(productId: string): boolean {
  return Object.prototype.hasOwnProperty.call(SUBSCRIPTION_PRODUCT_CATALOG, productId);
}

export function isCatalogReport(productId: string): boolean {
  return REPORT_PRODUCT_IDS.has(productId);
}
