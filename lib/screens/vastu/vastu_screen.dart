import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../services/astrozen_api_service.dart';
import '../../widgets/common/star_background.dart';

class VastuScreen extends StatefulWidget {
  const VastuScreen({super.key});

  @override
  State<VastuScreen> createState() => _VastuScreenState();
}

class _VastuScreenState extends State<VastuScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  String _propertyType = 'Apartment / Flat';
  String _roomOrArea = 'Full Home';
  String _orientation = 'North';
  String _entranceDirection = 'NorthEast';
  final _arrangementCtrl = TextEditingController();
  final _concernCtrl = TextEditingController();
  File? _floorPlanImage;

  bool _isAnalyzing = false;
  String? _errorMessage;
  Map<String, dynamic>? _vastuResult;

  static const List<String> _propertyTypes = [
    'Apartment / Flat',
    'Independent House',
    'Office / Workspace',
    'Residential Plot',
  ];

  static const List<String> _rooms = [
    'Full Home',
    'Living Room',
    'Kitchen',
    'Master Bedroom',
    'Home Office / Study',
    'Prayer / Pooja Room',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _arrangementCtrl.dispose();
    _concernCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFloorPlan() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 80,
    );
    if (img != null && mounted) {
      setState(() => _floorPlanImage = File(img.path));
    }
  }

  Future<void> _analyzeVastu() async {
    if (_isAnalyzing) return;
    setState(() {
      _isAnalyzing = true;
      _errorMessage = null;
    });

    try {
      final res = await AstrozenApiService.analyzeVastu(
        propertyType: _propertyType,
        roomOrArea: _roomOrArea,
        orientation: _orientation,
        entranceDirection: _entranceDirection,
        roomArrangement: _arrangementCtrl.text,
        concern: _concernCtrl.text,
        floorPlanImage: _floorPlanImage,
      );
      if (!mounted) return;
      setState(() {
        _vastuResult = res;
        _isAnalyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isAnalyzing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const dirs = AppConstants.vastuDirections;

    return Scaffold(
      body: Stack(
        children: [
          const StarBackground(),
          SafeArea(
            child: Column(
              children: [
                // Header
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
                          child: const Icon(
                            Icons.arrow_back_ios_new,
                            size: 16,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Icon(
                        Icons.explore_outlined,
                        color: AppTheme.starGold,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Vastu Shastra Compass',
                        style: GoogleFonts.outfit(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                TabBar(
                  controller: _tabController,
                  indicatorColor: AppTheme.starGold,
                  labelColor: AppTheme.starGold,
                  unselectedLabelColor: AppTheme.textMuted,
                  tabs: const [
                    Tab(text: 'Custom Assessment'),
                    Tab(text: 'Direction Reference'),
                  ],
                ),

                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildAssessmentTab(dirs),
                      _buildReferenceTab(dirs),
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

  Widget _buildAssessmentTab(List<Map<String, dynamic>> dirs) {
    final dirNames = dirs.map((d) => d['dir'] as String).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDropdown(
            label: 'Property Type',
            value: _propertyType,
            items: _propertyTypes,
            onChanged: (v) => setState(() => _propertyType = v!),
          ),
          const SizedBox(height: 12),
          _buildDropdown(
            label: 'Room / Area Analysed',
            value: _roomOrArea,
            items: _rooms,
            onChanged: (v) => setState(() => _roomOrArea = v!),
          ),
          const SizedBox(height: 12),
          _buildDropdown(
            label: 'Overall Property Orientation',
            value: _orientation,
            items: dirNames,
            onChanged: (v) => setState(() => _orientation = v!),
          ),
          const SizedBox(height: 12),
          _buildDropdown(
            label: 'Main Entrance Direction',
            value: _entranceDirection,
            items: dirNames,
            onChanged: (v) => setState(() => _entranceDirection = v!),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _arrangementCtrl,
            style: GoogleFonts.outfit(color: AppTheme.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              labelText: 'Room Arrangement (Optional)',
              labelStyle: GoogleFonts.outfit(color: AppTheme.textSecondary, fontSize: 12.5),
              hintText: 'e.g. Kitchen in SE, Master bedroom in SW',
              hintStyle: GoogleFonts.outfit(color: AppTheme.textMuted, fontSize: 12),
              filled: true,
              fillColor: AppTheme.cardBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.divider),
              ),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _concernCtrl,
            style: GoogleFonts.outfit(color: AppTheme.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              labelText: 'Specific Concern (Optional)',
              labelStyle: GoogleFonts.outfit(color: AppTheme.textSecondary, fontSize: 12.5),
              hintText: 'e.g. Better sleep, natural light, study focus',
              hintStyle: GoogleFonts.outfit(color: AppTheme.textMuted, fontSize: 12),
              filled: true,
              fillColor: AppTheme.cardBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.divider),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Optional Floor Plan Upload
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickFloorPlan,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(
                    _floorPlanImage != null
                        ? 'Floor Plan Selected'
                        : 'Upload Floor Plan (Optional)',
                    style: GoogleFonts.outfit(fontSize: 12.5),
                  ),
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
                ),
              ),
              if (_floorPlanImage != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => setState(() => _floorPlanImage = null),
                  icon: const Icon(Icons.close_rounded, color: AppTheme.errorRed),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isAnalyzing ? null : _analyzeVastu,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.starGold,
                foregroundColor: AppTheme.deepSpace,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isAnalyzing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppTheme.deepSpace,
                      ),
                    )
                  : Text(
                      'Generate Vastu Assessment',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 20),

          if (_errorMessage != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.errorRed),
              ),
              child: Text(
                _errorMessage!,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),

          if (_vastuResult != null) _buildResultCard(_vastuResult!),
        ],
      ),
    );
  }

  Widget _buildResultCard(Map<String, dynamic> res) {
    final score = res['vastuScore'] ?? 70;
    final trad = List<String>.from(res['traditionalRecommendations'] ?? []);
    final sci = List<String>.from(res['scientificAndPracticalNotes'] ?? []);
    final missing = List<String>.from(res['missingInformation'] ?? []);
    final planObs = res['floorPlanObservation']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.starGold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Alignment Score',
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                '$score / 100',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.starGold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            (res['summary'] ?? '').toString(),
            style: GoogleFonts.outfit(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.45,
            ),
          ),
          if (planObs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Floor Plan Observation',
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.starGold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              planObs,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          if (trad.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Traditional Vastu Recommendations',
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.starGold,
              ),
            ),
            const SizedBox(height: 6),
            ...trad.map((t) => _bullet(t, Icons.auto_awesome_rounded)),
          ],
          if (sci.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Scientific & Practical Architectural Notes',
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.celestialTeal,
              ),
            ),
            const SizedBox(height: 6),
            ...sci.map((s) => _bullet(s, Icons.light_mode_outlined)),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Missing Details for Greater Accuracy',
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.roseGold,
              ),
            ),
            const SizedBox(height: 6),
            ...missing.map((m) => _bullet(m, Icons.info_outline_rounded)),
          ],
        ],
      ),
    );
  }

  Widget _bullet(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: AppTheme.starGold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.divider),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppTheme.cardBg,
          style: GoogleFonts.outfit(color: AppTheme.textPrimary, fontSize: 13.5),
          hint: Text(label),
          items: items
              .map(
                (i) => DropdownMenuItem<String>(
                  value: i,
                  child: Text('$label: $i'),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildReferenceTab(List<Map<String, dynamic>> dirs) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: dirs.length,
      itemBuilder: (context, i) {
        final d = dirs[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.starGold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  d['dir'] as String,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.starGold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d['ruler']} · ${d['element']}',
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      d['good'] as String,
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
