import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/constants/entitlements.dart';
import '../providers/subscription_provider.dart';
import 'astrozen_api_service.dart';

class GooglePlayBillingService {
  static final GooglePlayBillingService _instance =
      GooglePlayBillingService._internal();
  factory GooglePlayBillingService() => _instance;
  GooglePlayBillingService._internal();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool _isAvailable = false;
  bool get isAvailable => _isAvailable;

  List<ProductDetails> _products = [];
  List<ProductDetails> get products => List.unmodifiable(_products);

  final Map<String, PurchaseDetails> _restoredSubscriptions = {};

  Function(String message, bool success, {bool isPending})? onPurchaseResult;
  VoidCallback? onProductsUpdated;

  Future<void> init(BuildContext? context) async {
    try {
      _isAvailable = await _iap.isAvailable();
      if (!_isAvailable) {
        debugPrint('[GooglePlayBilling] Google Play Billing unavailable');
        return;
      }

      await _subscription?.cancel();
      _subscription = _iap.purchaseStream.listen(
        (purchaseDetailsList) {
          if (context == null || !context.mounted) return;
          _handlePurchaseUpdates(purchaseDetailsList, context);
        },
        onDone: () => _subscription?.cancel(),
        onError: (error) {
          debugPrint('[GooglePlayBilling] Purchase stream error: $error');
        },
      );

      final response =
          await _iap.queryProductDetails(BillingProductIds.allProductIds);
      if (response.error == null) {
        _products = response.productDetails;
        onProductsUpdated?.call();
        debugPrint(
          '[GooglePlayBilling] Loaded ${_products.length} products from Google Play',
        );
      } else {
        debugPrint(
          '[GooglePlayBilling] Product query error: ${response.error?.message}',
        );
      }
    } catch (e) {
      debugPrint('[GooglePlayBilling] Init error: $e');
    }
  }

  ProductDetails? getProduct(String productId) {
    for (final p in _products) {
      if (p.id == productId) return p;
    }
    return null;
  }

  /// Returns the dynamic localized price string returned by Google Play.
  /// Never hardcodes fallback prices.
  String getDynamicPrice(String productId) {
    final p = getProduct(productId);
    return p?.price ?? 'Available on Google Play';
  }

  Future<void> restorePurchases() async {
    if (!_isAvailable) return;
    await _iap.restorePurchases();
  }

  Future<void> _handlePurchaseUpdates(
    List<PurchaseDetails> purchaseDetailsList,
    BuildContext? context,
  ) async {
    for (final purchaseDetails in purchaseDetailsList) {
      if (BillingProductIds.subscriptionIds
          .contains(purchaseDetails.productID)) {
        _restoredSubscriptions[purchaseDetails.productID] = purchaseDetails;
      }

      if (purchaseDetails.status == PurchaseStatus.pending) {
        onPurchaseResult?.call(
          'Payment is pending confirmation from Google Play.',
          false,
          isPending: true,
        );
      } else if (purchaseDetails.status == PurchaseStatus.error) {
        onPurchaseResult?.call(
          purchaseDetails.error?.message ??
              'Google Play payment could not be completed.',
          false,
        );
      } else if (purchaseDetails.status == PurchaseStatus.canceled) {
        onPurchaseResult?.call('Google Play checkout was canceled.', false);
      } else if (purchaseDetails.status == PurchaseStatus.purchased ||
          purchaseDetails.status == PurchaseStatus.restored) {
        final verified = await _verifyAndDeliver(purchaseDetails, context);
        if (verified) {
          if (purchaseDetails.pendingCompletePurchase) {
            await _iap.completePurchase(purchaseDetails);
          }
          onPurchaseResult?.call(
            'Purchase verified! Your AstroZen access is now active.',
            true,
          );
        } else {
          onPurchaseResult?.call(
            'Purchase could not be verified by the server.',
            false,
          );
        }
      }
    }
  }

  Future<bool> _verifyAndDeliver(
    PurchaseDetails purchase,
    BuildContext? context,
  ) async {
    try {
      final token = purchase.verificationData.serverVerificationData;
      final isSub =
          BillingProductIds.subscriptionIds.contains(purchase.productID);

      final result = await AstrozenApiService.verifyPurchase(
        productId: purchase.productID,
        purchaseToken: token,
        isSubscription: isSub,
      );

      if (result['isValid'] == true && context != null && context.mounted) {
        final sub = context.read<SubscriptionProvider>();
        return await sub.syncFromServer();
      }
      return false;
    } catch (e) {
      debugPrint('[GooglePlayBilling] Server verification failed: $e');
      return false;
    }
  }

  /// Launches Google Play's native billing sheet for a subscription or report.
  /// Supports upgrades/downgrades when an existing subscription is active.
  Future<bool> buyProduct(
    BuildContext context, {
    required String productId,
    required bool isSubscription,
    String? activeSubscriptionProductId,
  }) async {
    if (!_isAvailable) {
      await init(context);
    }

    final product = getProduct(productId);
    if (product == null) {
      onPurchaseResult?.call(
        'Product "$productId" is not yet active in Google Play Console.',
        false,
      );
      return false;
    }

    try {
      PurchaseParam purchaseParam = PurchaseParam(productDetails: product);

      if (isSubscription &&
          Platform.isAndroid &&
          activeSubscriptionProductId != null &&
          activeSubscriptionProductId != productId &&
          _restoredSubscriptions[activeSubscriptionProductId]
              is GooglePlayPurchaseDetails) {
        final oldPurchase = _restoredSubscriptions[activeSubscriptionProductId]
            as GooglePlayPurchaseDetails;
        purchaseParam = GooglePlayPurchaseParam(
          productDetails: product,
          changeSubscriptionParam: ChangeSubscriptionParam(
            oldPurchaseDetails: oldPurchase,
          ),
        );
      }

      return await _iap.buyNonConsumable(purchaseParam: purchaseParam);
    } catch (e) {
      debugPrint('[GooglePlayBilling] Buy error: $e');
      onPurchaseResult?.call('Unable to start Google Play checkout.', false);
      return false;
    }
  }

  Future<void> openGooglePlaySubscriptions() async {
    final uri = Uri.parse(
      'https://play.google.com/store/account/subscriptions?package=com.astrozen.astrozen',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void dispose() {
    _subscription?.cancel();
  }
}
