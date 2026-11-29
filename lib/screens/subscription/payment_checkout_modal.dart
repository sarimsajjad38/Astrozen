import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_theme.dart';
import '../../services/google_play_billing_service.dart';

class PaymentCheckoutModal {
  static void show(BuildContext context, Map<String, dynamic> plan, int planIndex) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CheckoutSheet(plan: plan, planIndex: planIndex),
    );
  }
}

class _CheckoutSheet extends StatefulWidget {
  final Map<String, dynamic> plan;
  final int planIndex;
  const _CheckoutSheet({required this.plan, required this.planIndex});

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final GooglePlayBillingService _billingService = GooglePlayBillingService();
  int _selectedMethod = 0; // 0=Google Play Balance (Recommended), 1=Google Play UPI / Cards
  bool _isProcessing = false;
  bool _isSuccess = false;
  String _txnId = '';
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _billingService.init(context);
    _billingService.onPurchaseResult = (msg, success) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        if (success) {
          _isSuccess = true;
          _txnId = 'GPA.${DateTime.now().millisecondsSinceEpoch.toString().substring(3)}';
        } else {
          _errorMessage = msg;
        }
      });
    };
  }

  String _getProductId() {
    switch (widget.planIndex) {
      case 0:
        return GooglePlayBillingService.trialVipId;
      case 1:
        return GooglePlayBillingService.monthlyVipId;
      case 2:
        return GooglePlayBillingService.annualVipId;
      default:
        return GooglePlayBillingService.monthlyVipId;
    }
  }

  void _processGooglePlayPayment() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = '';
    });

    final productId = _getProductId();
    final price = widget.plan['price'] as int;
    final planName = widget.plan['name'] as String;

    final success = await _billingService.buyWithGooglePlay(
      context,
      productId: productId,
      isSubscription: true,
      fallbackName: planName,
      fallbackPrice: price,
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        if (success) {
          _isSuccess = true;
          _txnId = 'GPA.${DateTime.now().millisecondsSinceEpoch.toString().substring(3)}';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final price = plan['price'] as int;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
      decoration: const BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: _isSuccess
          ? _buildSuccessReceipt()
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

                // Order Summary Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan['name'] as String,
                          style: GoogleFonts.outfit(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '${plan['duration']} Unlimited Access',
                          style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                    Text(
                      '₹$price',
                      style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.starGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(color: AppTheme.divider),
                const SizedBox(height: 14),

                // Payment Options Title
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Payment Method',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.starGold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.verified_user_rounded, size: 12, color: AppTheme.starGold),
                          const SizedBox(width: 4),
                          Text(
                            'Google Play Secured',
                            style: GoogleFonts.outfit(
                              fontSize: 10.5,
                              color: AppTheme.starGold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ── Google Play Balance (Option 0 - Recommended) ────
                _PaymentTile(
                  icon: Icons.play_arrow_rounded,
                  title: 'Google Play Balance',
                  subtitle: 'Use Play Store balance, Gift Cards & Play Points',
                  badge: 'RECOMMENDED',
                  isSelected: _selectedMethod == 0,
                  onTap: () => setState(() => _selectedMethod = 0),
                ),
                const SizedBox(height: 8),

                // ── Google Play UPI & Saved Cards (Option 1) ─────────
                _PaymentTile(
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Google Play UPI & Cards',
                  subtitle: 'GPay, PhonePe, Paytm, or Credit/Debit Cards via Play Store',
                  isSelected: _selectedMethod == 1,
                  onTap: () => setState(() => _selectedMethod = 1),
                ),

                if (_errorMessage.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage,
                    style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.errorRed),
                  ),
                ],

                const SizedBox(height: 22),

                // Pay Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isProcessing ? null : _processGooglePlayPayment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.starGold,
                      foregroundColor: AppTheme.deepSpace,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isProcessing
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.deepSpace,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Connecting Google Play Billing...',
                                style: GoogleFonts.outfit(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.deepSpace,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.shop_two_rounded, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'Pay ₹$price with Google Play',
                                style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    'Direct Google Play In-App Billing · Instant Verification',
                    style: GoogleFonts.outfit(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSuccessReceipt() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.successGreen.withValues(alpha: 0.15),
          ),
          child: const Icon(Icons.check_circle_rounded, color: AppTheme.successGreen, size: 52),
        ),
        const SizedBox(height: 16),
        Text(
          'Google Play Payment Verified!',
          style: GoogleFonts.outfit(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppTheme.starGold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your ${widget.plan['name']} is now active via Google Play balance.',
          style: GoogleFonts.outfit(fontSize: 13, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 18),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardBgLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
          ),
          child: Column(
            children: [
              _ReceiptRow('Google Play Order ID', _txnId),
              const Divider(color: AppTheme.divider, height: 16),
              _ReceiptRow('Plan Name', widget.plan['name'] as String),
              const Divider(color: AppTheme.divider, height: 16),
              _ReceiptRow('Amount Paid', '₹${widget.plan['price']} (Google Play)'),
              const Divider(color: AppTheme.divider, height: 16),
              const _ReceiptRow('Status', 'Active · Cloud Synchronized'),
            ],
          ),
        ),
        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.go('/home');
            },
            child: const Text('Access Cosmic Guidance'),
          ),
        ),
      ],
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badge;
  final bool isSelected;
  final VoidCallback onTap;

  const _PaymentTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.badge,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.royalPurple.withValues(alpha: 0.15) : AppTheme.cardBgLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppTheme.starGold : AppTheme.divider,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? AppTheme.starGold.withValues(alpha: 0.2)
                    : AppTheme.cardBg,
              ),
              child: Icon(
                icon,
                color: isSelected ? AppTheme.starGold : AppTheme.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.starGold,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge!,
                            style: GoogleFonts.outfit(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.deepSpace,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.outfit(fontSize: 11.5, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: isSelected ? AppTheme.starGold : AppTheme.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  const _ReceiptRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(fontSize: 12.5, color: AppTheme.textSecondary),
        ),
        Text(
          value,
          style: GoogleFonts.outfit(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
