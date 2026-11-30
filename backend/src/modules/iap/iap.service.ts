import { PrismaClient } from '@prisma/client';
import { GooglePlayValidator, VerifyPurchaseResult } from './google-play.validator.js';

export class IapService {
  private static prisma = new PrismaClient();

  public static async processAndRecordPurchase(params: {
    userId: string;
    packageName: string;
    productId: string;
    purchaseToken: string;
    isSubscription?: boolean;
  }): Promise<{ success: boolean; data: VerifyPurchaseResult; updatedUser?: any }> {
    // 1. Verify token with Google Play Validator
    const result = await GooglePlayValidator.verifyPurchase(params);

    if (!result.isValid) {
      return { success: false, data: result };
    }

    try {
      const updatedUser = await this.prisma.$transaction(async (tx) => {
        const user = await tx.user.findUnique({ where: { id: params.userId } });
        if (!user) return undefined;

        // The token is globally unique. A retry must return the existing
        // entitlement without adding wallet minutes or another ledger row.
        const existingPurchase = await tx.iapPurchase.findUnique({
          where: { purchaseToken: params.purchaseToken },
        });
        if (existingPurchase) {
          if (existingPurchase.userId !== user.id) {
            throw new Error('Purchase token is already associated with another user.');
          }
          return user;
        }

        const newMinutes = user.walletMinutes + result.grantedMinutes;
        await tx.iapPurchase.create({
          data: {
            userId: user.id,
            packageName: params.packageName,
            productId: params.productId,
            purchaseToken: params.purchaseToken,
            orderId: result.orderId,
            purchaseState: 0,
            isAcknowledged: true,
          },
        });

        const nextUser = await tx.user.update({
          where: { id: user.id },
          data: {
            walletMinutes: newMinutes,
            isSubscribed: result.isSubscription ? true : user.isSubscribed,
            subscriptionTier: result.isSubscription ? result.tier : user.subscriptionTier,
          },
        });

        await tx.walletLedger.create({
          data: {
            userId: user.id,
            deltaMinutes: result.grantedMinutes,
            deltaCoins: 0,
            balanceAfter: newMinutes,
            actionType: 'IAP_RECHARGE',
            referenceId: result.orderId,
            description: `Google Play purchase verified: ${params.productId} (+${result.grantedMinutes} mins)`,
          },
        });

        return nextUser;
      });

      return { success: true, data: result, updatedUser };
    } catch (err) {
      console.error('Error recording IAP purchase in Supabase:', err);
      return { success: true, data: result };
    }
  }
}
