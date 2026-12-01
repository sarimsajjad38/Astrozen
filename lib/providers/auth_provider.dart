import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';
import '../services/astrozen_api_service.dart';

class AuthProvider extends ChangeNotifier {
  static const List<String> _userSpecificPrefKeys = [
    'userId',
    'supabaseUserId',
    'userEmail',
    'userName',
    'avatarUrl',
    'userZodiac',
    'userDob',
    'userTob',
    'userPob',
    'userGender',
    'userNakshatra',
    'hasCompletedHoroscopeProfile',
    'walletMinutes',
    'isSubscribed',
    'subscriptionTier',
    'astrozen_local_notifs',
  ];

  final SupabaseClient? _injectedClient;
  StreamSubscription<AuthState>? _authSub;

  bool _googleInitialized = false;
  bool _isLoading = false;
  bool _profileSyncPending = false;
  String? _lastError;

  Session? _session;
  User? _currentUser;

  String? _userId;
  String? _userEmail;
  String? _userName;
  String? _avatarUrl;
  String? _userZodiac;
  String? _userDob;
  String? _userTob;
  String? _userPob;
  String? _userGender;
  String? _userNakshatra;
  bool _hasCompletedHoroscopeProfile = false;
  int _walletMinutes = 5;
  bool _isSubscribed = false;
  String? _subscriptionTier = 'Free';
  Map<String, dynamic>? _userBirthDetails;

  AuthProvider({SupabaseClient? supabaseClient})
      : _injectedClient = supabaseClient;

  SupabaseClient? get _client {
    if (_injectedClient != null) return _injectedClient;
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isLoggedIn => _session != null && _currentUser != null;
  bool get isLoading => _isLoading;
  bool get profileSyncPending => _profileSyncPending;
  String? get lastError => _lastError;

  Session? get currentSession => _session;
  User? get currentUser => _currentUser;
  String? get accessToken => _session?.accessToken;

  String? get userId => _userId ?? _currentUser?.id;
  String? get supabaseUserId => _currentUser?.id;
  String? get userEmail => _userEmail ?? _currentUser?.email;
  String? get userName => _userName;
  String? get avatarUrl => _avatarUrl;
  String? get userZodiac => _userZodiac;
  String? get userDob => _userDob;
  String? get userTob => _userTob;
  String? get userPob => _userPob;
  String? get userGender => _userGender;
  String? get userNakshatra => _userNakshatra;
  bool get hasCompletedHoroscopeProfile => _hasCompletedHoroscopeProfile;
  int get walletMinutes => _walletMinutes;
  bool get isSubscribed => _isSubscribed;
  String? get subscriptionTier => _subscriptionTier;
  Map<String, dynamic>? get userBirthDetails => _userBirthDetails;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    await _loadCachedProfile(prefs);

    final client = _client;
    if (client != null) {
      await _authSub?.cancel();
      _authSub = client.auth.onAuthStateChange.listen(_handleAuthStateChange);

      var session = client.auth.currentSession;
      if (session != null && session.isExpired) {
        try {
          final refreshed = await client.auth.refreshSession();
          session = refreshed.session;
        } catch (_) {
          session = null;
        }
      }

      _session = session;
      _currentUser = session?.user ?? client.auth.currentUser;

      if (_session != null && _currentUser != null) {
        _userEmail = _currentUser!.email;
        _extractMetadataFromSupabaseUser(_currentUser!);
        await prefs.setString('supabaseUserId', _currentUser!.id);
        if (_userEmail != null) {
          await prefs.setString('userEmail', _userEmail!);
        }
        notifyListeners();
        unawaited(syncBackendProfile());
        return;
      }
    }

    _session = null;
    _currentUser = null;
    notifyListeners();
  }

  void _extractMetadataFromSupabaseUser(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final metaName =
        (meta['full_name'] ?? meta['name'])?.toString().trim();
    final metaAvatar =
        (meta['avatar_url'] ?? meta['picture'])?.toString().trim();
    if ((_userName == null || _userName!.isEmpty) &&
        metaName != null &&
        metaName.isNotEmpty) {
      _userName = metaName;
    }
    if ((_avatarUrl == null || _avatarUrl!.isEmpty) &&
        metaAvatar != null &&
        metaAvatar.isNotEmpty) {
      _avatarUrl = metaAvatar;
    }
  }

