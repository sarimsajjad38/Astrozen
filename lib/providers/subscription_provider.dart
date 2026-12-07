import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/entitlements.dart';
import '../services/astrozen_api_service.dart';

class SubscriptionProvider extends ChangeNotifier {
  SubscriptionTier _tier = SubscriptionTier.free;
  String _subscriptionStatus = 'none';
  String? _activeProductId;
  String? _billingPeriod;
  bool _autoRenew = false;
  DateTime? _expiryDate;
  Set<String> _ownedReports = {};
  bool _isSyncing = false;
  int _aiQuestionsUsedToday = 0;

  SubscriptionTier get tier => _tier;
  bool get isSubscribed =>
      _tier != SubscriptionTier.free &&
      (_subscriptionStatus == 'active' ||
          _subscriptionStatus == 'canceled' ||
          _subscriptionStatus == 'grace_period') &&
      (_expiryDate == null || DateTime.now().isBefore(_expiryDate!));

  String get currentPlan => TierEntitlements.displayName(_tier);
  String get subscriptionStatus => _subscriptionStatus;
  String? get activeProductId => _activeProductId;
  String? get billingPeriod => _billingPeriod;
  bool get autoRenew => _autoRenew;
  DateTime? get expiryDate => _expiryDate;
  Set<String> get ownedReports => Set.unmodifiable(_ownedReports);
  bool get isSyncing => _isSyncing;
  int get aiQuestionsUsedToday => _aiQuestionsUsedToday;

  int get aiQuestionsLimit => TierEntitlements.aiQuestionLimit(_tier);

  bool get canAskAiQuestion {
    final limit = aiQuestionsLimit;
    if (limit < 0) return true;
    return _aiQuestionsUsedToday < limit;
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = _todayKey();
    if (prefs.getString('ai_q_date') == todayKey) {
      _aiQuestionsUsedToday = prefs.getInt('ai_q_count') ?? 0;
    } else {
      _aiQuestionsUsedToday = 0;
    }

    // Load last cached server-verified state for fast UI boot;
    // authoritative state is refreshed from backend via syncFromServer().
    _tier = TierEntitlements.parseTier(prefs.getString('entitlement_tier'));
    _subscriptionStatus = prefs.getString('entitlement_status') ?? 'none';
    _activeProductId = prefs.getString('entitlement_product_id');
    _billingPeriod = prefs.getString('entitlement_period');
    _autoRenew = prefs.getBool('entitlement_auto_renew') ?? false;
    final expStr = prefs.getString('entitlement_expiry');
    _expiryDate = expStr != null ? DateTime.tryParse(expStr) : null;
    _ownedReports = (prefs.getStringList('owned_reports') ?? []).toSet();

    if (_expiryDate != null && DateTime.now().isAfter(_expiryDate!)) {
      _tier = SubscriptionTier.free;
      _subscriptionStatus = 'expired';
    }

    notifyListeners();
    await syncFromServer();
  }

  /// Fetches the authoritative entitlement and subscription state from the backend.
  Future<bool> syncFromServer() async {
    _isSyncing = true;
    notifyListeners();

    try {
      final data = await AstrozenApiService.getEntitlements();
      if (data != null && data['success'] == true) {
        await applyServerPayload(data);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> applyServerPayload(Map<String, dynamic> data) async {
    _tier = TierEntitlements.parseTier(data['tier']?.toString());
    final sub = data['subscription'] as Map<String, dynamic>?;

    if (sub != null) {
      _subscriptionStatus = (sub['status'] ?? 'active').toString();
      _activeProductId = sub['productId']?.toString();
      _billingPeriod = (_activeProductId ?? '').contains('yearly') ? 'Yearly' : 'Monthly';
      _autoRenew = sub['autoRenew'] == true;
      final expRaw = sub['expiryDate']?.toString();
      _expiryDate = expRaw != null ? DateTime.tryParse(expRaw) : null;
    } else {
      _subscriptionStatus = _tier == SubscriptionTier.free ? 'none' : 'active';
      _activeProductId = null;
      _billingPeriod = null;
      _autoRenew = false;
      _expiryDate = null;
    }

    final rawReports = data['purchasedReports'];
    if (rawReports is List) {
      _ownedReports = rawReports.map((e) => e.toString()).toSet();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('entitlement_tier', _tier.name);
    await prefs.setString('entitlement_status', _subscriptionStatus);
    if (_activeProductId != null) {
      await prefs.setString('entitlement_product_id', _activeProductId!);
    } else {
      await prefs.remove('entitlement_product_id');
    }
    if (_billingPeriod != null) {
      await prefs.setString('entitlement_period', _billingPeriod!);
    } else {
      await prefs.remove('entitlement_period');
    }
    await prefs.setBool('entitlement_auto_renew', _autoRenew);
    if (_expiryDate != null) {
      await prefs.setString('entitlement_expiry', _expiryDate!.toIso8601String());
    } else {
      await prefs.remove('entitlement_expiry');
    }
    await prefs.setStringList('owned_reports', _ownedReports.toList());

    notifyListeners();
  }

  Future<void> recordAiQuestionAsked() async {
    _aiQuestionsUsedToday++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_q_date', _todayKey());
    await prefs.setInt('ai_q_count', _aiQuestionsUsedToday);
    notifyListeners();
  }

  bool canAccess(AstroZenFeature feature) {
    return TierEntitlements.canAccess(
      isSubscribed ? _tier : SubscriptionTier.free,
      feature,
      ownedReports: _ownedReports,
    );
  }

  bool ownsReport(String reportProductId) =>
      _ownedReports.contains(reportProductId) || _tier == SubscriptionTier.diamond;

  Future<void> clearOnLogout() async {
    _tier = SubscriptionTier.free;
    _subscriptionStatus = 'none';
    _activeProductId = null;
    _billingPeriod = null;
    _autoRenew = false;
    _expiryDate = null;
    _ownedReports = {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('entitlement_tier');
    await prefs.remove('entitlement_status');
    await prefs.remove('entitlement_product_id');
    await prefs.remove('entitlement_period');
    await prefs.remove('entitlement_auto_renew');
    await prefs.remove('entitlement_expiry');
    await prefs.remove('owned_reports');
    notifyListeners();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }
}
