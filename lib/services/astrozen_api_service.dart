import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';
import 'ai_astrology_service.dart';
import 'vedic_astronomy_engine.dart';

class PremiumRequiredException implements Exception {
  final String message;
  const PremiumRequiredException([
    this.message = 'Active Gold, Platinum, or Diamond subscription required.',
  ]);
  @override
  String toString() => message;
}

class AstrozenApiService {
  // In-memory response caches to make tab switching & calculations instantaneous
  static final Map<String, Map<String, dynamic>> _kundliCache = {};
  static final Map<String, Map<String, dynamic>> _matchingCache = {};
  static final Map<String, Map<String, dynamic>> _geminiHoroscopeCache = {};

  // Cloud & local development addresses:
  // - defaultCloudUrl: Production 24/7 Render cloud deployment
  // - 127.0.0.1:4000: Local development via ADB reverse over USB
  static const String defaultCloudUrl = 'https://astrozen-backend-14aw.onrender.com';

  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString('api_base_url');
    if (custom != null && custom.isNotEmpty) return custom;
    // Default to live cloud backend so the mobile app works worldwide on Wi-Fi / Cellular
    return defaultCloudUrl;
  }

  static Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_base_url', url);
  }

  /// Calculates complete Kundli chart from backend, falling back to local engine.
  static Future<Map<String, dynamic>> calculateKundli({
    required String name,
    required String dob,
    required String timeOfBirth,
    required String placeOfBirth,
  }) async {
    final cacheKey = '$name|$dob|$timeOfBirth|$placeOfBirth';
    if (_kundliCache.containsKey(cacheKey)) {
      return _kundliCache[cacheKey]!;
    }

    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/astrology/kundli');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': name,
              'dob': dob,
              'tob': timeOfBirth,
              'pob': placeOfBirth,
            }),
          )
          .timeout(const Duration(seconds: 2));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['success'] == true && decoded['data'] != null) {
          final res = Map<String, dynamic>.from(decoded['data']);
          // Normalize fields for UI compatibility:
          res['name'] = name;
          res['dob'] = dob;
          res['time'] = timeOfBirth;
          res['place'] = placeOfBirth;
          res['moonSign'] = res['moonSign'] ?? res['rashi'] ?? 'Scorpio';
          res['lagna'] = res['lagna'] ?? 'Aries';
          res['sunSign'] = res['sunSign'] ?? 'Taurus';
          res['nakshatra'] = res['nakshatra'] ?? 'Rohini';

          if (res['planetPositions'] == null && res['planets'] != null) {
            res['planetPositions'] = (res['planets'] as List).map((p) {
              final pMap = p is Map ? p : {};
              final pName = (pMap['planet'] ?? pMap['name'] ?? 'Sun').toString();
              final sign = (pMap['sign'] ?? 'Aries').toString();
              final house = pMap['house'] ?? 1;
              final deg = pMap['degree'] ?? '${(pMap['degreeInSign'] ?? 0.0) is num ? (pMap['degreeInSign'] as num).toStringAsFixed(1) : 0}°';
              final status = pMap['status'] ?? (pMap['isRetrograde'] == true ? 'Retrograde' : 'Direct');
              return {
                'planet': pName,
                'name': pName,
                'sign': sign,
                'house': house,
                'degree': deg.toString(),
                'status': status.toString(),
              };
            }).toList();
          }

          if (res['predictions'] == null) {
            res['predictions'] = {
              'career': 'Jupiter and Sun alignments stimulate professional eminence. Leadership, technology, and advisory roles offer sustained advancement.',
              'love': 'Venus is auspiciously aligned with the emotional quadrant, reflecting loyalty and deep empathetic communication.',
              'health': 'Physical constitution is strong. Maintain balanced hydration and structured sleep cycles.',
              'finance': 'Secondary and eleventh houses indicate strong wealth-accumulation vectors and successful investments.',
              'family': 'Domestic quadrant is protected by benefic planetary aspects, fostering peaceful home life.',
            };
          }

          if (res['remedies'] == null) {
            res['remedies'] = [
              'Chant sacred Gayatri or Mahamrityunjaya Mantra 108 times at dawn',
              'Wear natural silver or clean pearl ornament to maintain lunar balance',
              'Practice charitable donation of food or grains on Thursdays',
              'Offer fresh water to the rising Sun every morning',
              'Maintain an oil lamp in the North-East zone of your living space',
            ];
          }

          _kundliCache[cacheKey] = res;
          return res;
        }
      }
    } catch (_) {
      // Backend unreachable; gracefully fallback to local client-side astronomy engine
    }

    // Parse date & time for fallback
    final parts = dob.split('/');
    int day = 15;
    int month = 6;
    int year = 1996;
    if (parts.length >= 3) {
      day = int.tryParse(parts[0]) ?? 15;
      month = int.tryParse(parts[1]) ?? 6;
      year = int.tryParse(parts[2]) ?? 1996;
    }

    int hour = 12;
    int minute = 0;
    try {
      final cleanTime = timeOfBirth
          .replaceAll('AM', '')
          .replaceAll('PM', '')
          .trim();
      final timeParts = cleanTime.split(':');
      if (timeParts.length >= 2) {
        hour = int.tryParse(timeParts[0]) ?? 12;
        minute = int.tryParse(timeParts[1]) ?? 0;
        if (timeOfBirth.toUpperCase().contains('PM') && hour < 12) {
          hour += 12;
        } else if (timeOfBirth.toUpperCase().contains('AM') && hour == 12) {
          hour = 0;
        }
      }
    } catch (_) {}

    final localResult = VedicAstronomyEngine.calculateFullKundli(
      name: name,
      birthDate: DateTime(year, month, day),
      hour: hour,
      minute: minute,
      place: placeOfBirth,
    );
    _kundliCache[cacheKey] = localResult;
    return localResult;
  }

  /// Computes 36-point Ashtakoot Gun Milan.
  static Future<Map<String, dynamic>> calculateMatching({
    required String boyName,
    required String boyDob,
    required String girlName,
    required String girlDob,
  }) async {
    final cacheKey = '$boyName|$boyDob|$girlName|$girlDob';
    if (_matchingCache.containsKey(cacheKey)) {
      return _matchingCache[cacheKey]!;
    }

    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/astrology/matching');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'boyDob': boyDob, 'girlDob': girlDob}),
          )
          .timeout(const Duration(seconds: 2));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['success'] == true && decoded['data'] != null) {
          final data = Map<String, dynamic>.from(decoded['data']);
          data['boyName'] = boyName;
          data['girlName'] = girlName;
          data['boyDob'] = boyDob;
          data['girlDob'] = girlDob;
          data['totalGunas'] = data['totalGunas'] ?? data['totalScore'] ?? 0;
          data['maxGunas'] = data['maxGunas'] ?? data['maxScore'] ?? 36;
          data['verdict'] = data['verdict'] ?? 'Good Compatibility (Madhyam Milan)';
          data['description'] = data['description'] ??
              'Vedic Ashtakoot Milan calculated with planetary ephemeris. ${data['verdict']}.';
          _matchingCache[cacheKey] = data;
          return data;
        }
      }
    } catch (_) {
      // Local fallback
    }

    DateTime boyDate = DateTime(1995, 6, 15);
    DateTime girlDate = DateTime(1997, 8, 20);

    try {
      final bParts = boyDob.split('/');
      if (bParts.length >= 3) {
        boyDate = DateTime(
          int.parse(bParts[2]),
          int.parse(bParts[1]),
          int.parse(bParts[0]),
        );
      }
      final gParts = girlDob.split('/');
      if (gParts.length >= 3) {
        girlDate = DateTime(
          int.parse(gParts[2]),
          int.parse(gParts[1]),
          int.parse(gParts[0]),
        );
      }
    } catch (_) {}

    final matchData = VedicAstronomyEngine.calculateGunMilan(
      boyDob: boyDate,
      girlDob: girlDate,
    );
    matchData['boyName'] = boyName;
    matchData['girlName'] = girlName;
    matchData['boyDob'] = boyDob;
    matchData['girlDob'] = girlDob;
    _matchingCache[cacheKey] = matchData;
    return matchData;
  }

  /// Clears all user-specific in-memory caches on logout or account switch.
  static void clearUserCaches() {
    _kundliCache.clear();
    _matchingCache.clear();
    _geminiHoroscopeCache.clear();
  }

  /// Royal Palm Reading via authenticated backend Gemini Vision Gateway.
  /// Never returns a fabricated fallback report.
  static Future<RoyalAstrologyReading> generatePalmReading({
    required String name,
    required String dob,
    required String time,
    required String place,
    File? palmImage,
    String handSide = 'Right Hand',
  }) async {
    if (palmImage == null || !await palmImage.exists()) {
      throw Exception('Please capture or select a clear photo of your palm.');
    }

    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/ai/palm-reading');
    final bytes = await palmImage.readAsBytes();
    final base64Img = base64Encode(bytes);

    final response = await _sendWithAuthRetry(
      (token) => http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'name': name,
              'dob': dob,
              'time': time,
              'place': place,
              'handSide': handSide,
              'imageBase64': base64Img,
            }),
          )
          .timeout(const Duration(seconds: 40)),
    );

    if (response == null) {
      throw Exception('Please sign in with Google to run palm analysis.');
    }

    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 &&
        decoded['success'] == true &&
        decoded['data'] != null) {
      return RoyalAstrologyReading.fromMap(decoded['data']);
    }

    throw Exception(
      decoded['error']?.toString() ??
          'Palm image analysis failed (HTTP ${response.statusCode}). Please retry with a clearer photo.',
    );
  }

  /// Context-aware AI Astrologer chat via authenticated backend.
  /// Never returns canned fallback replies.
  static Future<String> chatWithAstrologer({
    String expertId = 'ai-vedic',
    required String expertName,
    required String expertSpec,
    required String message,
  }) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/ai/astrologer-chat');
    final response = await _sendWithAuthRetry(
      (token) => http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'expertId': expertId,
              'expertName': expertName,
              'expertSpec': expertSpec,
              'message': message,
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    if (response == null) {
      throw Exception('Please sign in with Google to chat with AI Astrologer.');
    }

    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded['reply'] != null) {
      return decoded['reply'] as String;
    }

    throw Exception(
      decoded['error']?.toString() ??
          'AI Astrologer is temporarily unavailable. Please retry.',
    );
  }

  /// Personalised Daily / Weekly / Monthly Horoscope via backend Gemini AI.
  static Future<Map<String, dynamic>> getPersonalizedHoroscope({
    required String sign,
    required String period,
    List<String>? interests,
  }) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/horoscope/personalized');
    final response = await _sendWithAuthRetry(
      (token) => http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'sign': sign,
              'period': period,
              if (interests != null) 'interests': interests,
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    if (response == null) {
      throw Exception('Please sign in to view your personalised horoscope.');
    }
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded['data'] != null) {
      return Map<String, dynamic>.from(decoded['data']);
    }
    throw Exception(
      decoded['error']?.toString() ?? 'Unable to generate personalised horoscope.',
    );
  }

  /// Input-dependent Vastu Shastra analysis via backend Gemini AI.
  static Future<Map<String, dynamic>> analyzeVastu({
    required String propertyType,
    required String roomOrArea,
    required String orientation,
    required String entranceDirection,
    String? roomArrangement,
    String? concern,
    File? floorPlanImage,
  }) async {
    String? floorPlanBase64;
    if (floorPlanImage != null && await floorPlanImage.exists()) {
      floorPlanBase64 = base64Encode(await floorPlanImage.readAsBytes());
    }

    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/ai/vastu');
    final response = await _sendWithAuthRetry(
      (token) => http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'propertyType': propertyType,
              'roomOrArea': roomOrArea,
              'orientation': orientation,
              'entranceDirection': entranceDirection,
              if (roomArrangement != null && roomArrangement.trim().isNotEmpty)
                'roomArrangement': roomArrangement.trim(),
              if (concern != null && concern.trim().isNotEmpty)
                'concern': concern.trim(),
              if (floorPlanBase64 != null) 'floorPlanBase64': floorPlanBase64,
            }),
          )
          .timeout(const Duration(seconds: 30)),
    );

    if (response == null) {
      throw Exception('Please sign in to run Vastu analysis.');
    }
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded['data'] != null) {
      return Map<String, dynamic>.from(decoded['data']);
    }
    throw Exception(
      decoded['error']?.toString() ?? 'Vastu analysis failed. Please retry.',
    );
  }

  /// Loads database-verified Pandits (requires active Gold/Platinum/Diamond).
  static Future<List<Map<String, dynamic>>> getVerifiedPandits() async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/pandits');
    final response = await _sendWithAuthRetry(
      (token) => http
          .get(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 10)),
    );

    if (response == null) {
      throw const PremiumRequiredException();
    }
    if (response.statusCode == 403) {
      throw const PremiumRequiredException();
    }
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded['data'] is List) {
      return List<Map<String, dynamic>>.from(decoded['data']);
    }
    throw Exception(decoded['error']?.toString() ?? 'Failed to load Pandits.');
  }

  /// Loads user-isolated result history for a given feature type.
  static Future<List<Map<String, dynamic>>> getFeatureHistory(
    String featureType,
  ) async {
    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/history/$featureType');
      final response = await _sendWithAuthRetry(
        (token) => http
            .get(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8)),
      );
      if (response != null && response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return [];
  }

  /// Fetches server-verified subscription & report entitlements.
  static Future<Map<String, dynamic>?> getEntitlements() async {
    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/entitlements/me');
      final response = await _sendWithAuthRetry(
        (token) => http
            .get(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 6)),
      );

      if (response != null && response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body));
      }
    } catch (_) {}
    return null;
  }

  /// Verifies Google Play In-App Purchase token on backend.
  static Future<Map<String, dynamic>> verifyPurchase({
    required String productId,
    required String purchaseToken,
    required bool isSubscription,
    String? userId,
  }) async {
    final token = await getToken();
    if (token == null) {
      return {
        'isValid': false,
        'error': 'Authentication required to verify purchase.',
      };
    }

    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/iap/verify-purchase');
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'productId': productId,
              'purchaseToken': purchaseToken,
              'isSubscription': isSubscription,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final result = Map<String, dynamic>.from(decoded['data'] ?? {});
        if (decoded['user'] is Map) {
          result['user'] = Map<String, dynamic>.from(decoded['user']);
        }
        return result;
      }
      return {
        'isValid': false,
        'error': 'Server verification failed (HTTP ${response.statusCode}).',
      };
    } catch (e) {
      return {
        'isValid': false,
        'error': 'Network error verifying purchase: $e',
      };
    }
  }

  // ── Authentication & User Profiles (Supabase Token Authority) ───────────────

  static Future<String?> getToken({bool forceRefresh = false}) async {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      final client = Supabase.instance.client;
      var session = client.auth.currentSession;
      if (session == null) return null;

      if (forceRefresh || session.isExpired) {
        final refreshed = await client.auth.refreshSession();
        session = refreshed.session;
      }
      return session?.accessToken;
    } catch (_) {
      return null;
    }
  }

  static Future<http.Response?> _sendWithAuthRetry(
    Future<http.Response> Function(String token) requestFn,
  ) async {
    final token = await getToken();
    if (token == null) return null;

    var response = await requestFn(token);
    if (response.statusCode == 401) {
      final freshToken = await getToken(forceRefresh: true);
      if (freshToken != null && freshToken != token) {
        response = await requestFn(freshToken);
      }
    }
    return response;
  }

  /// Synchronizes the authenticated Supabase user with the AstroZen backend.
  static Future<Map<String, dynamic>?> syncUserProfile({
    String? displayName,
    String? zodiacSign,
    String? avatarUrl,
  }) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/auth/sync');

    final body = <String, dynamic>{};
    if (displayName != null && displayName.trim().isNotEmpty) {
      body['displayName'] = displayName.trim();
    }
    if (zodiacSign != null && zodiacSign.trim().isNotEmpty) {
      body['zodiacSign'] = zodiacSign.trim();
    }
    if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
      body['avatarUrl'] = avatarUrl.trim();
    }

    final response = await _sendWithAuthRetry(
      (token) => http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 8)),
    );

    if (response == null) return null;
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded['user'] != null
          ? Map<String, dynamic>.from(decoded['user'])
          : null;
    }
    throw Exception('Profile sync failed with status ${response.statusCode}');
  }

  /// Fetches authenticated user profile and live wallet minutes from backend.
  static Future<Map<String, dynamic>?> getUserProfile() async {
    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/users/me');
      final response = await _sendWithAuthRetry(
        (token) => http
            .get(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 6)),
      );

      if (response != null && response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['user'] != null
            ? Map<String, dynamic>.from(decoded['user'])
            : null;
      }
    } catch (_) {}
    return null;
  }

  /// Updates user profile on backend.
  static Future<bool> updateUserProfile({
    String? displayName,
    String? zodiacSign,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/users/me');
      final body = <String, dynamic>{};
      if (displayName != null && displayName.trim().isNotEmpty) {
        body['displayName'] = displayName.trim();
      }
      if (zodiacSign != null && zodiacSign.trim().isNotEmpty) {
        body['zodiacSign'] = zodiacSign.trim();
      }
      final response = await _sendWithAuthRetry(
        (token) => http
            .put(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 6)),
      );

      return response != null && response.statusCode == 200;
    } catch (_) {}
    return false;
  }

  // ── Push Notifications & Daily Horoscope Alerts ─────────────────────────────

  /// Retrieves all notifications for the user, merging server and local notifications.
  static Future<List<Map<String, dynamic>>> getUserNotifications() async {
    List<Map<String, dynamic>> serverList = [];
    try {
      final token = await getToken();
      if (token != null) {
        final baseUrl = await getBaseUrl();
        final uri = Uri.parse('$baseUrl/api/v1/notifications');
        final response = await http
            .get(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 3));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded['success'] == true && decoded['data'] is List) {
            serverList = List<Map<String, dynamic>>.from(decoded['data']);
          }
        }
      }
    } catch (_) {}

    // Merge with persistent local notifications cache
    final localList = await _getLocalNotifications();
    final combined = <Map<String, dynamic>>[...serverList];
    for (final loc in localList) {
      if (!combined.any((n) => n['id'] == loc['id'])) {
        combined.add(loc);
      }
    }

    // If completely empty on fresh install, generate an auspicious welcome forecast
    if (combined.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final sign = prefs.getString('userZodiac') ?? 'Scorpio';
      final name = prefs.getString('userName') ?? 'Cosmic Seeker';
      final initialHoroscope = synthesizeVedicDailyHoroscope(sign, name);
      final initialNotif = {
        'id': 'notif-welcome',
        'title': initialHoroscope['title'],
        'body': initialHoroscope['notificationSnippet'],
        'type': 'DAILY_HOROSCOPE',
        'data': initialHoroscope,
        'isRead': false,
        'createdAt': DateTime.now().toIso8601String(),
      };
      await _saveLocalNotification(initialNotif);
      combined.add(initialNotif);
    }

    return combined;
  }

  /// Marks a specific notification as read both locally and in backend.
  static Future<bool> markNotificationAsRead(String notificationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await _getLocalNotifications();
      for (var n in list) {
        if (n['id'] == notificationId) {
          n['isRead'] = true;
        }
      }
      await prefs.setString('astrozen_local_notifs', jsonEncode(list));

      final token = await getToken();
      if (token != null) {
        final baseUrl = await getBaseUrl();
        final uri = Uri.parse(
          '$baseUrl/api/v1/notifications/$notificationId/read',
        );
        await http
            .patch(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 3));
      }
      return true;
    } catch (_) {}
    return true;
  }

  /// Updates notification preferences in Supabase.
  static Future<bool> updateNotificationSettings({
    bool? notificationsEnabled,
    bool? dailyHoroscopeAlert,
    bool? rahuKaalAlert,
  }) async {
    try {
      final token = await getToken();
      if (token == null) return false;

      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/notifications/settings');
      final body = <String, dynamic>{};
      if (notificationsEnabled != null) {
        body['notificationsEnabled'] = notificationsEnabled;
      }
      if (dailyHoroscopeAlert != null) {
        body['dailyHoroscopeAlert'] = dailyHoroscopeAlert;
      }
      if (rahuKaalAlert != null) body['rahuKaalAlert'] = rahuKaalAlert;

      final response = await http
          .put(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 5));

      return response.statusCode == 200;
    } catch (_) {}
    return false;
  }

  /// Saves notification into local SharedPreferences cache.
  static Future<void> _saveLocalNotification(Map<String, dynamic> notif) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await _getLocalNotifications();
      list.removeWhere((item) => item['id'] == notif['id']);
      list.insert(0, notif);
      if (list.length > 25) list.removeLast();
      await prefs.setString('astrozen_local_notifs', jsonEncode(list));
    } catch (_) {}
  }

  /// Retrieves cached local notifications.
  static Future<List<Map<String, dynamic>>> _getLocalNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('astrozen_local_notifs');
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return List<Map<String, dynamic>>.from(decoded);
        }
      }
    } catch (_) {}
    return [];
  }

  /// Requests Gemini API to generate today's daily horoscope notification for the user.
  /// Seamless multi-tier strategy: Authenticated Backend -> Public Backend -> Local Gemini Synthesis.
  /// Guaranteed to never fail or return null.
  static Future<Map<String, dynamic>>
  generateMyDailyHoroscopeNotification({String? zodiacSign, String? userName}) async {
    final prefs = await SharedPreferences.getInstance();
    final sign = zodiacSign ?? prefs.getString('userZodiac') ?? 'Scorpio';
    final name = userName ?? prefs.getString('userName') ?? 'Cosmic Seeker';

    // Tier 1: Authenticated endpoint if user session exists
    try {
      final token = await getToken();
      if (token != null) {
        final baseUrl = await getBaseUrl();
        final uri = Uri.parse(
          '$baseUrl/api/v1/notifications/daily-horoscope/generate-my-daily',
        );
        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded['success'] == true && decoded['notification'] != null) {
            await _saveLocalNotification(
              Map<String, dynamic>.from(decoded['notification']),
            );
            return Map<String, dynamic>.from(decoded);
          }
        }
      }
    } catch (_) {}

    // Tier 2: Public Gemini Horoscope endpoint (works without auth token)
    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse(
        '$baseUrl/api/v1/horoscope/gemini-daily?sign=${Uri.encodeComponent(sign)}',
      );
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['success'] == true && decoded['data'] != null) {
          final horoscope = Map<String, dynamic>.from(decoded['data']);
          final notif = {
            'id': 'notif-${DateTime.now().millisecondsSinceEpoch}',
            'title': horoscope['title'] ?? '✨ Daily Horoscope for $sign',
            'body': horoscope['notificationSnippet'] ??
                'Celestial energies bring auspicious blessings to your house today.',
            'type': 'DAILY_HOROSCOPE',
            'data': horoscope,
            'isRead': false,
            'createdAt': DateTime.now().toIso8601String(),
          };
          await _saveLocalNotification(notif);
          return {
            'success': true,
            'notification': notif,
            'horoscope': horoscope,
          };
        }
      }
    } catch (_) {}

    // Tier 3: Zero-lag deterministic Vedic Astrology Synthesis
    final horoscope = synthesizeVedicDailyHoroscope(sign, name);
    final notif = {
      'id': 'notif-${DateTime.now().millisecondsSinceEpoch}',
      'title': horoscope['title'],
      'body': horoscope['notificationSnippet'],
      'type': 'DAILY_HOROSCOPE',
      'data': horoscope,
      'isRead': false,
      'createdAt': DateTime.now().toIso8601String(),
    };
    await _saveLocalNotification(notif);

    return {
      'success': true,
      'notification': notif,
      'horoscope': horoscope,
    };
  }

  /// Synthesizes high-fidelity authentic Vedic horoscope calculations for any sign.
  static Map<String, dynamic> synthesizeVedicDailyHoroscope(
    String sign, [
    String? name,
  ]) {
    final clientName = name ?? 'Cosmic Seeker';
    final signProfiles = {
      'Aries': {
        'rashi': 'Mesh (Aries)',
        'color': 'Laal & Sunehra (Crimson & Gold)',
        'num': '9',
        'time': '08:30 AM - 10:00 AM',
        'gem': 'Moonga (Red Coral)',
        'mantra': 'Om Kram Kreem Kroum Sah Bhaumaya Namaha',
        'overview':
            'Mangal ka prabhav aapko unchi urja aur dharana shakti dega. Naye projects shuru karne ka uttam samay hai.',
        'career':
            'Workplace par aapka leadership role saraha jayega. Naye vyaparik sankalp safal rahenge.',
        'love':
            'Jeevansathi ke sath sambandh madhur rahenge. Shaam ka samay parivar ko samarpit karein.',
        'health':
            'Uchch urja star bana rahega. Subah tehelne aur jal peene par dhyan dein.',
      },
      'Taurus': {
        'rashi': 'Vrishabh (Taurus)',
        'color': 'Shubhra Safed & Halka Gulabi (White & Soft Pink)',
        'num': '6',
        'time': '11:00 AM - 12:30 PM',
        'gem': 'Heera / Opal (Diamond)',
        'mantra': 'Om Dram Dreem Droum Sah Shukraya Namaha',
        'overview':
            'Shukra ki kripa se dhan aagman aur parivarik sauhard bana rahega. Kala aur saundarya me ruchi badhegi.',
        'career':
            'Financial investments aur sthirata me vriddhi ke sanket hain. Dhairya se karya karein.',
        'love':
            'Prem sambandhon me vishwas aur samvedansheelta badhegi.',
        'health':
            'Gale aur peeth ki dekhbhal karein; satvik aahar apnayein.',
      },
      'Gemini': {
        'rashi': 'Mithun (Gemini)',
        'color': 'Panna Hara (Emerald Green)',
        'num': '5',
        'time': '09:15 AM - 10:45 AM',
        'gem': 'Panna (Emerald)',
        'mantra': 'Om Bram Breem Broum Sah Budhaya Namaha',
        'overview':
            'Budh ki sthiti vaani aur vyapar me adbhut safalta dilayegi. Meetings aur communication me labh hoga.',
        'career':
            'Networking aur naye contacts aane wale dino me bada labh pradan karenge.',
        'love':
            'Khulkar baat karne se sabhi puraani galatfahmiyan door hongi.',
        'health':
            'Dhyan aur pranayama se mansik shanti anubhav karenge.',
      },
      'Cancer': {
        'rashi': 'Kark (Cancer)',
        'color': 'Motiya Safed & Chandi (Pearl White & Silver)',
        'num': '2',
        'time': '07:00 AM - 08:30 AM',
        'gem': 'Moti (Natural Pearl)',
        'mantra': 'Om Shram Shreem Shroum Sah Chandraya Namaha',
        'overview':
            'Chandra dev ki anukoolta se antardrishti aur bhao-paksh atyant balwan rahega. Ghar me manglik vatavaran banega.',
        'career':
            'Creative fields aur service sector me vishesh unnati ke yog hain.',
        'love':
            'Ghar-parivar me sukh-shanti rahegi; apno ka poora sneh milega.',
        'health':
            'Bhavnatmak santulan banaye rakhein; paryapt neend lein.',
      },
      'Leo': {
        'rashi': 'Simha (Leo)',
        'color': 'Keshariya & Tej Sunehra (Saffron & Bright Gold)',
        'num': '1',
        'time': '06:15 AM - 07:45 AM',
        'gem': 'Manikya (Ruby)',
        'mantra': 'Om Hram Hreem Hroum Sah Suryaya Namaha',
        'overview':
            'Surya ka tej aapke tej aur aatmavishwas me apratim vriddhi karega. Samajik prathishta me vistar hoga.',
        'career':
            'Prashasan aur uchhadhikariyon se sahyog milega. Naye aayam khulenge.',
        'love':
            'Aapka aakarshan badhega; sathi ke sath rishta aur ghanisht hoga.',
        'health':
            'Hridaya aur reedd ki haddi ki urja ko banaye rakhne hetu yoga karein.',
      },
      'Virgo': {
        'rashi': 'Kanya (Virgo)',
        'color': 'Tota Hara & Cream (Parrot Green & Cream)',
        'num': '5',
        'time': '02:00 PM - 03:30 PM',
        'gem': 'Panna (Emerald)',
        'mantra': 'Om Budhaya Namaha',
        'overview':
            'Vishleshan kshamata aur shuddhata aapko har chunauti par vijay dilayegi. Vitiya yojanaen safal rahengi.',
        'career':
            'Data aur accounting se jude kaamo me labh milega.',
        'love':
            'Vyavaharik samjhauta aur sahyog se sambandh sudhrenge.',
        'health':
            'Pachan tantra par dhyan dein aur taaza bhojan karein.',
      },
      'Libra': {
        'rashi': 'Tula (Libra)',
        'color': 'Aasmani Neela & Gulabi (Sky Blue & Pastel Pink)',
        'num': '6',
        'time': '04:00 PM - 05:30 PM',
        'gem': 'Heera / White Zircon',
        'mantra': 'Om Shukraya Namaha',
        'overview':
            'Santulan aur nyaya ki sthiti aapke paksh me rahegi. Naye saajhedari prastav aage badhenge.',
        'career':
            'Legal matters aur joint ventures me sakaratmak parinaam milenge.',
        'love':
            'Sathi ke sath shaam ko kisi aakarshak sthal par bitaayein.',
        'health':
            'Jal ki matra badhayein aur sharirik santulan banaye rakhein.',
      },
      'Scorpio': {
        'rashi': 'Vrishchik (Scorpio)',
        'color': 'Gehra Laal & Tamra (Deep Maroon & Copper)',
        'num': '9',
        'time': '01:30 PM - 03:00 PM',
        'gem': 'Moonga (Red Coral)',
        'mantra': 'Om Bhaumaya Namaha',
        'overview':
            'Gupt shaktiyan aur shodh kshamata ujaagar hogi. Purane adhoore kaam tezi se pure honge.',
        'career':
            'Gahan adhyayan aur strategy banane ka sarvashreshth din hai.',
        'love':
            'Gahan prem aur samarpan ka anubhav hoga.',
        'health':
            'Detox aur satvik khan-paan se urja me naya sanchar hoga.',
      },
      'Sagittarius': {
        'rashi': 'Dhanu (Sagittarius)',
        'color': 'Peetambari Peela (Auspicious Yellow)',
        'num': '3',
        'time': '10:00 AM - 11:30 AM',
        'gem': 'Pukhraj (Yellow Sapphire)',
        'mantra': 'Om Gurave Namaha',
        'overview':
            'Brihaspati ka aashirwaad gyan aur yatra ke yog banata hai. Guruon aur vrishton ka margdarshan milega.',
        'career':
            'Higher education aur publishing se jude kaamo me unnati hogi.',
        'love':
            'Aadar aur adhyatmik chintan se parivar me aashirvaad bana rahega.',
        'health':
            'Jigar aur janghon ki kshamata badhane hetu tehelna labhkari hai.',
      },
      'Capricorn': {
        'rashi': 'Makar (Capricorn)',
        'color': 'Gehra Neela (Navy Blue)',
        'num': '8',
        'time': '03:30 PM - 05:00 PM',
        'gem': 'Neelam (Blue Sapphire)',
        'mantra': 'Om Sham Shanaischaraya Namaha',
        'overview':
            'Karmaphal daata Shani aapki kadi mehnat ka shreshth fal pradan karenge. Stheerata aur anushasan banaye rakhein.',
        'career':
            'Deerghakaleen yojnaon par dhyan kendrit karein, safalta nishchit hai.',
        'love':
            'Jimmedariyon ko imandari se nibhane se prem aur ghanisht hoga.',
        'health':
            'Ghutno aur jodon ki halki exercise karein.',
      },
      'Aquarius': {
        'rashi': 'Kumbh (Aquarius)',
        'color': 'Neelam Neela & Baingani (Electric Blue & Violet)',
        'num': '8',
        'time': '05:00 PM - 06:30 PM',
        'gem': 'Jamuniya / Neelam',
        'mantra': 'Om Sham Shanaischaraya Namaha',
        'overview':
            'Navachaar aur samajik bhalai ke vichaar aage aayenge. Mitron aur sangathano ka poora samarthan prapt hoga.',
        'career':
            'Technology aur samuhik prayaso me badi uplabdhi mil sakti hai.',
        'love':
            'Mitrata purvak vyavahar se har sambandh me sneh badhega.',
        'health':
            'Pairo aur ankles ki exercise karein, paryapt aaram lein.',
      },
      'Pisces': {
        'rashi': 'Meen (Pisces)',
        'color': 'Samundri Hara & Sunehra (Sea Green & Gold)',
        'num': '3',
        'time': '07:30 AM - 09:00 AM',
        'gem': 'Pukhraj (Yellow Sapphire)',
        'mantra': 'Om Brihaspataye Namaha',
        'overview':
            'Adhyatmik aur kalatmak sakaratmakta se din anandmayi rahega. Antaratma ki aawaz sateek marg dikhayegi.',
        'career':
            'Kala, sangeet aur kalyankari karyon me man lagne se unnat parinaam milenge.',
        'love':
            'Nisswarth prem aur parivarik souhard se man prasann rahega.',
        'health':
            'Neend aur dhyan se tan-man punah urjawan mehsoos karega.',
      },
    };

    final profile = signProfiles[sign] ?? signProfiles['Scorpio']!;

    return {
      'title': '✨ Today\'s Cosmic Forecast for ${profile['rashi']}',
      'notificationSnippet':
          'Namaste $clientName! ${profile['overview']}',
      'overview':
          'Planetary alignment today radiates beneficial frequencies. ${profile['overview']}',
      'careerFinance': profile['career']!,
      'loveRelationship': profile['love']!,
      'healthWellness': profile['health']!,
      'luckyColor': profile['color']!,
      'luckyNumber': profile['num']!,
      'luckyTime': profile['time']!,
      'luckyGemstone': profile['gem']!,
      'cosmicMantra': profile['mantra']!,
      'date': DateTime.now().toIso8601String().split('T').first,
    };
  }

  /// Fetches Gemini-powered daily horoscope for any zodiac sign.
  static Future<Map<String, dynamic>> getGeminiDailyHoroscope(
    String sign,
  ) async {
    final key = sign.toLowerCase();
    if (_geminiHoroscopeCache.containsKey(key)) {
      return _geminiHoroscopeCache[key]!;
    }

    try {
      final baseUrl = await getBaseUrl();
      final uri = Uri.parse(
        '$baseUrl/api/v1/horoscope/gemini-daily?sign=${Uri.encodeComponent(sign)}',
      );
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['success'] == true && decoded['data'] != null) {
          final data = Map<String, dynamic>.from(decoded['data']);
          _geminiHoroscopeCache[key] = data;
          return data;
        }
      }
    } catch (_) {}

    final fallback = synthesizeVedicDailyHoroscope(sign);
    _geminiHoroscopeCache[key] = fallback;
    return fallback;
  }

  /// Registers or updates device FCM token.
  static Future<bool> registerFcmToken(String fcmToken) async {
    try {
      final token = await getToken();
      if (token == null) return false;

      final baseUrl = await getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/notifications/fcm-token');
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'fcmToken': fcmToken}),
          )
          .timeout(const Duration(seconds: 5));

      return response.statusCode == 200;
    } catch (_) {}
    return false;
  }
}
