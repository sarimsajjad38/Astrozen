import { google } from 'googleapis';
import { env } from '../../config/env.js';

export interface VerifyPurchaseResult {
  isValid: boolean;
  orderId?: string;
  purchaseState?: number;
  consumptionState?: number;
  acknowledgementState?: number;
  productId: string;
  purchaseToken: string;
  grantedMinutes: number;
  isSubscription: boolean;
  tier?: string;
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

  /**
   * Verifies In-App Purchases (one-time consumable coin packs or recurring subscriptions).
   */
  public static async verifyPurchase(params: {
    packageName: string;
    productId: string;
    purchaseToken: string;
    isSubscription?: boolean;
  }): Promise<VerifyPurchaseResult> {
    const publisher = this.getPublisherClient();

    // Purchases must fail closed. A missing service account is a deployment
    // configuration error, never evidence that a client-side purchase is valid.
    if (!publisher) {
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        grantedMinutes: 0,
        isSubscription: params.isSubscription ?? false,
        message: 'Google Play purchase verification is not configured.',
      };
    }

    try {
      if (params.isSubscription) {
        const res = await publisher.purchases.subscriptions.get({
          packageName: params.packageName,
          subscriptionId: params.productId,
          token: params.purchaseToken,
        });

        const isValid = res.data.paymentState === 1 || res.data.paymentState === 2; // 1: Received, 2: Free trial
        return {
          isValid,
          orderId: res.data.orderId ?? `SUB_${Date.now()}`,
          purchaseState: 0,
          productId: params.productId,
          purchaseToken: params.purchaseToken,
          grantedMinutes: 60,
          isSubscription: true,
          tier: params.productId.includes('annual') ? 'Annual VIP' : 'Monthly VIP',
          message: isValid ? 'Subscription verified successfully' : 'Subscription payment not completed',
        };
      } else {
        const res = await publisher.purchases.products.get({
          packageName: params.packageName,
          productId: params.productId,
          token: params.purchaseToken,
        });

        const isValid = res.data.purchaseState === 0; // 0: Purchased
        let grantedMinutes = 10;
        if (params.productId.includes('50')) grantedMinutes = 50;
        if (params.productId.includes('100')) grantedMinutes = 100;

        return {
          isValid,
          orderId: res.data.orderId ?? `ORD_${Date.now()}`,
          purchaseState: res.data.purchaseState ?? 0,
          consumptionState: res.data.consumptionState ?? 0,
          acknowledgementState: res.data.acknowledgementState ?? 0,
          productId: params.productId,
          purchaseToken: params.purchaseToken,
          grantedMinutes,
          isSubscription: false,
          message: isValid ? 'One-time product verified successfully' : 'Product purchase not valid',
        };
      }
    } catch (err: any) {
      console.error('Google Play verification error:', err?.message || err);
      return {
        isValid: false,
        productId: params.productId,
        purchaseToken: params.purchaseToken,
        grantedMinutes: 0,
        isSubscription: params.isSubscription ?? false,
        message: err?.message || 'Verification failed with Google Play API',
      };
    }
  }

}
