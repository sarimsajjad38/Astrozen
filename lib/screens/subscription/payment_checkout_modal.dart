import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_theme.dart';
import '../../services/google_play_billing_service.dart';

class PaymentCheckoutModal {
  static void show(
    BuildContext context, {
    required String productId,
    required String title,
    required String subtitle,
    required bool isSubscription,
    required String billingPeriod,
    required String dynamicPrice,
    String? activeSubscriptionProductId,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CheckoutSheet(
        productId: productId,
        title: title,
        subtitle: subtitle,
        isSubscription: isSubscription,
        billingPeriod: billingPeriod,
        dynamicPrice: dynamicPrice,
        activeSubscriptionProductId: activeSubscriptionProductId,
      ),
    );
  }
}

class _CheckoutSheet extends StatefulWidget {
  final String productId;
  final String title;
  final String subtitle;
  final bool isSubscription;
  final String billingPeriod;
  final String dynamicPrice;
  final String? activeSubscriptionProductId;

  const _CheckoutSheet({
    required this.productId,
    required this.title,
    required this.subtitle,
    required this.isSubscription,
    required this.billingPeriod,
    required this.dynamicPrice,
    this.activeSubscriptionProductId,
  });

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final GooglePlayBillingService _billing = GooglePlayBillingService();
  bool _isProcessing = false;
  bool _isSuccess = false;
  bool _isPending = false;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _billing.init(context);
    _billing.onPurchaseResult = (msg, success, {bool isPending = false}) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _isPending = isPending;
        _isSuccess = success;
        _statusMessage = msg;
      });
    };
  }

  Future<void> _startGooglePlayCheckout() async {
    if (_isProcessing) return;
    setState(() {
      _isProcessing = true;
      _statusMessage = '';
      _isPending = false;
    });

    final launched = await _billing.buyProduct(
      context,
      productId: widget.productId,
      isSubscription: widget.isSubscription,
      activeSubscriptionProductId: widget.activeSubscriptionProductId,
    );

    if (!launched && mounted && _isProcessing) {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
      decoration: const BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: _isSuccess
          ? _buildSuccessState()
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: GoogleFonts.outfit(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            widget.subtitle,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      widget.isSubscription ? '₹11' : widget.dynamicPrice,
                      style: GoogleFonts.outfit(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.starGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Billing Disclosure Box
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.cardBgLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.starGold.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    widget.isSubscription
                        ? '• Paid Introductory Offer: ₹11 for the first 7 days (subject to Google Play eligibility).\n'
                          '• Renewal: Automatically renews at ${widget.dynamicPrice} (${widget.billingPeriod}) after 7 days.\n'
                          '• Cancel anytime in Google Play → Subscriptions before renewal.\n'
                          '• Google Play determines eligible payment methods (including Google Play Balance when available; recurring renewals require an eligible payment method).'
                        : '• One-time purchase via Google Play (${widget.dynamicPrice}).\n'
                          '• Permanently unlocks this digital report after backend verification.\n'
                          '• Google Play Balance may be used when offered at checkout.',
                    style: GoogleFonts.outfit(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (_statusMessage.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_isPending
                              ? AppTheme.starGold
                              : AppTheme.errorRed)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isPending
                            ? AppTheme.starGold
                            : AppTheme.errorRed,
                      ),
                    ),
                    child: Text(
                      _statusMessage,
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed:
                        _isProcessing ? null : _startGooglePlayCheckout,
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.deepSpace,
                            ),
                          )
                        : const Icon(Icons.shop_rounded, size: 20),
                    label: Text(
                      _isProcessing
                          ? 'Connecting to Google Play...'
                          : 'Continue with Google Play',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.starGold,
                      foregroundColor: AppTheme.deepSpace,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSuccessState() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.verified_rounded,
          color: AppTheme.successGreen,
          size: 56,
        ),
        const SizedBox(height: 14),
        Text(
          'Verified & Unlocked',
          style: GoogleFonts.outfit(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _statusMessage.isNotEmpty
              ? _statusMessage
              : 'Your Google Play purchase has been verified by AstroZen.',
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 13,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.go('/home');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.starGold,
              foregroundColor: AppTheme.deepSpace,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              'Continue',
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
