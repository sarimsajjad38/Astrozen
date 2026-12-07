import { PrismaClient } from '@prisma/client';
import { env } from '../../config/env.js';
import {
  getFeaturesForTier,
  isCatalogSubscription,
  SUBSCRIPTION_PRODUCT_CATALOG,
  SubscriptionTier,
} from './entitlements.js';
import { GooglePlayValidator, VerifyPurchaseResult } from './google-play.validator.js';

export class IapService {
  private static prisma = new PrismaClient();

  /**
   * Ensures subscription_products catalog is populated idempotently.
   */
  public static async seedSubscriptionProducts() {
    for (const item of Object.values(SUBSCRIPTION_PRODUCT_CATALOG)) {
      await this.prisma.subscriptionProduct.upsert({
        where: { productId: item.productId },
        create: {
          productId: item.productId,
          planName: item.planName,
          tierRank: item.tierRank,
          billingPeriod: item.billingPeriod,
          playConfig: {
            introOffer: item.introOffer,
            autoRenewing: true,
          },
          isActive: true,
        },
        update: {
          planName: item.planName,
          tierRank: item.tierRank,
          billingPeriod: item.billingPeriod,
          playConfig: {
            introOffer: item.introOffer,
            autoRenewing: true,
          },
          isActive: true,
        },
      });
    }
  }

