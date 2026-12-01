import { PrismaClient } from '@prisma/client';

export class AuthService {
  private static prisma = new PrismaClient();

  /**
   * Idempotently synchronizes an authenticated Supabase user with the application
   * database. Never overwrites existing non-empty fields with empty values and
   * never resets wallet balances or subscription state.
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
          });
        }
        return existing;
      }

      // First-time user creation: assign free-tier defaults exactly once
      return tx.user.create({
        data: {
          supabaseAuthId: params.supabaseAuthId,
          email: cleanEmail,
          displayName: cleanName || 'Cosmic Seeker',
          avatarUrl: cleanAvatar,
          zodiacSign: cleanZodiac || 'Scorpio',
          walletMinutes: 5,
          walletCoins: 0.0,
          isSubscribed: false,
          subscriptionTier: 'Free',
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