  Future<void> _loadCachedProfile(SharedPreferences prefs) async {
    _userId = prefs.getString('userId');
    _userEmail = prefs.getString('userEmail');
    _userName = prefs.getString('userName');
    _avatarUrl = prefs.getString('avatarUrl');
    _userZodiac = prefs.getString('userZodiac');
    _userDob = prefs.getString('userDob');
    _userTob = prefs.getString('userTob');
    _userPob = prefs.getString('userPob');
    _userGender = prefs.getString('userGender');
    _userNakshatra = prefs.getString('userNakshatra');
    _hasCompletedHoroscopeProfile =
        prefs.getBool('hasCompletedHoroscopeProfile') ??
            (_userDob != null && _userDob!.isNotEmpty);
    _walletMinutes = prefs.getInt('walletMinutes') ?? 5;
    _isSubscribed = prefs.getBool('isSubscribed') ?? false;
    _subscriptionTier = prefs.getString('subscriptionTier') ?? 'Free';

    if (_userDob != null && _userDob!.isNotEmpty) {
      _userBirthDetails = {
        'name': _userName,
        'dob': _userDob,
        'tob': _userTob,
        'pob': _userPob,
        'gender': _userGender,
        'zodiac': _userZodiac,
        'nakshatra': _userNakshatra,
      };
    }
  }

