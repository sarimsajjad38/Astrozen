import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/common/star_background.dart';

class KundliResultScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  const KundliResultScreen({super.key, required this.data});

  @override
  State<KundliResultScreen> createState() => _KundliResultScreenState();
}

class _KundliResultScreenState extends State<KundliResultScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _tabs = ['Chart', 'Planets', 'Yogas', 'Predictions', 'Remedies'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return Scaffold(
      body: Stack(
        children: [
          const StarBackground(),
          SafeArea(
            child: Column(
              children: [
                // ── Top Bar ──────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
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
                          child: const Icon(Icons.arrow_back_ios_new, size: 16, color: AppTheme.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d['name'] as String? ?? 'Vedic Chart',
                              style: GoogleFonts.outfit(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              'Born: ${d['dob']} · ${d['place']}',
                              style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.share_outlined, color: AppTheme.starGold),
                        onPressed: () {
                          Share.share(
                            '🌟 AstroZen Vedic Kundli for ${d['name'] ?? 'Cosmic Seeker'}:\n'
                            '• Lagna (Ascendant): ${d['lagna'] ?? '—'}\n'
                            '• Rashi (Moon Sign): ${d['rashi'] ?? d['moonSign'] ?? '—'}\n'
                            '• Nakshatra: ${d['nakshatra'] ?? '—'}\n\n'
                            'Calculate your Kundli & Ashtakoot Milan on AstroZen AI App!',
                            subject: 'AstroZen Kundli Birth Chart',
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // ── Overview Pills ───────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _Pill('Lagna', (d['lagna'] ?? '—').toString(), AppTheme.royalPurple),
                        const SizedBox(width: 8),
                        _Pill('Moon Sign', (d['moonSign'] ?? d['rashi'] ?? '—').toString(), AppTheme.celestialTeal),
                        const SizedBox(width: 8),
                        _Pill('Nakshatra', (d['nakshatra'] ?? '—').toString(), AppTheme.roseGold),
                        const SizedBox(width: 8),
                        _Pill('Dasha', _extractDasha(d['currentDasha'] ?? d['currentDashaStr']), AppTheme.successGreen),
                      ],
                    ),
                  ),
                ),

                // ── Tabs ─────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicator: const UnderlineTabIndicator(
                      borderSide: BorderSide(color: AppTheme.starGold, width: 2),
                    ),
                    labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 14),
                    unselectedLabelStyle: GoogleFonts.outfit(fontSize: 14),
                    labelColor: AppTheme.starGold,
                    unselectedLabelColor: AppTheme.textMuted,
                    dividerColor: AppTheme.divider,
                    tabs: _tabs.map((t) => Tab(text: t)).toList(),
                  ),
                ),

                // ── Tab Views ────────────────────────────────────
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _ChartView(data: d),
                      _PlanetsView(data: d),
                      _YogasView(data: d),
                      _PredictionsView(data: d),
                      _RemediesView(data: d),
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

String _extractDasha(dynamic dasha) {
  if (dasha == null) return '—';
  if (dasha is String) return dasha;
  if (dasha is Map) {
    final maha = dasha['mahadasha'] ?? dasha['currentMahadasha'] ?? '';
    final antar = dasha['antardasha'] ?? dasha['currentAntardasha'] ?? '';
    if (maha.toString().isNotEmpty && antar.toString().isNotEmpty) {
      return '${maha.toString().replaceAll("Mahadasha", "").trim()} / ${antar.toString().replaceAll("Antardasha", "").trim()}';
    }
    if (maha.toString().isNotEmpty) return maha.toString();
    return dasha.values.first?.toString() ?? '—';
  }
  return dasha.toString();
}

class _ChartView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _ChartView({required this.data});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.goldBorderCard,
            child: AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(
                painter: _NorthIndianChartPainter(data),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _StatBadge('Ascendant', (data['lagna'] ?? '—').toString(), Icons.wb_sunny_rounded),
              _StatBadge('Moon Sign', (data['moonSign'] ?? data['rashi'] ?? '—').toString(), Icons.nightlight_round),
              _StatBadge('Sun Sign', (data['sunSign'] ?? '—').toString(), Icons.flare_rounded),
            ],
          ),
        ],
      ),
    );
  }
}

