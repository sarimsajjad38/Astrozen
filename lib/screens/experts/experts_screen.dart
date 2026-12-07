import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/subscription_provider.dart';
import '../../services/astrozen_api_service.dart';
import '../../widgets/common/star_background.dart';

class ExpertsScreen extends StatefulWidget {
  final bool isTab;
  const ExpertsScreen({super.key, this.isTab = false});

  @override
  State<ExpertsScreen> createState() => _ExpertsScreenState();
}

class _ExpertsScreenState extends State<ExpertsScreen> {
  bool _isLoading = false;
  bool _backendLocked = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _verifiedPandits = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVerifiedPandits();
    });
  }

  Future<void> _loadVerifiedPandits() async {
    final sub = context.read<SubscriptionProvider>();
    if (!sub.isSubscribed) {
      setState(() {
        _backendLocked = true;
        _verifiedPandits = [];
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _backendLocked = false;
    });

    try {
      final list = await AstrozenApiService.getVerifiedPandits();
      if (!mounted) return;
      setState(() {
        _verifiedPandits = list;
        _isLoading = false;
      });
    } on PremiumRequiredException {
      if (!mounted) return;
      setState(() {
        _backendLocked = true;
        _verifiedPandits = [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = context.watch<SubscriptionProvider>();
    final isLocked = !sub.isSubscribed || _backendLocked;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          if (!widget.isTab) const StarBackground(),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
                      if (!widget.isTab) ...[
                        GestureDetector(
                          onTap: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/home');
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBgLight,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new,
                              size: 16,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          'Verified Pandits',
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => context.push('/experts/chat/ai-vedic'),
                        icon: const Icon(
                          Icons.auto_awesome_rounded,
                          color: AppTheme.starGold,
                          size: 16,
                        ),
                        label: Text(
                          'AI Guide',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.starGold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                Expanded(
                  child: isLocked
                      ? _buildPremiumLockScreen(context)
                      : _isLoading
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: AppTheme.starGold,
                              ),
                            )
                          : _errorMessage != null
                              ? _buildErrorState()
                              : _verifiedPandits.isEmpty
                                  ? _buildEmptyState()
                                  : _buildPanditsList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumLockScreen(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppTheme.starGold.withValues(alpha: 0.45),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.royalPurple.withValues(alpha: 0.28),
                blurRadius: 28,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.starGold.withValues(alpha: 0.14),
                  border: Border.all(
                    color: AppTheme.starGold.withValues(alpha: 0.5),
                  ),
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  size: 40,
                  color: AppTheme.starGold,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Unlock Verified Pandit Consultations',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Connect with verified astrology experts through personalised consultations.\n\nSubscribe to Gold, Platinum or Diamond to access this premium feature.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13.5,
                  color: AppTheme.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => context.push('/subscribe'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.starGold,
                    foregroundColor: AppTheme.deepSpace,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    'Explore Premium Plans',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 42,
              color: AppTheme.errorRed,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Unable to load verified Pandits.',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadVerifiedPandits,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.starGold,
                foregroundColor: AppTheme.deepSpace,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.divider),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 42,
                color: AppTheme.starGold,
              ),
              const SizedBox(height: 12),
              Text(
                'No Verified Pandits Available Yet',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Only backend-verified Pandits are shown here. Check back soon or use the AI Astrologer Guide in the meantime.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  color: AppTheme.textMuted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _loadVerifiedPandits,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.starGold,
                  side: BorderSide(
                    color: AppTheme.starGold.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text('Refresh Directory'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPanditsList() {
    return RefreshIndicator(
      onRefresh: _loadVerifiedPandits,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        itemCount: _verifiedPandits.length,
        itemBuilder: (context, index) {
          final pandit = _verifiedPandits[index];
          final isVerified = pandit['isVerified'] == true;
          final isAvailable = pandit['isAvailable'] == true;
          final languages = (pandit['languages'] is List)
              ? (pandit['languages'] as List).join(', ')
              : '';
          final exp = pandit['experienceYears'] ?? 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor:
                          AppTheme.royalPurple.withValues(alpha: 0.3),
                      backgroundImage: pandit['avatarUrl'] != null
                          ? NetworkImage(pandit['avatarUrl'].toString())
                          : null,
                      child: pandit['avatarUrl'] == null
                          ? const Icon(
                              Icons.person_outline,
                              color: AppTheme.starGold,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  (pandit['name'] ?? '').toString(),
                                  style: GoogleFonts.outfit(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              if (isVerified) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 16,
                                  color: AppTheme.successGreen,
                                ),
                              ],
                            ],
                          ),
                          Text(
                            (pandit['specialisation'] ?? '').toString(),
                            style: GoogleFonts.outfit(
                              fontSize: 12.5,
                              color: AppTheme.starGold,
                            ),
                          ),
                          Text(
                            '$exp yrs exp · $languages',
                            style: GoogleFonts.outfit(
                              fontSize: 11.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (isAvailable
                                ? AppTheme.successGreen
                                : AppTheme.textMuted)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isAvailable ? 'Available' : 'Offline',
                        style: GoogleFonts.outfit(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isAvailable
                              ? AppTheme.successGreen
                              : AppTheme.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  (pandit['bio'] ?? '').toString(),
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
