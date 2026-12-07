import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/constants/entitlements.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/subscription_provider.dart';
import '../../services/google_play_billing_service.dart';
import '../../widgets/common/star_background.dart';
import 'payment_checkout_modal.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final GooglePlayBillingService _billing = GooglePlayBillingService();
  bool _isYearly = false;
  SubscriptionTier _selectedTier = SubscriptionTier.platinum;
  bool _isRestoring = false;

  static const List<Map<String, dynamic>> _tiers = [
    {
      'tier': SubscriptionTier.gold,
      'name': 'Gold',
      'badge': 'STARTER',
      'color': Color(0xFFFFC107),
      'features': [
        'Detailed daily & weekly horoscope',
        'Extended zodiac predictions',
        'Basic personalised astrology insights',
        '10 AI astrologer questions / day',
        'Basic Kundli access',
      ],
    },
    {
      'tier': SubscriptionTier.platinum,
      'name': 'Platinum',
      'badge': 'MOST POPULAR',
      'color': Color(0xFFE040FB),
      'features': [
        'Everything in Gold',
        'Advanced Kundli analysis',
        'Detailed planetary position analysis',
        'Career & relationship predictions',
        '30 AI astrologer questions / day',
        'Compatibility (Gun Milan) analysis',
      ],
    },
    {
      'tier': SubscriptionTier.diamond,
      'name': 'Diamond',
      'badge': 'ALL ACCESS',
      'color': Color(0xFF00E5FF),
      'features': [
        'Everything in Platinum',
        'Complete premium Kundli analysis',
        'Advanced marriage & career astrology',
        'Expanded AI astrologer access',
        'Priority AI astrologer responses',
        'Exclusive personalised astrology reports',
      ],
    },
  ];

  static const List<Map<String, dynamic>> _reports = [
    {
      'id': BillingProductIds.kundliDetailedReport,
      'title': 'Detailed Kundli Report',
      'subtitle': 'Full D1 Lagna, planetary degrees, yogas & dasha insights',
      'icon': Icons.menu_book_rounded,
      'route': '/kundli',
    },
    {
      'id': BillingProductIds.kundliCompatibilityReport,
      'title': 'Marriage Compatibility Report',
      'subtitle': '36-Guna Ashtakoot matching & relationship harmony analysis',
      'icon': Icons.favorite_rounded,
      'route': '/kundli/matching',
    },
    {
      'id': BillingProductIds.careerAstrologyReport,
      'title': 'Career Astrology Report',
      'subtitle': '10th house strength, growth windows & profession alignment',
      'icon': Icons.work_outline_rounded,
      'route': '/kundli',
    },
    {
      'id': BillingProductIds.personalisedAstrologyReport,
      'title': 'Personalised Astrology Report',
      'subtitle': 'Combined palm biometric & Vedic birth chart synthesis',
      'icon': Icons.auto_awesome_rounded,
      'route': '/palm-reading',
    },
  ];

  @override
  void initState() {
    super.initState();
    _billing.onProductsUpdated = () {
      if (mounted) setState(() {});
    };
    _billing.init(context);
  }

  Future<void> _restorePurchases() async {
    setState(() => _isRestoring = true);
    try {
      await _billing.restorePurchases();
      if (!mounted) return;
      await context.read<SubscriptionProvider>().syncFromServer();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checked Google Play for existing purchases.'),
          backgroundColor: AppTheme.successGreen,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to restore purchases right now.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  void _openSubscriptionCheckout(
    SubscriptionTier tier,
    String? activeProductId,
  ) {
    final productId =
        BillingProductIds.subscriptionIdFor(tier, yearly: _isYearly);
    final dynamicPrice = _billing.getDynamicPrice(productId);
    PaymentCheckoutModal.show(
      context,
      productId: productId,
      title: 'AstroZen ${TierEntitlements.displayName(tier)}',
      subtitle: _isYearly ? 'Yearly Auto-Renewing Plan' : 'Monthly Auto-Renewing Plan',
      isSubscription: true,
      billingPeriod: _isYearly ? 'Yearly' : 'Monthly',
      dynamicPrice: dynamicPrice,
      activeSubscriptionProductId: activeProductId,
    );
  }

  void _openReportCheckout(Map<String, dynamic> report) {
    final productId = report['id'] as String;
    final dynamicPrice = _billing.getDynamicPrice(productId);
    PaymentCheckoutModal.show(
      context,
      productId: productId,
      title: report['title'] as String,
      subtitle: 'One-Time Permanent Report Unlock',
      isSubscription: false,
      billingPeriod: 'One-Time',
      dynamicPrice: dynamicPrice,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sub = context.watch<SubscriptionProvider>();

    return Scaffold(
      body: Stack(
        children: [
          const StarBackground(),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  backgroundColor: Colors.transparent,
                  leading: GestureDetector(
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/home');
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.cardBg.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        size: 16,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  expandedHeight: 155,
                  flexibleSpace: FlexibleSpaceBar(
                    background: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 28),
                        const Icon(
                          Icons.workspace_premium_rounded,
                          size: 38,
                          color: AppTheme.starGold,
                        ),
                        const SizedBox(height: 8),
                        ShaderMask(
                          shaderCallback: (b) =>
                              AppTheme.goldGradient.createShader(b),
                          child: Text(
                            'AstroZen Premium',
                            style: GoogleFonts.outfit(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Text(
                          'Gold · Platinum · Diamond · ₹11 for 7-day intro offer',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // ── Current Subscription Management Card ─────────────
                      _buildManagementCard(sub),
                      const SizedBox(height: 20),

                      // ── Monthly / Yearly Billing Toggle ──────────────────
                      _buildBillingToggle(),
                      const SizedBox(height: 14),

                      // ── ₹11 Intro Offer Banner ───────────────────────────
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.starGold.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.starGold.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.local_offer_rounded,
                              color: AppTheme.starGold,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Introductory Offer: ₹11 for first 7 days (subject to Google Play eligibility), then auto-renews at regular plan price.',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  color: AppTheme.textPrimary,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // ── Gold, Platinum, Diamond Plan Cards ───────────────
                      ..._tiers.map((tierData) => _buildTierCard(tierData, sub)),

                      const SizedBox(height: 12),

                      // ── Individual Paid Astrology Reports ────────────────
                      Text(
                        'Individual Astrology Reports',
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'One-time purchase via Google Play · No subscription required',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._reports.map((report) => _buildReportCard(report, sub)),

                      const SizedBox(height: 16),

                      // ── Restore Purchases & Play Subscriptions ───────────
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isRestoring ? null : _restorePurchases,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.starGold,
                                side: BorderSide(
                                  color: AppTheme.starGold.withValues(alpha: 0.4),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: Text(
                                _isRestoring
                                    ? 'Restoring...'
                                    : 'Restore Purchases',
                                style: GoogleFonts.outfit(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _billing.openGooglePlaySubscriptions(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.textPrimary,
                                side: const BorderSide(color: AppTheme.divider),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: Text(
                                'Manage in Play Store',
                                style: GoogleFonts.outfit(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // ── Terms & Cancellation Info ────────────────────────
                      Text(
                        'Subscriptions auto-renew via Google Play unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in Google Play → Subscriptions. Google Play determines eligible payment methods at checkout (including Google Play Balance when available).',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManagementCard(SubscriptionProvider sub) {
    final isFree = !sub.isSubscribed;
    final expiryText = sub.expiryDate != null
        ? '${sub.expiryDate!.day}/${sub.expiryDate!.month}/${sub.expiryDate!.year}'
        : '—';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isFree
              ? AppTheme.divider
              : AppTheme.starGold.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Current Plan: ${sub.currentPlan}',
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isFree
                      ? AppTheme.cardBgLight
                      : AppTheme.successGreen.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  sub.subscriptionStatus == 'none'
                      ? 'FREE TIER'
                      : sub.subscriptionStatus.toUpperCase(),
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isFree ? AppTheme.textMuted : AppTheme.successGreen,
                  ),
                ),
              ),
            ],
          ),
          if (!isFree) ...[
            const SizedBox(height: 8),
            Text(
              'Billing: ${sub.billingPeriod ?? 'Monthly'} · ${sub.autoRenew ? 'Next renewal' : 'Valid until'}: $expiryText',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            if (sub.subscriptionStatus == 'canceled')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Auto-renewal is off; your access remains active until $expiryText.',
                  style: GoogleFonts.outfit(
                    fontSize: 11.5,
                    color: AppTheme.starGold,
                  ),
                ),
              ),
          ] else ...[
            const SizedBox(height: 6),
            Text(
              'Free plan includes Daily Horoscope, Basic Kundli & 2 AI questions/day.',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBillingToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isYearly = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !_isYearly ? AppTheme.starGold : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Monthly',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: !_isYearly ? AppTheme.deepSpace : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isYearly = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _isYearly ? AppTheme.starGold : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Yearly (Save More)',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _isYearly ? AppTheme.deepSpace : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTierCard(
    Map<String, dynamic> tierData,
    SubscriptionProvider sub,
  ) {
    final tier = tierData['tier'] as SubscriptionTier;
    final name = tierData['name'] as String;
    final badge = tierData['badge'] as String;
    final accent = tierData['color'] as Color;
    final features = tierData['features'] as List<String>;

    final productId =
        BillingProductIds.subscriptionIdFor(tier, yearly: _isYearly);
    final dynamicPrice = _billing.getDynamicPrice(productId);
    final isSelected = _selectedTier == tier;
    final isCurrent = sub.isSubscribed && sub.tier == tier;

    return GestureDetector(
      onTap: () => setState(() => _selectedTier = tier),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? accent : AppTheme.divider,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badge,
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹11 / 7 days',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.starGold,
                      ),
                    ),
                    Text(
                      'then $dynamicPrice / ${_isYearly ? 'yr' : 'mo'}',
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...features.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: accent, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        f,
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: isCurrent && sub.activeProductId == productId
                    ? null
                    : () => _openSubscriptionCheckout(tier, sub.activeProductId),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: AppTheme.deepSpace,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  isCurrent && sub.activeProductId == productId
                      ? 'Current Active Plan'
                      : sub.isSubscribed
                          ? (tier.index > sub.tier.index
                              ? 'Upgrade to $name'
                              : 'Switch to $name')
                          : 'Start $name · ₹11 for 7 Days',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard(
    Map<String, dynamic> report,
    SubscriptionProvider sub,
  ) {
    final productId = report['id'] as String;
    final owned = sub.ownsReport(productId);
    final price = _billing.getDynamicPrice(productId);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: owned
              ? AppTheme.successGreen.withValues(alpha: 0.4)
              : AppTheme.divider,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.royalPurple.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              report['icon'] as IconData,
              color: AppTheme.starGold,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report['title'] as String,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  report['subtitle'] as String,
                  style: GoogleFonts.outfit(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: owned
                ? () => context.push(report['route'] as String)
                : () => _openReportCheckout(report),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  owned ? AppTheme.successGreen : AppTheme.starGold,
              foregroundColor: AppTheme.deepSpace,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              owned ? 'Open' : price,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