class _NorthIndianChartPainter extends CustomPainter {
  final Map<String, dynamic> data;
  _NorthIndianChartPainter(this.data);

  static int _getZodiacNumber(String? signName) {
    if (signName == null || signName.isEmpty) return 1;
    final s = signName.toLowerCase().trim();
    if (s.contains('ari') || s.contains('mesh')) return 1;
    if (s.contains('tau') || s.contains('vrishabh')) return 2;
    if (s.contains('gem') || s.contains('mithun')) return 3;
    if (s.contains('can') || s.contains('kark')) return 4;
    if (s.contains('leo') || s.contains('simh')) return 5;
    if (s.contains('vir') || s.contains('kanya')) return 6;
    if (s.contains('lib') || s.contains('tula')) return 7;
    if (s.contains('sco') || s.contains('vrishchik')) return 8;
    if (s.contains('sag') || s.contains('dhanu')) return 9;
    if (s.contains('cap') || s.contains('makar')) return 10;
    if (s.contains('aqu') || s.contains('kumbh')) return 11;
    if (s.contains('pis') || s.contains('meen')) return 12;
    return 1;
  }

  static String _getPlanetShortCode(String name) {
    final n = name.toLowerCase().trim();
    if (n.contains('sun') || n.contains('surya')) return 'Su';
    if (n.contains('moon') || n.contains('chandra')) return 'Mo';
    if (n.contains('mars') || n.contains('mangal')) return 'Ma';
    if (n.contains('mercury') || n.contains('budha')) return 'Me';
    if (n.contains('jupiter') || n.contains('guru') || n.contains('brihaspati')) return 'Ju';
    if (n.contains('venus') || n.contains('shukra')) return 'Ve';
    if (n.contains('saturn') || n.contains('shani')) return 'Sa';
    if (n.contains('rahu')) return 'Ra';
    if (n.contains('ketu')) return 'Ke';
    if (n.contains('asc') || n.contains('lagna')) return 'Asc';
    return name.length >= 2 ? name.substring(0, 2) : name;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // ── Outer and Inner Borders ──────────────────────────────────
    final outerBorderPaint = Paint()
      ..color = AppTheme.starGold
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final innerBorderPaint = Paint()
      ..color = AppTheme.starGold.withValues(alpha: 0.35)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final linePaint = Paint()
      ..color = AppTheme.starGold.withValues(alpha: 0.85)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    // Outer boundary
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), outerBorderPaint);
    canvas.drawRect(Rect.fromLTWH(4, 4, w - 8, h - 8), innerBorderPaint);

    // Diagonals
    canvas.drawLine(const Offset(4, 4), Offset(w - 4, h - 4), linePaint);
    canvas.drawLine(Offset(4, h - 4), Offset(w - 4, 4), linePaint);

    // Diamond (connecting midpoints of the four edges)
    final diamondPath = Path()
      ..moveTo(w / 2, 4)
      ..lineTo(w - 4, h / 2)
      ..lineTo(w / 2, h - 4)
      ..lineTo(4, h / 2)
      ..close();
    canvas.drawPath(diamondPath, linePaint);

    // ── Extract Planets per House ────────────────────────────────
    final Map<int, List<String>> planetsInHouse = {
      for (int i = 1; i <= 12; i++) i: <String>[],
    };

    final rawPlanets = data['planetPositions'] ?? data['planets'] ?? [];
    if (rawPlanets is List) {
      for (final p in rawPlanets) {
        if (p is Map) {
          final house = int.tryParse(p['house']?.toString() ?? '') ?? 1;
          final name = (p['planet'] ?? p['name'] ?? '').toString();
          if (name.isNotEmpty && house >= 1 && house <= 12) {
            final isRetro = p['isRetrograde'] == true || p['status'] == 'Retrograde';
            final code = _getPlanetShortCode(name) + (isRetro ? '(R)' : '');
            planetsInHouse[house]!.add(code);
          }
        }
      }
    }

    // Always place Lagna (Asc) in House 1
    planetsInHouse[1]!.insert(0, 'Asc');

    // ── Calculate Rashi Numbers for Each House ───────────────────
    final int lagnaNum = _getZodiacNumber((data['lagna'] ?? data['rashi'] ?? '').toString());
    int getSignForHouse(int house) => ((lagnaNum - 1 + (house - 1)) % 12) + 1;

    // Coordinate positions for all 12 Houses
    final List<Map<String, Offset>> houseLayout = [
      // House 1 (Top Center Diamond)
      {'num': Offset(w * 0.50, h * 0.36), 'planets': Offset(w * 0.50, h * 0.18)},
      // House 2 (Top Left Triangle)
      {'num': Offset(w * 0.35, h * 0.17), 'planets': Offset(w * 0.20, h * 0.10)},
      // House 3 (Upper Left Side Triangle)
      {'num': Offset(w * 0.17, h * 0.35), 'planets': Offset(w * 0.10, h * 0.20)},
      // House 4 (Left Center Diamond)
      {'num': Offset(w * 0.36, h * 0.50), 'planets': Offset(w * 0.20, h * 0.50)},
      // House 5 (Lower Left Side Triangle)
      {'num': Offset(w * 0.17, h * 0.65), 'planets': Offset(w * 0.10, h * 0.80)},
      // House 6 (Bottom Left Triangle)
      {'num': Offset(w * 0.35, h * 0.83), 'planets': Offset(w * 0.20, h * 0.90)},
      // House 7 (Bottom Center Diamond)
      {'num': Offset(w * 0.50, h * 0.64), 'planets': Offset(w * 0.50, h * 0.80)},
      // House 8 (Bottom Right Triangle)
      {'num': Offset(w * 0.65, h * 0.83), 'planets': Offset(w * 0.80, h * 0.90)},
      // House 9 (Lower Right Side Triangle)
      {'num': Offset(w * 0.83, h * 0.65), 'planets': Offset(w * 0.90, h * 0.80)},
      // House 10 (Right Center Diamond)
      {'num': Offset(w * 0.64, h * 0.50), 'planets': Offset(w * 0.80, h * 0.50)},
      // House 11 (Upper Right Side Triangle)
      {'num': Offset(w * 0.83, h * 0.35), 'planets': Offset(w * 0.90, h * 0.20)},
      // House 12 (Top Right Triangle)
      {'num': Offset(w * 0.65, h * 0.17), 'planets': Offset(w * 0.80, h * 0.10)},
    ];

    // ── Paint Each House ─────────────────────────────────────────
    for (int i = 0; i < 12; i++) {
      final houseNum = i + 1;
      final signNum = getSignForHouse(houseNum);
      final layout = houseLayout[i];

      // Draw Rashi Number
      _drawCenteredText(
        canvas: canvas,
        text: signNum.toString(),
        center: layout['num']!,
        style: GoogleFonts.outfit(
          color: AppTheme.starGold,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      );

      // Draw Planets
      final planets = planetsInHouse[houseNum]!;
      if (planets.isNotEmpty) {
        _drawPlanetsInHouse(
          canvas: canvas,
          planets: planets,
          center: layout['planets']!,
        );
      }
    }
  }

  void _drawPlanetsInHouse({
    required Canvas canvas,
    required List<String> planets,
    required Offset center,
  }) {
    if (planets.isEmpty) return;

    if (planets.length <= 2) {
      final text = planets.join('  ');
      _drawCenteredText(
        canvas: canvas,
        text: text,
        center: center,
        style: GoogleFonts.outfit(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      );
    } else {
      // Split into two stacked lines if 3 or more planets in the same house
      final half = (planets.length / 2).ceil();
      final line1 = planets.sublist(0, half).join(' ');
      final line2 = planets.sublist(half).join(' ');

      _drawCenteredText(
        canvas: canvas,
        text: line1,
        center: Offset(center.dx, center.dy - 6),
        style: GoogleFonts.outfit(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      );
      _drawCenteredText(
        canvas: canvas,
        text: line2,
        center: Offset(center.dx, center.dy + 6),
        style: GoogleFonts.outfit(
          color: AppTheme.starGold,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      );
    }
  }

  void _drawCenteredText({
    required Canvas canvas,
    required String text,
    required Offset center,
    required TextStyle style,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    );
    tp.layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _PlanetsView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _PlanetsView({required this.data});

  @override
  Widget build(BuildContext context) {
    final rawPlanets = data['planetPositions'] ?? data['planets'] ?? [];
    final List<dynamic> planets = rawPlanets is List ? rawPlanets : [];
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: planets.length,
      itemBuilder: (context, i) {
        final p = planets[i] is Map ? (planets[i] as Map) : {};
        final planetName = (p['planet'] ?? p['name'] ?? 'Planet').toString();
        final signName = (p['sign'] ?? 'Aries').toString();
        final houseNum = (p['house'] ?? 1).toString();
        final degreeStr = (p['degree'] ??
            '${(p['degreeInSign'] ?? p['longitude'] ?? 0.0) is num ? (p['degreeInSign'] ?? p['longitude'] ?? 0.0).toStringAsFixed(1) : 0}°').toString();
        final isRetro = p['isRetrograde'] == true;
        final statusStr = (p['status'] ?? (isRetro ? 'Retrograde' : 'Direct')).toString();
        final prefix = planetName.length >= 2 ? planetName.substring(0, 2) : planetName;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: AppTheme.glassCard,
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.royalPurple.withValues(alpha: 0.25),
                ),
                child: Center(
                  child: Text(
                    prefix,
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.starGold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planetName,
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '$signName · House $houseNum',
                      style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    degreeStr,
                    style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                  ),
                  Text(
                    statusStr,
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      color: statusStr == 'Exalted' || statusStr == 'Own Sign'
                          ? AppTheme.successGreen
                          : AppTheme.starGold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _YogasView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _YogasView({required this.data});

  @override
  Widget build(BuildContext context) {
    final rawYogas = data['yogas'] ?? [];
    final List<dynamic> yogas = rawYogas is List ? rawYogas : [];
    if (yogas.isEmpty) {
      return Center(
        child: Text(
          'No malefic yogas detected. Favorable cosmic alignment.',
          style: GoogleFonts.outfit(color: AppTheme.textMuted),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: yogas.length,
      itemBuilder: (context, i) {
        final y = yogas[i] is Map ? (yogas[i] as Map) : {};
        final yogaName = (y['name'] ?? 'Auspicious Yoga').toString();
        final strengthStr = (y['strength'] ?? 'Benefic').toString();
        final descStr = (y['description'] ?? 'Favorable planetary alignment.').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.glassCard,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      yogaName,
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.starGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      descStr,
                      style: GoogleFonts.outfit(fontSize: 13, color: AppTheme.textSecondary, height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.successGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  strengthStr,
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    color: AppTheme.successGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PredictionsView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _PredictionsView({required this.data});

  @override
  Widget build(BuildContext context) {
    final preds = (data['predictions'] as Map?) ?? {};
    return ListView(
      padding: const EdgeInsets.all(20),
      children: preds.entries.map((e) {
        final category = e.key.toString();
        final text = e.value.toString();
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.glassCard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                category.toUpperCase(),
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.starGold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                text,
                style: GoogleFonts.outfit(fontSize: 13.5, color: AppTheme.textSecondary, height: 1.6),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _RemediesView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _RemediesView({required this.data});

  @override
  Widget build(BuildContext context) {
    final remedies = (data['remedies'] as List?) ?? [];
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: remedies.length,
      itemBuilder: (context, i) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: AppTheme.glassCard,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline_rounded, color: AppTheme.starGold, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  remedies[i].toString(),
                  style: GoogleFonts.outfit(fontSize: 13.5, color: AppTheme.textPrimary, height: 1.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Pill(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: GoogleFonts.outfit(fontSize: 11, color: AppTheme.textMuted)),
          Text(
            value,
            style: GoogleFonts.outfit(fontSize: 12, color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _StatBadge(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppTheme.starGold),
        const SizedBox(height: 4),
        Text(value, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        Text(label, style: GoogleFonts.outfit(fontSize: 11, color: AppTheme.textMuted)),
      ],
    );
  }
}
