import 'package:astrozen/core/config/supabase_config.dart';
import 'package:astrozen/providers/auth_provider.dart';
import 'package:astrozen/screens/auth/auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1 — Email Validation & Config', () {
    test('normalizeEmail trims and lowercases email', () {
      expect(
        AuthProvider.normalizeEmail('  User.Name+Astro@Example.COM  '),
        'user.name+astro@example.com',
      );
    });

    test('isValidEmail rejects empty and malformed emails', () {
      expect(AuthProvider.isValidEmail(''), isFalse);
      expect(AuthProvider.isValidEmail('   '), isFalse);
      expect(AuthProvider.isValidEmail('notanemail'), isFalse);
      expect(AuthProvider.isValidEmail('user@'), isFalse);
      expect(AuthProvider.isValidEmail('@domain.com'), isFalse);
      expect(AuthProvider.isValidEmail('9876543210'), isFalse);
    });

    test('isValidEmail accepts valid emails', () {
      expect(AuthProvider.isValidEmail('seeker@gmail.com'), isTrue);
      expect(AuthProvider.isValidEmail('  Astro.User@Domain.co.in '), isTrue);
    });

    test('SupabaseConfig does not hardcode production secrets', () {
      expect(SupabaseConfig.supabaseAnonKey, isEmpty);
      expect(SupabaseConfig.supabaseUrl, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
    });
  });

  group('Phase 1 — AuthProvider State & Logout', () {
    test('init does not create guest account when no Supabase session exists',
        () async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider();
      await auth.init();

      expect(auth.isLoggedIn, isFalse);
      expect(auth.currentSession, isNull);
      expect(auth.currentUser, isNull);
      expect(auth.userId, isNull);
    });

    test('sendEmailOtp throws AuthException on invalid email', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider();
      await expectLater(
        () => auth.sendEmailOtp('invalid-email'),
        throwsA(isA<AuthException>()),
      );
    });

    test('verifyEmailOtp rejects non-6-digit OTP', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider();
      await expectLater(
        () => auth.verifyEmailOtp(email: 'user@example.com', otp: '123'),
        throwsA(isA<AuthException>()),
      );
    });

    test('logout clears user-specific keys while preserving app settings',
        () async {
      SharedPreferences.setMockInitialValues({
        'userId': 'user-123',
        'userEmail': 'seeker@example.com',
        'userName': 'Sarin',
        'jwt_token': 'stale-token',
        'api_base_url': 'https://custom-backend.example.com',
        'app_theme_mode': 'dark',
      });

      final auth = AuthProvider();
      await auth.init();
      await auth.logout();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('userId'), isNull);
      expect(prefs.getString('userEmail'), isNull);
      expect(prefs.getString('userName'), isNull);
      expect(prefs.getString('jwt_token'), isNull);

      // Non-user settings must remain intact
      expect(
        prefs.getString('api_base_url'),
        'https://custom-backend.example.com',
      );
      expect(prefs.getString('app_theme_mode'), 'dark');
      expect(auth.isLoggedIn, isFalse);
    });
  });

  group('Phase 1 — AuthScreen UI & Validation', () {
    testWidgets('shows validation error on empty or invalid email',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider();
      await auth.init();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: const MaterialApp(
            home: AuthScreen(),
          ),
        ),
      );

      // Empty email submit
      await tester.tap(find.text('Send Verification Code'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Please enter your email address'), findsOneWidget);

      // Invalid email submit
      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. seeker@gmail.com'),
        'invalid-email',
      );
      await tester.tap(find.text('Send Verification Code'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Please enter a valid email address'), findsOneWidget);
    });
  });
}
