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

  group('Google OAuth Config', () {
    test('SupabaseConfig does not hardcode production secrets', () {
      expect(SupabaseConfig.supabaseAnonKey, isEmpty);
      expect(SupabaseConfig.supabaseUrl, isEmpty);
      expect(SupabaseConfig.googleWebClientId, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
      expect(SupabaseConfig.isGoogleOAuthConfigured, isFalse);
    });
  });

  group('AuthProvider Google OAuth State & Logout', () {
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

    test('signInWithGoogle throws AuthException when Supabase is unconfigured',
        () async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider();
      await expectLater(
        () => auth.signInWithGoogle(),
        throwsA(isA<AuthException>()),
      );
    });

    test('logout clears user-specific keys while preserving app settings',
        () async {
      SharedPreferences.setMockInitialValues({
        'userId': 'user-123',
        'userEmail': 'seeker@example.com',
        'userName': 'Sarin',
        'avatarUrl': 'https://lh3.googleusercontent.com/a/example',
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
      expect(prefs.getString('avatarUrl'), isNull);

      // Non-user settings must remain intact
      expect(
        prefs.getString('api_base_url'),
        'https://custom-backend.example.com',
      );
      expect(prefs.getString('app_theme_mode'), 'dark');
      expect(auth.isLoggedIn, isFalse);
    });
  });

  group('AuthScreen UI — Google OAuth Only', () {
    testWidgets('shows ONLY Continue with Google and no email/password/guest',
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

      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Send Verification Code'), findsNothing);
      expect(find.text('Skip for now · Explore as Guest'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    });
  });
}
