import { google } from 'googleapis';
import { env } from '../../config/env.js';
import {
  isCatalogReport,
  isCatalogSubscription,
  SUBSCRIPTION_PRODUCT_CATALOG,
  SubscriptionTier,
} from './entitlements.js';

export type SubscriptionLifecycleStatus =
  | 'active'
  | 'canceled'
  | 'expired'
  | 'grace_period'
  | 'on_hold'
  | 'revoked'
  | 'pending';

export interface VerifyPurchaseResult {
  isValid: boolean;
  orderId?: string;
  purchaseState?: number;
  acknowledgementState?: number;
  productId: string;
  purchaseToken: string;
  isSubscription: boolean;
  tier?: SubscriptionTier;
  planName?: string;
  subscriptionStatus?: SubscriptionLifecycleStatus;
  startDate?: Date;
  expiryDate?: Date;
  autoRenew?: boolean;
  message: string;
}

export class GooglePlayValidator {
  private static getPublisherClient() {
    if (!env.GOOGLE_PLAY_SERVICE_ACCOUNT_EMAIL || !env.GOOGLE_PLAY_PRIVATE_KEY) {
      return null;
    }

    const auth = new google.auth.JWT({
      email: env.GOOGLE_PLAY_SERVICE_ACCOUNT_EMAIL,
      key: env.GOOGLE_PLAY_PRIVATE_KEY.replace(/\\n/g, '\n'),
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });

    return google.androidpublisher({ version: 'v3', auth });
  }

  private static mapSubscriptionStateV2(
    state?: string | null
  ): { status: SubscriptionLifecycleStatus; grantsAccess: boolean } {
    switch (state) {
      case 'SUBSCRIPTION_STATE_ACTIVE':
        return { status: 'active', grantsAccess: true };
      case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD':
        return { status: 'grace_period', grantsAccess: true };
      case 'SUBSCRIPTION_STATE_CANCELED':
        return { status: 'canceled', grantsAccess: true }; // Still valid until expiryTime
      case 'SUBSCRIPTION_STATE_ON_HOLD':
        return { status: 'on_hold', grantsAccess: false };
      case 'SUBSCRIPTION_STATE_EXPIRED':
        return { status: 'expired', grantsAccess: false };
      case 'SUBSCRIPTION_STATE_PENDING':
      case 'SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED':
        return { status: 'pending', grantsAccess: false };
      default:
        return { status: 'revoked', grantsAccess: false };
    }
  }

  /**
   * Verifies subscriptions and one-time report products via Google Play Developer API.
   * Always fails closed when service account credentials or Play API validation fails.
   */
  public static async verifyPurchase(params: {
    packageName: string;
    productId: string;
    purchaseToken: string;
    isSubscription?: boolean;
  }): Promise<VerifyPurchaseResult> {
    const isSub = params.isSubscription ?? isCatalogSubscription(params.productId);

    if (isSub && !isCatalogSubscription(params.productId)) {
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        isSubscription: true,
        message: `Unknown subscription product ID: ${params.productId}`,
      };
    }

    if (!isSub && !isCatalogReport(params.productId)) {
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        isSubscription: false,
        message: `Unknown report product ID: ${params.productId}`,
      };
    }

    const publisher = this.getPublisherClient();
    if (!publisher) {
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        isSubscription: isSub,
        message: 'Google Play purchase verification is not configured on backend.',
      };
    }

    try {
      if (isSub) {
        const catalogItem = SUBSCRIPTION_PRODUCT_CATALOG[params.productId];

        // Prefer Subscriptions v2 API (supports base plans, intro offers, grace/hold/cancel)
        const v2 = await publisher.purchases.subscriptionsv2.get({
          packageName: params.packageName,
          token: params.purchaseToken,
        });

        const data = v2.data;
        const lineItem = data.lineItems?.[0];
        const expiryTimeStr = lineItem?.expiryTime;
        const startTimeStr = data.startTime;
        const expiryDate = expiryTimeStr ? new Date(expiryTimeStr) : undefined;
        const startDate = startTimeStr ? new Date(startTimeStr) : new Date();
        const autoRenew = lineItem?.autoRenewingPlan?.autoRenewEnabled ?? false;

        const mapped = this.mapSubscriptionStateV2(data.subscriptionState);
        const notExpired = !expiryDate || expiryDate.getTime() > Date.now();
        const isValid = mapped.grantsAccess && notExpired;

        // Acknowledge if Google Play reports unacknowledged
        if (
          isValid &&
          data.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING'
        ) {
          await publisher.purchases.subscriptions
            .acknowledge({
              packageName: params.packageName,
              subscriptionId: params.productId,
              token: params.purchaseToken,
              requestBody: {},
            })
            .catch(() => {});
        }

        return {
          isValid,
          orderId: data.latestOrderId ?? undefined,
          purchaseState: isValid ? 0 : 1,
          productId: lineItem?.productId ?? params.productId,
          purchaseToken: params.purchaseToken,
          isSubscription: true,
          tier: isValid ? catalogItem.tier : 'free',
          planName: catalogItem.planName,
          subscriptionStatus: notExpired ? mapped.status : 'expired',
          startDate,
          expiryDate,
          autoRenew,
          message: isValid
            ? `${catalogItem.planName} subscription verified (${mapped.status})`
            : `Subscription not active (state=${data.subscriptionState ?? 'unknown'})`,
        };
      } else {
        const res = await publisher.purchases.products.get({
          packageName: params.packageName,
          productId: params.productId,
          token: params.purchaseToken,
        });

        const purchaseState = res.data.purchaseState ?? 1; // 0=Purchased, 1=Canceled, 2=Pending
        const isValid = purchaseState === 0;

        if (isValid && res.data.acknowledgementState === 0) {
          await publisher.purchases.products
            .acknowledge({
              packageName: params.packageName,
              productId: params.productId,
              token: params.purchaseToken,
              requestBody: {},
            })
            .catch(() => {});
        }

        return {
          isValid,
          orderId: res.data.orderId ?? undefined,
          purchaseState,
          acknowledgementState: res.data.acknowledgementState ?? 0,
          productId: params.productId,
          purchaseToken: params.purchaseToken,
          isSubscription: false,
          message: isValid
            ? 'One-time report purchase verified'
            : purchaseState === 2
              ? 'Purchase is pending payment confirmation'
              : 'One-time purchase was canceled or refunded',
        };
      }
    } catch (err: any) {
      console.error('Google Play verification error:', err?.message || err);
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        isSubscription: isSub,
        message: err?.message || 'Verification failed with Google Play API',
      };
    }
  }
}
