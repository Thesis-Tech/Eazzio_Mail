import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eazzio_mail_mobile/models/attachment_item.dart';
import 'package:eazzio_mail_mobile/models/auth_user.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/providers/auth_provider.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';
import 'package:eazzio_mail_mobile/screens/compose_screen.dart';
import 'package:eazzio_mail_mobile/screens/inbox_screen.dart';
import 'package:eazzio_mail_mobile/screens/login_screen.dart';
import 'package:eazzio_mail_mobile/screens/main_navigation_shell.dart';
import 'package:eazzio_mail_mobile/screens/more_screen.dart';
import 'package:eazzio_mail_mobile/screens/settings_screen.dart';
import 'package:eazzio_mail_mobile/services/attachment_service.dart';
import 'package:eazzio_mail_mobile/services/local_database_service.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/services/mailto_intent_service.dart';
import 'package:eazzio_mail_mobile/services/offline_sync_engine.dart';
import 'package:eazzio_mail_mobile/services/secure_storage_service.dart';
import 'package:eazzio_mail_mobile/services/websocket_service.dart';

class _StubMailboxService extends MailboxService {
  _StubMailboxService({super.token, super.userEmail});

  @override
  Future<List<ThreadModel>> fetchThreads({
    required String mailboxId,
    String folderKind = 'inbox',
    int limit = 50,
  }) async =>
      [];

  @override
  Future<bool> sendMessage({
    required List<String> to,
    List<String> cc = const [],
    List<String> bcc = const [],
    required String subject,
    required String bodyText,
    String? bodyHtml,
    List<String> attachments = const [],
  }) async =>
      true;

  @override
  Future<bool> updateThreadFlags({
    required String mailboxId,
    required String threadId,
    bool? isRead,
    bool? isStarred,
  }) async =>
      true;

  @override
  Future<Map<String, dynamic>?> fetchStorageQuota() async => {
        'data': {'usedMb': '8 MB', 'quotaMb': '500 MB', 'percentage': 2},
      };
}