  void _handleAuthStateChange(AuthState data) {
    final event = data.event;
    _session = data.session;
    _currentUser = data.session?.user;

    switch (event) {
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.tokenRefreshed:
      case AuthChangeEvent.userUpdated:
        _userEmail = _currentUser?.email;
        if (_currentUser != null) {
          _extractMetadataFromSupabaseUser(_currentUser!);
        }
        if (event == AuthChangeEvent.signedIn) {
          unawaited(syncBackendProfile());
        }
        notifyListeners();
        break;
      case AuthChangeEvent.signedOut:
        _clearInMemoryUserState();
        notifyListeners();
        break;
      default:
        notifyListeners();
        break;
    }
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: SupabaseConfig.googleWebClientId.trim(),
    );
    _googleInitialized = true;
  }

  /// Launches Google OAuth account selection, obtains the Google ID token,
  /// exchanges it with Supabase Auth, and syncs the user with the AstroZen backend.
  ///
  /// Returns `true` when sign-in succeeds, `false` when cancelled by the user.
  /// Throws [AuthException] on configuration, network, or token errors.
  Future<bool> signInWithGoogle() async {
    if (_isLoading) return false;

    final client = _client;
    if (client == null) {
      throw const AuthException(
        'Supabase is not configured. Provide SUPABASE_URL and SUPABASE_ANON_KEY.',
      );
    }

    if (SupabaseConfig.googleWebClientId.trim().isEmpty) {
      throw const AuthException(
        'Google OAuth is not configured. Provide GOOGLE_WEB_CLIENT_ID in env.json.',
      );
    }

    _setLoading(true);
    _lastError = null;

    try {
      await _ensureGoogleSignInInitialized();

      // Clear any stale cached Google account so account switching works reliably
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}

      final GoogleSignInAccount googleUser;
      try {
        googleUser = await GoogleSignIn.instance.authenticate();
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled) {
          return false;
        }
        _lastError = e.description ?? 'Google sign-in failed (${e.code.name}).';
        throw AuthException(_lastError!);
      }

      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthException(
          'Google sign-in did not return an ID token. Verify GOOGLE_WEB_CLIENT_ID.',
        );
      }

      String? googleAccessToken;
      try {
        final authorization = await googleUser.authorizationClient
            .authorizationForScopes(['email', 'profile']);
        googleAccessToken = authorization?.accessToken;
      } catch (_) {
        // accessToken is optional for Supabase signInWithIdToken when idToken is present
      }

      final response = await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: googleAccessToken,
      );

      if (response.session == null || response.user == null) {
        throw const AuthException(
          'Supabase failed to create an authenticated session.',
        );
      }

      _session = response.session;
      _currentUser = response.user;
      _userEmail = response.user!.email ?? googleUser.email;
      _userName = (googleUser.displayName?.trim().isNotEmpty == true)
          ? googleUser.displayName!.trim()
          : _userName;
      _avatarUrl = (googleUser.photoUrl?.trim().isNotEmpty == true)
          ? googleUser.photoUrl!.trim()
          : _avatarUrl;
      _extractMetadataFromSupabaseUser(response.user!);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('supabaseUserId', response.user!.id);
      if (_userEmail != null) {
        await prefs.setString('userEmail', _userEmail!);
      }
      if (_userName != null) {
        await prefs.setString('userName', _userName!);
      }
      if (_avatarUrl != null) {
        await prefs.setString('avatarUrl', _avatarUrl!);
      }

      notifyListeners();

      await syncBackendProfile(
        displayName: _userName,
        avatarUrl: _avatarUrl,
      );

      return true;
    } on AuthException catch (e) {
      _lastError = e.message;
      rethrow;
    } catch (_) {
      _lastError =
          'Network or authentication error during Google sign-in. Please retry.';
      throw AuthException(_lastError!);
    } finally {
      _setLoading(false);
    }
  }

  Future<Session?> refreshSession() async {
    final client = _client;
    if (client == null) return null;

    try {
      final res = await client.auth.refreshSession();
      _session = res.session;
      _currentUser = res.user ?? res.session?.user;
      notifyListeners();
      return _session;
    } catch (_) {
      _lastError = 'Session expired. Please sign in with Google again.';
      return null;
    }
  }

  Future<bool> refreshBackendProfile() => syncBackendProfile();

  Future<bool> syncBackendProfile({
    String? displayName,
    String? zodiacSign,
    String? avatarUrl,
  }) async {
    if (!isLoggedIn) return false;

    try {
      final profile = await AstrozenApiService.syncUserProfile(
        displayName: displayName ?? _userName,
        zodiacSign: zodiacSign ?? _userZodiac,
        avatarUrl: avatarUrl ?? _avatarUrl,
      );
      if (profile != null) {
        await _applyUserData(profile);
        _profileSyncPending = false;
        notifyListeners();
        return true;
      }
      _profileSyncPending = true;
      notifyListeners();
      return false;
    } catch (_) {
      _profileSyncPending = true;
      notifyListeners();
      return false;
    }
  }

  Future<void> _applyUserData(Map<String, dynamic> data) async {
    _userId = data['id'] as String?;
    if (data['email'] != null) _userEmail = data['email'] as String;
    if (data['displayName'] != null &&
        (data['displayName'] as String).trim().isNotEmpty) {
      _userName = data['displayName'] as String;
    }
    if (data['avatarUrl'] != null &&
        (data['avatarUrl'] as String).trim().isNotEmpty) {
      _avatarUrl = data['avatarUrl'] as String;
    }
    if (data['zodiacSign'] != null &&
        (data['zodiacSign'] as String).trim().isNotEmpty) {
      _userZodiac = data['zodiacSign'] as String;
    }
    if (data['walletMinutes'] != null) {
      _walletMinutes = (data['walletMinutes'] as num).toInt();
    }
    if (data['isSubscribed'] != null) {
      _isSubscribed = data['isSubscribed'] as bool;
    }
    if (data['subscriptionTier'] != null) {
      _subscriptionTier = data['subscriptionTier'] as String;
    }

    final prefs = await SharedPreferences.getInstance();
    if (_userId != null) await prefs.setString('userId', _userId!);
    if (_userEmail != null) await prefs.setString('userEmail', _userEmail!);
    if (_userName != null) await prefs.setString('userName', _userName!);
    if (_avatarUrl != null) await prefs.setString('avatarUrl', _avatarUrl!);
    if (_userZodiac != null) await prefs.setString('userZodiac', _userZodiac!);
    await prefs.setInt('walletMinutes', _walletMinutes);
    await prefs.setBool('isSubscribed', _isSubscribed);
    if (_subscriptionTier != null) {
      await prefs.setString('subscriptionTier', _subscriptionTier!);
    }

    notifyListeners();
  }

  Future<void> updateProfile({String? name, String? zodiac}) async {
    final prefs = await SharedPreferences.getInstance();
    if (name != null) {
      _userName = name.trim();
      await prefs.setString('userName', _userName!);
    }
    if (zodiac != null) {
      _userZodiac = zodiac.trim();
      await prefs.setString('userZodiac', _userZodiac!);
    }
    notifyListeners();

    await AstrozenApiService.updateUserProfile(
      displayName: _userName,
      zodiacSign: _userZodiac,
    );
  }

  Future<void> setUserBirthDetails(Map<String, dynamic> details) async {
    _userBirthDetails = details;
    _userZodiac = details['zodiac'] as String?;
    final prefs = await SharedPreferences.getInstance();
    if (_userZodiac != null) {
      await prefs.setString('userZodiac', _userZodiac!);
    }
    notifyListeners();

    if (_userZodiac != null) {
      await AstrozenApiService.updateUserProfile(zodiacSign: _userZodiac);
    }
  }

  Future<void> saveHoroscopeProfile({
    required String name,
    required String dob,
    required String tob,
    required String pob,
    required String gender,
    required String zodiac,
    String? nakshatra,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _userName = name.trim();
    _userDob = dob.trim();
    _userTob = tob.trim();
    _userPob = pob.trim();
    _userGender = gender.trim();
    _userZodiac = zodiac.trim();
    _userNakshatra = nakshatra?.trim();
    _hasCompletedHoroscopeProfile = true;

    await prefs.setString('userName', _userName!);
    await prefs.setString('userDob', _userDob!);
    await prefs.setString('userTob', _userTob!);
    await prefs.setString('userPob', _userPob!);
    await prefs.setString('userGender', _userGender!);
    await prefs.setString('userZodiac', _userZodiac!);
    if (_userNakshatra != null) {
      await prefs.setString('userNakshatra', _userNakshatra!);
    }
    await prefs.setBool('hasCompletedHoroscopeProfile', true);

    _userBirthDetails = {
      'name': _userName,
      'dob': _userDob,
      'tob': _userTob,
      'pob': _userPob,
      'gender': _userGender,
      'zodiac': _userZodiac,
      'nakshatra': _userNakshatra,
    };

    notifyListeners();

    await AstrozenApiService.updateUserProfile(
      displayName: _userName,
      zodiacSign: _userZodiac,
    );
  }

  Future<void> creditSubscription(int minutes, String tier) async {
    _walletMinutes += minutes;
    _isSubscribed = true;
    _subscriptionTier = tier;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('walletMinutes', _walletMinutes);
    await prefs.setBool('isSubscribed', true);
    await prefs.setString('subscriptionTier', tier);
    notifyListeners();
  }

  Future<bool> deductWalletMinutes(int minutes) async {
    if (_walletMinutes < minutes) return false;
    _walletMinutes -= minutes;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('walletMinutes', _walletMinutes);
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    if (_googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }

    final client = _client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {}
    }

    final prefs = await SharedPreferences.getInstance();
    for (final key in _userSpecificPrefKeys) {
      await prefs.remove(key);
    }

    _clearInMemoryUserState();
    notifyListeners();
  }

  void _clearInMemoryUserState() {
    _session = null;
    _currentUser = null;
    _userId = null;
    _userEmail = null;
    _userName = null;
    _avatarUrl = null;
    _userZodiac = null;
    _userDob = null;
    _userTob = null;
    _userPob = null;
    _userGender = null;
    _userNakshatra = null;
    _hasCompletedHoroscopeProfile = false;
    _walletMinutes = 5;
    _isSubscribed = false;
    _subscriptionTier = 'Free';
    _userBirthDetails = null;
    _profileSyncPending = false;
    _lastError = null;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