  public static async processAndRecordPurchase(params: {
    userId: string;
    packageName: string;
    productId: string;
    purchaseToken: string;
    isSubscription?: boolean;
  }): Promise<{ success: boolean; data: VerifyPurchaseResult; updatedUser?: any }> {
    const result = await GooglePlayValidator.verifyPurchase(params);

    if (!result.isValid) {
      await this.prisma.paymentEvent
        .create({
          data: {
            userId: params.userId,
            eventType: 'PURCHASE_VERIFICATION_FAILED',
            playReference: params.purchaseToken,
            productId: params.productId,
            processingStatus: 'failed',
            payload: { message: result.message, purchaseState: result.purchaseState },
          },
        })
        .catch(() => {});

      return { success: false, data: result };
    }

    const updatedUser = await this.prisma.$transaction(async (tx) => {
      const user = await tx.user.findUnique({ where: { id: params.userId } });
      if (!user) {
        throw new Error('Authenticated user not found.');
      }

      // Idempotency check across IapPurchase
      const existingPurchase = await tx.iapPurchase.findUnique({
        where: { purchaseToken: params.purchaseToken },
      });
      if (existingPurchase && existingPurchase.userId !== user.id) {
        throw new Error('Purchase token is already associated with another user.');
      }

      if (!existingPurchase) {
        await tx.iapPurchase.create({
          data: {
            userId: user.id,
            packageName: params.packageName,
            productId: result.productId,
            purchaseToken: params.purchaseToken,
            orderId: result.orderId,
            purchaseState: 0,
            isAcknowledged: true,
          },
        });
      }

      if (result.isSubscription) {
        const tier: SubscriptionTier = result.tier ?? 'gold';
        const status = result.subscriptionStatus ?? 'active';
        const grantsAccess =
          status === 'active' || status === 'canceled' || status === 'grace_period';

        await tx.userSubscription.upsert({
          where: { purchaseToken: params.purchaseToken },
          create: {
            userId: user.id,
            productId: result.productId,
            purchaseToken: params.purchaseToken,
            orderId: result.orderId,
            status,
            startDate: result.startDate ?? new Date(),
            expiryDate: result.expiryDate,
            autoRenew: result.autoRenew ?? true,
            lastVerifiedAt: new Date(),
          },
          update: {
            productId: result.productId,
            orderId: result.orderId,
            status,
            expiryDate: result.expiryDate,
            autoRenew: result.autoRenew ?? true,
            lastVerifiedAt: new Date(),
          },
        });

        const resolvedTier: SubscriptionTier = grantsAccess ? tier : 'free';
        await tx.userEntitlement.upsert({
          where: { userId: user.id },
          create: {
            userId: user.id,
            tier: resolvedTier,
            features: getFeaturesForTier(resolvedTier) as any,
            status: grantsAccess ? 'active' : status,
            validFrom: result.startDate ?? new Date(),
            validUntil: result.expiryDate,
          },
          update: {
            tier: resolvedTier,
            features: getFeaturesForTier(resolvedTier) as any,
            status: grantsAccess ? 'active' : status,
            validUntil: result.expiryDate,
          },
        });

        await tx.paymentEvent.create({
          data: {
            userId: user.id,
            eventType: 'SUBSCRIPTION_VERIFIED',
            playReference: result.orderId ?? params.purchaseToken,
            productId: result.productId,
            processingStatus: 'processed',
            payload: { tier: resolvedTier, status, autoRenew: result.autoRenew },
          },
        });

        return tx.user.update({
          where: { id: user.id },
          data: {
            isSubscribed: grantsAccess,
            subscriptionTier: grantsAccess ? (result.planName ?? 'Gold') : 'Free',
            subscriptionExpiresAt: result.expiryDate,
          },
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
      } else {
        // Individual one-time report purchase
        await tx.purchasedReport.upsert({
          where: {
            userId_reportProductId: {
              userId: user.id,
              reportProductId: result.productId,
            },
          },
          create: {
            userId: user.id,
            reportProductId: result.productId,
            purchaseToken: params.purchaseToken,
            orderId: result.orderId,
            verificationStatus: 'verified',
            accessStatus: 'active',
          },
          update: {
            purchaseToken: params.purchaseToken,
            orderId: result.orderId,
            verificationStatus: 'verified',
            accessStatus: 'active',
          },
        });

        await tx.paymentEvent.create({
          data: {
            userId: user.id,
            eventType: 'REPORT_VERIFIED',
            playReference: result.orderId ?? params.purchaseToken,
            productId: result.productId,
            processingStatus: 'processed',
          },
        });

        return tx.user.findUnique({
          where: { id: user.id },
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
    });

    return { success: true, data: result, updatedUser };
  }

  /**
   * Processes Google Play Real-time Developer Notifications (RTDN) delivered via Cloud Pub/Sub.
   */
  public static async handleRtdnNotification(pubsubBody: any): Promise<{ processed: boolean; reason?: string }> {
    const encoded = pubsubBody?.message?.data;
    if (!encoded || typeof encoded !== 'string') {
      return { processed: false, reason: 'Missing Pub/Sub message.data' };
    }

    const decodedStr = Buffer.from(encoded, 'base64').toString('utf8');
    const notification = JSON.parse(decodedStr);
    const packageName = notification.packageName || env.GOOGLE_PLAY_PACKAGE_NAME;

    if (notification.subscriptionNotification) {
      const { purchaseToken, subscriptionId, notificationType } =
        notification.subscriptionNotification;

      const existingSub = await this.prisma.userSubscription.findUnique({
        where: { purchaseToken },
      });

      const productId = subscriptionId || existingSub?.productId || '';
      const verified = await GooglePlayValidator.verifyPurchase({
        packageName,
        productId,
        purchaseToken,
        isSubscription: true,
      });

      if (existingSub) {
        const status = verified.subscriptionStatus ?? 'expired';
        const grantsAccess = verified.isValid;
        const resolvedTier: SubscriptionTier = grantsAccess
          ? verified.tier ?? 'gold'
          : 'free';

        await this.prisma.$transaction(async (tx) => {
          await tx.userSubscription.update({
            where: { id: existingSub.id },
            data: {
              status,
              expiryDate: verified.expiryDate ?? existingSub.expiryDate,
              autoRenew: verified.autoRenew ?? existingSub.autoRenew,
              lastVerifiedAt: new Date(),
            },
          });

          await tx.userEntitlement.upsert({
            where: { userId: existingSub.userId },
            create: {
              userId: existingSub.userId,
              tier: resolvedTier,
              features: getFeaturesForTier(resolvedTier) as any,
              status: grantsAccess ? 'active' : status,
              validUntil: verified.expiryDate ?? existingSub.expiryDate,
            },
            update: {
              tier: resolvedTier,
              features: getFeaturesForTier(resolvedTier) as any,
              status: grantsAccess ? 'active' : status,
              validUntil: verified.expiryDate ?? existingSub.expiryDate,
            },
          });

          await tx.user.update({
            where: { id: existingSub.userId },
            data: {
              isSubscribed: grantsAccess,
              subscriptionTier: grantsAccess
                ? verified.planName ?? 'Gold'
                : 'Free',
              subscriptionExpiresAt: verified.expiryDate ?? existingSub.expiryDate,
            },
          });

          await tx.paymentEvent.create({
            data: {
              userId: existingSub.userId,
              eventType: `RTDN_SUB_${notificationType}`,
              playReference: purchaseToken,
              productId,
              processingStatus: 'processed',
              payload: { status, grantsAccess },
            },
          });
        });

        return { processed: true };
      }

      await this.prisma.paymentEvent.create({
        data: {
          eventType: `RTDN_SUB_${notificationType}`,
          playReference: purchaseToken,
          productId,
          processingStatus: 'ignored',
          payload: { reason: 'Unknown purchaseToken' },
        },
      });
      return { processed: false, reason: 'Unknown purchaseToken' };
    }

    if (notification.oneTimeProductNotification) {
      const { purchaseToken, sku, notificationType } =
        notification.oneTimeProductNotification;
      const existingReport = await this.prisma.purchasedReport.findUnique({
        where: { purchaseToken },
      });

      if (existingReport && notificationType === 2) {
        // One-time product canceled / refunded
        await this.prisma.$transaction(async (tx) => {
          await tx.purchasedReport.update({
            where: { id: existingReport.id },
            data: { verificationStatus: 'revoked', accessStatus: 'revoked' },
          });
          await tx.paymentEvent.create({
            data: {
              userId: existingReport.userId,
              eventType: 'RTDN_REPORT_REVOKED',
              playReference: purchaseToken,
              productId: sku,
              processingStatus: 'processed',
            },
          });
        });
        return { processed: true };
      }
    }

    return { processed: false, reason: 'Unhandled RTDN event type' };
  }

  /**
   * Returns current server-verified entitlement status, automatically expiring
   * elapsed subscriptions.
   */
  public static async getEntitlementStatus(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        entitlement: true,
        subscriptions: {
          orderBy: { updatedAt: 'desc' },
          take: 1,
        },
        purchasedReports: {
          where: { accessStatus: 'active', verificationStatus: 'verified' },
        },
      },
    });

    if (!user) return null;

    const latestSub = user.subscriptions[0] ?? null;
    const now = new Date();

    // Expire elapsed subscription automatically
    if (
      latestSub &&
      latestSub.expiryDate &&
      latestSub.expiryDate <= now &&
      (latestSub.status === 'active' ||
        latestSub.status === 'canceled' ||
        latestSub.status === 'grace_period')
    ) {
      await this.prisma.$transaction(async (tx) => {
        await tx.userSubscription.update({
          where: { id: latestSub.id },
          data: { status: 'expired' },
        });
        await tx.userEntitlement.upsert({
          where: { userId: user.id },
          create: {
            userId: user.id,
            tier: 'free',
            features: getFeaturesForTier('free') as any,
            status: 'expired',
          },
          update: {
            tier: 'free',
            features: getFeaturesForTier('free') as any,
            status: 'expired',
          },
        });
        await tx.user.update({
          where: { id: user.id },
          data: { isSubscribed: false, subscriptionTier: 'Free' },
        });
      });

      return {
        tier: 'free' as SubscriptionTier,
        features: getFeaturesForTier('free'),
        isSubscribed: false,
        subscription: { ...latestSub, status: 'expired' },
        purchasedReports: user.purchasedReports.map((r) => r.reportProductId),
      };
    }

    const tier = ((user.entitlement?.tier ?? 'free').toLowerCase() as SubscriptionTier);
    const activeTier: SubscriptionTier =
      user.entitlement?.status === 'active' &&
      isCatalogSubscription(latestSub?.productId ?? '')
        ? tier
        : user.isSubscribed
          ? tier
          : 'free';

    return {
      tier: activeTier,
      features: getFeaturesForTier(activeTier),
      isSubscribed: activeTier !== 'free',
      subscription: latestSub,
      purchasedReports: user.purchasedReports.map((r) => r.reportProductId),
    };
  }
}
