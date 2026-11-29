import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/ai_voice_consultation_service.dart';
import '../../widgets/common/star_background.dart';

class ExpertCallScreen extends StatefulWidget {
  final String expertId;
  const ExpertCallScreen({super.key, required this.expertId});

  @override
  State<ExpertCallScreen> createState() => _ExpertCallScreenState();
}

class _ExpertCallScreenState extends State<ExpertCallScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  final AiVoiceConsultationService _voiceService = AiVoiceConsultationService();
  final TextEditingController _questionController = TextEditingController();

  Timer? _callTimer;
  int _secondsElapsed = 0;
  bool _isConnected = false;
  bool _isConsulting = false;
  String _currentSubtitle = '';
  double _audioAmplitude = 0.1;

  late Map<String, dynamic> _expert;

  static const List<Map<String, dynamic>> _experts = [
    {
      'id': '1',
      'name': 'Pt. Rajesh Sharma',
      'spec': 'Vedic Astrology',
      'price': 15,
      'icon': Icons.psychology_outlined,
    },
    {
      'id': '2',
      'name': 'Meera Devi Joshi',
      'spec': 'Tarot & Numerology',
      'price': 10,
      'icon': Icons.auto_stories_outlined,
    },
    {
      'id': '3',
      'name': 'Acharya Suresh Kumar',
      'spec': 'Palm Reading & KP',
      'price': 20,
      'icon': Icons.pan_tool_alt_outlined,
    },
    {
      'id': '4',
      'name': 'Dr. Priya Nair',
      'spec': 'Vastu Shastra',
      'price': 25,
      'icon': Icons.villa_outlined,
    },
    {
      'id': '5',
      'name': 'Pt. Arvind Tiwari',
      'spec': 'Lal Kitab & Nadi',
      'price': 12,
      'icon': Icons.self_improvement_outlined,
    },
  ];

  static const List<String> _quickTopics = [
    '💼 Career & Promotion kab hoga?',
    '💍 Vivah yog aur partner compatibility',
    '💰 Dhan labh aur business vriddhi',
    '🪐 Rahu / Shani Mahadasha ke upay',
    '✨ Aaj ka shubh muhurat aur choghadiya',
  ];

  @override
  void initState() {
    super.initState();
    _expert = _experts.firstWhere(
      (e) => e['id'] == widget.expertId,
      orElse: () => _experts[0],
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _initVoiceAndConnect();
  }

  Future<void> _initVoiceAndConnect() async {
    _voiceService.onTranscriptUpdated = (text) {
      if (mounted) setState(() => _currentSubtitle = text);
    };

    _voiceService.onAudioAmplitude = (amp) {
      if (mounted) setState(() => _audioAmplitude = amp);
    };

    await _voiceService.initForExpert(
      expertId: _expert['id'] as String,
      expertName: _expert['name'] as String,
      expertSpec: _expert['spec'] as String,
    );

    // Realistic cosmic line connection
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;

    setState(() => _isConnected = true);
    _startBillingTimer();

    // Trigger spoken greeting
    final auth = context.read<AuthProvider>();
    await _voiceService.playAstrologerGreeting(
      expertId: _expert['id'] as String,
      expertName: _expert['name'] as String,
      expertSpec: _expert['spec'] as String,
      userName: auth.userName ?? 'Cosmic Seeker',
      zodiacSign: auth.userZodiac,
    );
  }

  void _startBillingTimer() {
    _callTimer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (!mounted) return;
      setState(() => _secondsElapsed++);

      // Every 60 seconds, deduct 1 wallet minute
      if (_secondsElapsed > 0 && _secondsElapsed % 60 == 0) {
        final auth = context.read<AuthProvider>();
        if (auth.walletMinutes <= 1) {
          // Low or zero balance warning
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Aapka consultation balance samapt hone wala hai.'),
              backgroundColor: AppTheme.errorRed,
              duration: Duration(seconds: 4),
            ),
          );
        }
        await auth.deductWalletMinutes(1);
      }
    });
  }

  Future<void> _askAstrologer(String question) async {
    if (question.trim().isEmpty || _isConsulting) return;
    setState(() {
      _isConsulting = true;
      _currentSubtitle = 'Astrologer graha sthiti vishleshan kar rahe hain...';
    });

    _questionController.clear();
    FocusScope.of(context).unfocus();

    try {
      await _voiceService.askQuestion(
        expertName: _expert['name'] as String,
        expertSpec: _expert['spec'] as String,
        question: question,
      );
    } finally {
      if (mounted) {
        setState(() => _isConsulting = false);
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _callTimer?.cancel();
    _voiceService.dispose();
    _questionController.dispose();
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final m = (seconds / 60).floor().toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _endCall() {
    _callTimer?.cancel();
    _voiceService.stop();

    final minutes = (_secondsElapsed / 60).ceil().clamp(1, 999);
    final cost = minutes * (_expert['price'] as int);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.stars_rounded, color: AppTheme.starGold, size: 24),
            const SizedBox(width: 8),
            Text(
              'Consultation Summary',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.starGold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Astrologer: ${_expert['name']}',
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Duration: ${_formatDuration(_secondsElapsed)} ($minutes min billed)',
              style: GoogleFonts.outfit(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Consultation Fee: ₹$cost (${_expert['price']}/min)',
              style: GoogleFonts.outfit(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.cardBgLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.starGold.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppTheme.successGreen,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI voice transcript, remedies & shlokas saved to your profile history.',
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.starGold),
            onPressed: () {
              Navigator.pop(ctx);
              context.pop();
            },
            child: Text(
              'Done',
              style: GoogleFonts.outfit(
                color: AppTheme.deepSpace,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          const StarBackground(),
          SafeArea(
            child: Column(
              children: [
                // ── Top Header Info ──────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.cardBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _isConnected
                                ? AppTheme.successGreen.withValues(alpha: 0.5)
                                : AppTheme.starGold.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isConnected ? Icons.circle : Icons.wifi_protected_setup_rounded,
                              size: 10,
                              color: _isConnected ? AppTheme.successGreen : AppTheme.starGold,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isConnected
                                  ? (_voiceService.isSpeaking ? 'Speaking...' : 'Listening...')
                                  : 'Connecting line...',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.divider),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.account_balance_wallet_outlined,
                                    size: 13, color: AppTheme.starGold),
                                const SizedBox(width: 4),
                                Text(
                                  '${auth.walletMinutes} mins',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.5,
                                    color: AppTheme.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppTheme.starGold.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              '₹${_expert['price']}/min',
                              style: GoogleFonts.outfit(
                                fontSize: 11.5,
                                color: AppTheme.starGold,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Middle Scrollable Content (Avatar, Subtitles, Chips)
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),
                        // Astrologer Avatar with Dynamic Pulsing Aura
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, child) {
                            final dynamicAmp = _voiceService.isSpeaking
                                ? _audioAmplitude
                                : _pulseController.value;
                            return Container(
                              width: 124,
                              height: 124,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppTheme.royalPurple.withValues(alpha: 0.25),
                                border: Border.all(
                                  color: AppTheme.starGold.withValues(
                                    alpha: 0.4 + 0.4 * dynamicAmp,
                                  ),
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.royalPurple.withValues(
                                      alpha: 0.5 * dynamicAmp,
                                    ),
                                    blurRadius: 35,
                                    spreadRadius: 6,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Icon(
                                  _expert['icon'] as IconData,
                                  size: 56,
                                  color: AppTheme.starGold,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 14),

                        // Astrologer Name & Specialization
                        Text(
                          _expert['name'] as String,
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _expert['spec'] as String,
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            color: AppTheme.starGold,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Timer Display
                        Text(
                          _isConnected
                              ? _formatDuration(_secondsElapsed)
                              : 'Calling Astrologer...',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2,
                            color: _isConnected
                                ? AppTheme.successGreen
                                : AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ── Real Dynamic Audio Waveform ───────────────
                        if (_isConnected)
                          Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(18, (index) {
                                double h = 8.0;
                                if (_voiceService.isSpeaking) {
                                  h = 8.0 + 26.0 * ((_audioAmplitude * (index * 7 + 3)) % 1.0);
                                } else {
                                  h = 6.0 + 10.0 * ((_pulseController.value * (index + 1)) % 1.0);
                                }
                                return Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  width: 3.5,
                                  height: h,
                                  decoration: BoxDecoration(
                                    color: _voiceService.isSpeaking
                                        ? AppTheme.starGold
                                        : AppTheme.textMuted.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                );
                              }),
                            ),
                          ),
                        const SizedBox(height: 12),

                        // ── Live Astrologer Spoken Transcript Card ───
                        if (_currentSubtitle.isNotEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBg.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppTheme.starGold.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _voiceService.isSpeaking
                                          ? Icons.volume_up_rounded
                                          : Icons.auto_awesome_rounded,
                                      size: 14,
                                      color: AppTheme.starGold,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Live Astrologer Voice Guidance',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.starGold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _currentSubtitle,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12.5,
                                    height: 1.45,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 14),

                        // ── Quick Consultation Query Chips ───────────
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Tap to ask astrologer:',
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _quickTopics.map((topic) {
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _isConsulting ? null : () => _askAstrologer(topic),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.cardBgLight,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppTheme.divider,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  topic,
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.5,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Interactive In-Call Question Input ────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.cardBg,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppTheme.starGold.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _questionController,
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              color: AppTheme.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Type question for astrologer...',
                              hintStyle: GoogleFonts.outfit(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            onSubmitted: (val) => _askAstrologer(val),
                          ),
                        ),
                        IconButton(
                          icon: _isConsulting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.starGold,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: AppTheme.starGold,
                                  size: 20,
                                ),
                          onPressed: _isConsulting
                              ? null
                              : () => _askAstrologer(_questionController.text),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Bottom Call Controls (Mute, End, Speaker) ─────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Mute
                      _CallControlButton(
                        icon: _voiceService.isMuted
                            ? Icons.mic_off_rounded
                            : Icons.mic_rounded,
                        label: _voiceService.isMuted ? 'Unmute' : 'Mute',
                        isActive: _voiceService.isMuted,
                        onTap: () {
                          setState(() => _voiceService.toggleMute());
                        },
                      ),
                      // End Call Button
                      GestureDetector(
                        onTap: _endCall,
                        child: Container(
                          width: 66,
                          height: 66,
                          decoration: const BoxDecoration(
                            color: AppTheme.errorRed,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.errorRed,
                                blurRadius: 18,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.call_end_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                      // Speaker
                      _CallControlButton(
                        icon: _voiceService.isSpeaker
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        label: 'Speaker',
                        isActive: _voiceService.isSpeaker,
                        onTap: () {
                          setState(() => _voiceService.toggleSpeaker());
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CallControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _CallControlButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? AppTheme.starGold : AppTheme.cardBg,
              border: Border.all(color: AppTheme.divider),
            ),
            child: Icon(
              icon,
              color: isActive ? AppTheme.deepSpace : AppTheme.textPrimary,
              size: 22,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}