void main() {
  group('A1-A6 Feature Suite', () {
    late AuthProvider authProvider;
    late LocalDatabaseService localDb;
    late MobileWebSocketService wsService;
    late MailboxProvider mailboxProvider;

    const testUser = AuthUser(
      id: 'usr-a16',
      email: 'rahul@eazzio.com',
      displayName: 'Rahul',
      role: 'User',
      mailboxId: 'mbx-a16',
      token: 'jwt-real-token-123',
    );

    setUp(() {
      authProvider = AuthProvider(SecureStorageService(InMemoryStorage()));
      authProvider.setUserForTesting(testUser);
      localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      wsService = MobileWebSocketService(token: testUser.token);
      final service = _StubMailboxService(token: testUser.token, userEmail: testUser.email);
      mailboxProvider = MailboxProvider(
        mailboxService: service,
        wsService: wsService,
        localDb: localDb,
        syncEngine: OfflineSyncEngine(localDb: localDb, mailboxService: service),
      );
      mailboxProvider.updateAuth(
        token: testUser.token,
        userEmail: testUser.email,
        mailboxId: testUser.mailboxId,
      );
    });

    tearDown(() {
      mailboxProvider.dispose();
    });

    Widget wrap(Widget child) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider<MailboxProvider>.value(value: mailboxProvider),
        ],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('A1: MainNavigationShell auto-connects WebSocket and renders HeadsUpNotificationBanner',
        (tester) async {
      await tester.pumpWidget(wrap(const MainNavigationShell()));
      await tester.pumpAndSettle();

      expect(wsService.connectedMailboxId, 'mbx-a16');
      expect(find.byKey(const Key('heads_up_banner')), findsNothing);

      wsService.simulateIncomingEvent({
        'type': 'MAIL_ACCEPTED',
        'payload': {
          'id': 'th-banner-1',
          'mailboxId': 'mbx-a16',
          'subject': 'Urgent Server Alert',
          'snippet': 'Deployment passed all health checks.',
          'sender': 'ops@eazzio.com',
          'lastMessageAt': DateTime.now().toIso8601String(),
          'isRead': false,
        },
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('heads_up_banner')), findsOneWidget);
      expect(find.text('Urgent Server Alert'), findsWidgets);

      await tester.tap(find.text('Mark Read'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('heads_up_banner')), findsNothing);
      final updated = mailboxProvider.allThreads.firstWhere((t) => t.id == 'th-banner-1');
      expect(updated.isRead, isTrue);
    });

    testWidgets('A2: Draft restores To/Cc/Bcc/Attachments and Compose auto-appends Signature',
        (tester) async {
      await mailboxProvider.saveDraft(
        draftId: 'draft_full_1',
        to: const ['alice@eazzio.com'],
        cc: const ['bob@eazzio.com'],
        bcc: const ['audit@eazzio.com'],
        subject: 'Contract Draft',
        bodyText: 'Please review attached.',
        attachments: const ['contract.pdf'],
        attachmentItems: [
          AttachmentItem(id: 'att_1', name: 'contract.pdf', sizeBytes: 2048),
        ],
      );

      await tester.pumpWidget(wrap(const ComposeScreen(initialDraftId: 'draft_full_1')));
      await tester.pumpAndSettle();

      expect(find.text('alice@eazzio.com'), findsOneWidget);
      expect(find.text('bob@eazzio.com'), findsOneWidget);
      expect(find.text('audit@eazzio.com'), findsOneWidget);
      expect(find.text('contract.pdf'), findsOneWidget);

      await mailboxProvider.setEmailSignature(
        signature: 'Best,\nRahul',
        enabled: true,
      );

      await tester.pumpWidget(wrap(const ComposeScreen(key: Key('fresh_compose_sig'))));
      await tester.pumpAndSettle();

      expect(find.textContaining('-- \nBest,\nRahul'), findsOneWidget);
    });

    test('A3: AuthProvider supports live JWT response, 401 rejection, registration, and reset',
        () async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['password'] == 'wrong') {
            return http.Response(jsonEncode({'error': 'Invalid credentials'}), 401);
          }
          if (body['password'] == 'nested-error') {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'AUTH_FAILED',
                  'message': 'Wrong password or account not found.',
                },
              }),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'token': 'eyJ.live.jwt',
              'user': {
                'id': 'u-live-1',
                'email': body['email'],
                'displayName': 'Live Rahul',
                'mailboxId': 'mbx-live-1',
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/auth/register')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'token': 'eyJ.reg.jwt',
              'user': {
                'id': 'u-reg-1',
                'email': body['email'],
                'displayName': body['displayName'],
                'mailboxId': 'mbx-reg-1',
              },
            }),
            201,
          );
        }
        if (request.url.path.endsWith('/auth/forgot-password')) {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response('Not found', 404);
      });

      final storage = SecureStorageService(InMemoryStorage());
      final liveAuth = AuthProvider(storage, mockClient, 'https://api.eazzio.test');

      final failLogin = await liveAuth.login('rahul@eazzio.com', 'wrong');
      expect(failLogin, isFalse);
      expect(liveAuth.errorMessage, 'Invalid credentials');

      final nestedFail = await liveAuth.login('rahul@eazzio.com', 'nested-error');
      expect(nestedFail, isFalse);
      expect(liveAuth.errorMessage, 'Wrong password or account not found.');

      final okLogin = await liveAuth.login('rahul@eazzio.com', 'secret123');
      expect(okLogin, isTrue);
      expect(liveAuth.currentUser?.token, 'eyJ.live.jwt');

      final okReg = await liveAuth.register(
        displayName: 'Priya',
        email: 'priya@eazzio.com',
        password: 'password123',
      );
      expect(okReg, isTrue);
      expect(liveAuth.currentUser?.token, 'eyJ.reg.jwt');

      final resetMsg = await liveAuth.requestPasswordReset('priya@eazzio.com');
      expect(resetMsg, contains('priya@eazzio.com'));
    });

    testWidgets('A3: LoginScreen toggles Create Account and opens Reset Password sheet',
        (tester) async {
      await tester.pumpWidget(wrap(const LoginScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('forgot_password_button')));
      await tester.pumpAndSettle();
      expect(find.text('Reset Password'), findsOneWidget);
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('toggle_auth_mode_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('register_name_field')), findsOneWidget);
      expect(find.text('Create Account'), findsWidgets);
    });

    testWidgets('A4: SettingsScreen persists custom labels & blocked senders and updates InboxScreen',
        (tester) async {
      mailboxProvider.setThreads([
        ThreadModel(
          id: 't-keep',
          mailboxId: 'mbx-a16',
          subject: 'Important Project',
          snippet: 'Keep visible',
          sender: 'teammate@eazzio.com',
          lastMessageAt: DateTime.now(),
        ),
        ThreadModel(
          id: 't-spam',
          mailboxId: 'mbx-a16',
          subject: 'Blocked Promo',
          snippet: 'Should be hidden',
          sender: 'spammer@bad.com',
          lastMessageAt: DateTime.now(),
        ),
      ]);

      await tester.pumpWidget(wrap(const SettingsScreen()));
      await tester.pumpAndSettle();

      // Add custom label
      await tester.tap(find.text('Manage Labels'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('add_label_input')), 'Finance');
      await tester.tap(find.byKey(const Key('add_label_button')));
      await tester.pumpAndSettle();
      expect(mailboxProvider.customLabels, contains('Finance'));

      // Close sheet
      Navigator.of(tester.element(find.byKey(const Key('add_label_input')))).pop();
      await tester.pumpAndSettle();

      // Block sender
      await tester.tap(find.text('Security & Blocked Addresses'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('block_sender_input')), 'spammer@bad.com');
      await tester.tap(find.byKey(const Key('block_sender_button')));
      await tester.pumpAndSettle();
      expect(mailboxProvider.blockedSenders, contains('spammer@bad.com'));

      // Render InboxScreen and verify custom label chip & blocked thread filtered
      await tester.pumpWidget(wrap(const InboxScreen(folderKind: 'inbox')));
      await tester.pumpAndSettle();
      expect(find.text('Finance'), findsOneWidget);
      expect(find.text('Important Project'), findsOneWidget);
      expect(find.text('Blocked Promo'), findsNothing);
    });

    test('A5: MailtoIntentService parses mailto URI and AttachmentService uploads multipart',
        () async {
      final parsed = MailtoIntentService.parseMailtoUri(
        'mailto:alice@eazzio.com,bob@eazzio.com?subject=Meeting%20Notes&body=Hello%20Team&cc=carol@eazzio.com&bcc=sec@eazzio.com',
      );
      expect(parsed, isNotNull);
      expect(parsed!.to, ['alice@eazzio.com', 'bob@eazzio.com']);
      expect(parsed.cc, ['carol@eazzio.com']);
      expect(parsed.bcc, ['sec@eazzio.com']);
      expect(parsed.subject, 'Meeting Notes');
      expect(parsed.body, 'Hello Team');

      String? capturedAuth;
      final mockClient = MockClient((request) async {
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'data': {
              'id': 'att-remote-1',
              'url': 'https://cdn.eazzio.test/files/report.pdf',
            },
          }),
          201,
        );
      });

      final service = AttachmentService();
      final item = AttachmentItem(id: 'local-1', name: 'report.pdf', sizeBytes: 1024);
      final uploaded = await service.uploadAttachmentMultipart(
        item,
        uploadUrl: 'https://api.eazzio.test/api/attachments/upload',
        token: 'jwt-upload-99',
        client: mockClient,
      );

      expect(capturedAuth, 'Bearer jwt-upload-99');
      expect(uploaded, isNotNull);
      expect(uploaded!.url, 'https://cdn.eazzio.test/files/report.pdf');
      expect(uploaded.isUploading, isFalse);
    });

    testWidgets('A6: Wide-screen InboxScreen renders two-pane split layout', (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      mailboxProvider.setThreads([
        ThreadModel(
          id: 't-wide-1',
          mailboxId: 'mbx-a16',
          subject: 'Tablet Split-Pane Subject',
          snippet: 'Split pane body preview',
          sender: 'lead@eazzio.com',
          lastMessageAt: DateTime.now(),
        ),
      ]);

      await tester.pumpWidget(wrap(const InboxScreen(folderKind: 'inbox')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reply_button')), findsOneWidget);
      expect(find.byKey(const Key('forward_button')), findsOneWidget);
    });

    testWidgets('New registered account starts with empty inbox (no demo showcase messages)',
        (tester) async {
      await authProvider.enterDemoMode();
      final demoUser = authProvider.currentUser!;
      mailboxProvider.updateAuth(
        token: demoUser.token,
        userEmail: demoUser.email,
        mailboxId: demoUser.mailboxId,
      );

      await tester.pumpWidget(wrap(const InboxScreen(key: Key('demo_inbox'))));
      await tester.pumpAndSettle();
      expect(find.text('Quarterly Security Briefing & Policy'), findsOneWidget);

      await authProvider.logout();
      mailboxProvider.clearSession();

      final registered = await tester.runAsync(() => authProvider.register(
            displayName: 'Brand New User',
            email: 'freshuser@eazzio.com',
            password: 'password123',
          ));
      expect(registered, isTrue);
      final newUser = authProvider.currentUser!;
      expect(newUser.isDemoUser, isFalse);

      mailboxProvider.updateAuth(
        token: newUser.token,
        userEmail: newUser.email,
        mailboxId: newUser.mailboxId,
      );

      await tester.pumpWidget(wrap(const InboxScreen(key: Key('fresh_account_inbox'))));
      await tester.pumpAndSettle();

      expect(mailboxProvider.allThreads, isEmpty);
      expect(find.text('Quarterly Security Briefing & Policy'), findsNothing);
    });

    test('Legacy non-demo session on mbx-primary migrates off legacy shared mailbox on restore',
        () async {
      final storage = SecureStorageService(InMemoryStorage());
      await storage.saveUser(const AuthUser(
        id: 'usr-legacy',
        email: 'newacct@eazzio.com',
        displayName: 'New Account',
        role: 'User',
        mailboxId: 'mbx-primary',
        token: 'jwt-real-999',
      ));

      await localDb.saveThreads([
        ThreadModel(
          id: 'legacy-sent',
          mailboxId: 'mbx-primary',
          subject: 'Old Sent',
          snippet: 'Should not appear',
          sender: 'me',
          lastMessageAt: DateTime.now(),
          folderKind: 'sent',
        ),
        ThreadModel(
          id: 'legacy-draft',
          mailboxId: 'mbx-primary',
          subject: 'Old Draft',
          snippet: 'Should not appear',
          sender: 'Draft',
          lastMessageAt: DateTime.now(),
          folderKind: 'drafts',
        ),
      ]);

      final restoredAuth = AuthProvider(storage);
      await restoredAuth.restoreSession();

      expect(restoredAuth.currentUser?.mailboxId, isNot('mbx-primary'));
      expect(restoredAuth.currentUser?.mailboxId, 'mbx_newacct_eazzio_com');

      final migratedMailbox = MailboxProvider(
        localDb: localDb,
        mailboxService: _StubMailboxService(),
      );
      await migratedMailbox.loadThreads(mailboxId: restoredAuth.currentUser!.mailboxId);
      expect(migratedMailbox.allThreads, isEmpty);
    });

    testWidgets('MoreScreen renders Stay connected without blue heart emoji', (tester) async {
      await tester.pumpWidget(wrap(const MoreScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Stay connected'), findsOneWidget);
      expect(find.text('💙'), findsNothing);
    });
  });
}
