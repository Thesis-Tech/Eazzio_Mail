import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:eazzio_mail_mobile/models/auth_user.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/providers/auth_provider.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';
import 'package:eazzio_mail_mobile/screens/compose_screen.dart';
import 'package:eazzio_mail_mobile/screens/inbox_screen.dart';
import 'package:eazzio_mail_mobile/screens/main_navigation_shell.dart';
import 'package:eazzio_mail_mobile/screens/message_detail_screen.dart';
import 'package:eazzio_mail_mobile/screens/settings_screen.dart';
import 'package:eazzio_mail_mobile/services/local_database_service.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/services/offline_sync_engine.dart';
import 'package:eazzio_mail_mobile/services/secure_storage_service.dart';

class _SuccessMailboxService extends MailboxService {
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
  Future<bool> moveThread({
    required String mailboxId,
    required String threadId,
    required String targetFolder,
  }) async =>
      true;

  @override
  Future<bool> snoozeThread({
    required String messageId,
    required String snoozeUntil,
  }) async =>
      true;

  @override
  Future<List<ThreadModel>> fetchThreads({
    required String mailboxId,
    String folderKind = 'inbox',
    int limit = 50,
  }) async =>
      [];

  @override
  Future<Map<String, dynamic>?> fetchStorageQuota() async => {
        'data': {'usedMb': '12 MB', 'quotaMb': '500 MB', 'percentage': 2}
      };
}

void main() {
  group('Bug Fixes Verification Suite', () {
    late AuthProvider authProvider;
    late MailboxProvider mailboxProvider;
    late LocalDatabaseService localDb;
    late OfflineSyncEngine syncEngine;

    const testUser = AuthUser(
      id: 'usr_fix',
      email: 'rahul@eazzio.com',
      displayName: 'Rahul',
      role: 'User',
      mailboxId: 'mbx-primary',
      token: 'dev-token-personal',
    );

    setUp(() {
      authProvider = AuthProvider(SecureStorageService(InMemoryStorage()));
      authProvider.setUserForTesting(testUser);
      localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      final service = _SuccessMailboxService();
      syncEngine = OfflineSyncEngine(localDb: localDb, mailboxService: service);
      mailboxProvider = MailboxProvider(
        mailboxService: service,
        localDb: localDb,
        syncEngine: syncEngine,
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

    testWidgets('MainNavigationShell preserves inbox as active folder on startup', (tester) async {
      await tester.pumpWidget(wrap(const MainNavigationShell()));
      await tester.pumpAndSettle();

      expect(mailboxProvider.currentFolder, 'inbox');
      expect(find.text('Quarterly Security Briefing & Policy'), findsOneWidget);
    });

    testWidgets('ComposeScreen commits pending typed recipient when tapping Send without Enter', (tester) async {
      await tester.pumpWidget(wrap(const ComposeScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('compose_to_input')), 'alice@eazzio.com');
      await tester.enterText(find.byKey(const Key('compose_subject_input')), 'Direct Send Test');
      await tester.enterText(find.byKey(const Key('compose_body_input')), 'Hello Alice');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('send_button')));
      await tester.pumpAndSettle();

      final sent = mailboxProvider.allThreads.where((t) => t.folderKind == 'sent').toList();
      expect(sent.length, 1);
      expect(sent.first.subject, 'Direct Send Test');
    });

    testWidgets('Tapping a draft in Drafts folder opens ComposeScreen with draft data', (tester) async {
      await mailboxProvider.saveDraft(
        draftId: 'draft_test_1',
        to: const ['bob@eazzio.com'],
        subject: 'Saved Draft Title',
        bodyText: 'Draft body text',
      );

      await tester.pumpWidget(wrap(const InboxScreen(folderKind: 'drafts', showBackButton: true)));
      await tester.pumpAndSettle();

      expect(find.text('Saved Draft Title'), findsOneWidget);
      await tester.tap(find.text('Saved Draft Title'));
      await tester.pumpAndSettle();

      expect(find.text('New Message'), findsOneWidget);
      expect(find.text('Saved Draft Title'), findsOneWidget);
    });

    testWidgets('InboxScreen renders dedicated empty states for snoozed and trash', (tester) async {
      await tester.pumpWidget(wrap(const InboxScreen(folderKind: 'snoozed', showBackButton: true)));
      await tester.pumpAndSettle();
      expect(find.text('No snoozed emails'), findsOneWidget);

      await tester.pumpWidget(wrap(const InboxScreen(folderKind: 'trash', showBackButton: true)));
      await tester.pumpAndSettle();
      expect(find.text('Trash is empty'), findsOneWidget);
    });

    testWidgets('MessageDetailScreen updates star icon immediately and appends quick reply', (tester) async {
      final thread = ThreadModel(
        id: 'thread-detail-1',
        mailboxId: 'mbx-primary',
        subject: 'Detail Thread',
        snippet: 'Initial snippet',
        sender: 'partner@eazzio.com',
        lastMessageAt: DateTime.now(),
        isRead: true,
        isStarred: false,
        folderKind: 'inbox',
      );
      mailboxProvider.setThreads([thread]);

      await tester.pumpWidget(wrap(MessageDetailScreen(thread: thread)));
      await tester.pumpAndSettle();

      // Star icon starts as star_border
      expect(find.byIcon(Icons.star_border), findsOneWidget);
      await tester.tap(find.byIcon(Icons.star_border));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star), findsOneWidget);
      expect(mailboxProvider.allThreads.first.isStarred, isTrue);

      // Quick reply appends message to conversation view
      await tester.enterText(find.byType(TextField).last, 'Quick reply works!');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(find.textContaining('Quick reply works!', findRichText: true), findsOneWidget);
    });

    testWidgets('SettingsScreen tiles open interactive bottom sheets', (tester) async {
      await tester.pumpWidget(wrap(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Manage Labels'));
      await tester.pumpAndSettle();
      expect(find.text('Mailbox Labels'), findsOneWidget);
    });
  });
}
