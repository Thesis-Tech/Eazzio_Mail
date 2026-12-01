import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/main.dart';
import 'package:eazzio_mail_mobile/services/secure_storage_service.dart';
import 'package:eazzio_mail_mobile/providers/auth_provider.dart';

void main() {
  group('TASK-025: Mobile Widget & Navigation Tests', () {
    late InMemoryStorage storage;
    late SecureStorageService storageService;
    late AuthProvider authProvider;

    setUp(() {
      storage = InMemoryStorage();
      storageService = SecureStorageService(storage);
      authProvider = AuthProvider(storageService);
    });

    testWidgets('should render SplashScreen with Eazzio brand elements', (WidgetTester tester) async {
      await tester.pumpWidget(EazzioMailApp(authProvider: authProvider));
      await tester.pump();

      expect(find.text('Eazzio Mail'), findsOneWidget);
      expect(find.text('Privacy-First Email Infrastructure'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('should navigate to LoginScreen and render credentials form', (WidgetTester tester) async {
      await tester.pumpWidget(EazzioMailApp(authProvider: authProvider));
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('v1.0.0 · Powered by Eazzio Technologies Pvt Ltd'), findsOneWidget);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
      expect(find.byKey(const Key('password_field')), findsOneWidget);
      expect(find.byKey(const Key('login_button')), findsOneWidget);
    });

    testWidgets('should execute login flow and transition to MainNavigationShell', (WidgetTester tester) async {
      await tester.pumpWidget(EazzioMailApp(authProvider: authProvider));
      await tester.pumpAndSettle();

      // Enter valid credentials
      await tester.enterText(find.byKey(const Key('email_field')), 'rahul@eazzio.com');
      await tester.enterText(find.byKey(const Key('password_field')), 'secret123');

      // Tap Sign In
      await tester.tap(find.byKey(const Key('login_button')));
      await tester.pumpAndSettle();

      // Verify InboxScreen inside MainNavigationShell is rendered with Compose FAB & bottom tabs
      expect(find.text('Inbox'), findsWidgets);
      expect(find.byKey(const Key('compose_fab')), findsWidgets);
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('should log out from Profile (MoreScreen) back to LoginScreen', (WidgetTester tester) async {
      await tester.pumpWidget(EazzioMailApp(authProvider: authProvider));
      await tester.pumpAndSettle();

      // Login first
      await tester.tap(find.byKey(const Key('login_button')));
      await tester.pumpAndSettle();

      // Navigate to Profile tab
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      // Scroll down to Log Out button in MoreScreen
      final logoutButton = find.byKey(const Key('more_logout_button'));
      await tester.ensureVisible(logoutButton);
      await tester.pumpAndSettle();

      expect(logoutButton, findsOneWidget);

      // Tap Log Out
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      // Confirmation dialog appears
      expect(find.byKey(const Key('confirm_logout_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_logout_button')));
      await tester.pumpAndSettle();

      // Verify returned to LoginScreen
      expect(find.text('Welcome Back'), findsOneWidget);
    });
  });
}
