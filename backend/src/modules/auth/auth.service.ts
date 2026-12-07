import { PrismaClient } from '@prisma/client';

export class AuthService {
  private static prisma = new PrismaClient();

  /**
   * Idempotently synchronizes an authenticated Supabase user with the application
   * database. Never overwrites existing non-empty fields with empty values and
   * never resets subscription or entitlement records.
   */
  public static async syncSupabaseUser(params: {
    supabaseAuthId: string;
    email?: string;
    displayName?: string;
    zodiacSign?: string;
    avatarUrl?: string;
  }) {
    const cleanEmail = params.email?.trim().toLowerCase() || undefined;
    const cleanName = params.displayName?.trim() || undefined;
    const cleanZodiac = params.zodiacSign?.trim() || undefined;
    const cleanAvatar = params.avatarUrl?.trim() || undefined;

    return this.prisma.$transaction(async (tx) => {
      const existing = await tx.user.findUnique({
        where: { supabaseAuthId: params.supabaseAuthId },
        include: {
          entitlement: true,
          purchasedReports: {
            where: { accessStatus: 'active', verificationStatus: 'verified' },
          },
          subscriptions: {
            orderBy: { updatedAt: 'desc' },
            take: 1,
          },
        },
      });

      if (existing) {
        const updateData: {
          email?: string;
          displayName?: string;
          zodiacSign?: string;
          avatarUrl?: string;
        } = {};

        if (cleanEmail && cleanEmail !== existing.email) {
          updateData.email = cleanEmail;
        }
        if (cleanName && cleanName.length > 0) {
          updateData.displayName = cleanName;
        }
        if (cleanZodiac && cleanZodiac.length > 0) {
          updateData.zodiacSign = cleanZodiac;
        }
        if (cleanAvatar && cleanAvatar.length > 0) {
          updateData.avatarUrl = cleanAvatar;
        }

        if (Object.keys(updateData).length > 0) {
          return tx.user.update({
            where: { id: existing.id },
            data: updateData,
            include: {
              entitlement: true,
              purchasedReports: {
                where: { accessStatus: 'active', verificationStatus: 'verified' },
              },
              subscriptions: {
                orderBy: { updatedAt: 'desc' },
                take: 1,
              },
            },
          });
        }
        return existing;
      }

      // First-time user creation: assign Free tier entitlement
      return tx.user.create({
        data: {
          supabaseAuthId: params.supabaseAuthId,
          email: cleanEmail,
          displayName: cleanName || 'Cosmic Seeker',
          avatarUrl: cleanAvatar,
          zodiacSign: cleanZodiac || 'Scorpio',
          isSubscribed: false,
          subscriptionTier: 'Free',
          entitlement: {
            create: {
              tier: 'free',
              status: 'active',
              features: {
                dailyHoroscope: true,
                weeklyHoroscope: false,
                basicKundli: true,
                advancedKundli: false,
                compatibilityAnalysis: false,
                aiQuestionsLimit: 2,
                priorityAi: false,
                exclusiveReports: false,
              },
            },
          },
        },
        include: {
          entitlement: true,
          purchasedReports: true,
          subscriptions: true,
        },
      });
    });
  }

  public static async getUserBySupabaseId(supabaseAuthId: string) {
    return this.prisma.user.findUnique({
      where: { supabaseAuthId },
    });
  }

  public static async getUserProfile(userId: string) {
    return this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        entitlement: true,
        subscriptions: {
          orderBy: { updatedAt: 'desc' },
          take: 3,
        },
        purchasedReports: {
          where: { accessStatus: 'active', verificationStatus: 'verified' },
          orderBy: { purchasedAt: 'desc' },
        },
        kundliProfiles: {
          orderBy: { createdAt: 'desc' },
          take: 5,
        },
        consultations: {
          orderBy: { startedAt: 'desc' },
          take: 5,
        },
      },
    });
  }

  public static async updateUserProfile(
    userId: string,
    data: { displayName?: string; zodiacSign?: string }
  ) {
    const updateData: { displayName?: string; zodiacSign?: string } = {};
    if (data.displayName && data.displayName.trim().length > 0) {
      updateData.displayName = data.displayName.trim();
    }
    if (data.zodiacSign && data.zodiacSign.trim().length > 0) {
      updateData.zodiacSign = data.zodiacSign.trim();
    }

    return this.prisma.user.update({
      where: { id: userId },
      data: updateData,
    });
  }
}
