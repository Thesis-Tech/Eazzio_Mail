import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/models/pending_action.dart';
import 'package:eazzio_mail_mobile/services/local_database_service.dart';
import 'package:eazzio_mail_mobile/services/offline_sync_engine.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/services/push_notification_service.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';
import 'package:eazzio_mail_mobile/widgets/heads_up_notification_banner.dart';

class MockMailboxService extends MailboxService {
  final List<String> updatedThreadIds = [];
  final List<String> movedThreadIds = [];
  bool shouldSucceed = true;

  @override
  Future<bool> updateThreadFlags({
    required String mailboxId,
    required String threadId,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (!shouldSucceed) return false;
    updatedThreadIds.add(threadId);
    return true;
  }

  @override
  Future<bool> moveThread({
    required String mailboxId,
    required String threadId,
    required String targetFolder,
  }) async {
    if (!shouldSucceed) return false;
    movedThreadIds.add(threadId);
    return true;
  }
}

void main() {
  group('Two-Way Offline Sync Engine & Replay Queue Tests (Step 7)', () {
    test('Offline actions are enqueued into pending_actions_queue when offline', () async {
      final localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      final mockService = MockMailboxService();
      final syncEngine = OfflineSyncEngine(localDb: localDb, mailboxService: mockService);

      syncEngine.setOnlineStatus(false);
      expect(syncEngine.isOnline, false);

      await syncEngine.queueAction(
        mailboxId: 'mb-1',
        threadId: 't-100',
        actionType: PendingActionType.markRead,
      );

      await syncEngine.queueAction(
        mailboxId: 'mb-1',
        threadId: 't-101',
        actionType: PendingActionType.archive,
      );

      expect(syncEngine.pendingActionCount, 2);
      expect(mockService.updatedThreadIds, isEmpty);
      expect(mockService.movedThreadIds, isEmpty);

      // Reconnect to network: actions auto-replay FIFO
      final replayed = await syncEngine.setOnlineStatus(true);

      expect(replayed, 2);
      expect(syncEngine.pendingActionCount, 0);
      expect(mockService.updatedThreadIds, contains('t-100'));
      expect(mockService.movedThreadIds, contains('t-101'));

      syncEngine.dispose();
    });

    test('MailboxProvider persists optimistic actions in SQLite single source of truth', () async {
      final localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      final mockService = MockMailboxService();
      final syncEngine = OfflineSyncEngine(localDb: localDb, mailboxService: mockService);
      syncEngine.setOnlineStatus(false);

      final provider = MailboxProvider(
        localDb: localDb,
        mailboxService: mockService,
        syncEngine: syncEngine,
      );

      final thread = ThreadModel(
        id: 't-offline-1',
        mailboxId: 'primary',
        subject: 'Offline Test Subject',
        snippet: 'Testing SQLite single source of truth',
        sender: 'alice@eazzio.com',
        lastMessageAt: DateTime.now(),
        isRead: false,
        isStarred: false,
        folderKind: 'inbox',
      );

      provider.setThreads([thread]);

      // Star while offline
      provider.toggleStar('t-offline-1');
      expect(provider.threads.first.isStarred, true);

      // Verify persisted directly into local database
      final storedThreads = await localDb.getThreads(mailboxId: 'primary', folderKind: 'inbox');
      expect(storedThreads.first.isStarred, true);

      // Verify pending queue recorded the star action
      final pending = await localDb.getPendingActions();
      expect(pending.length, 1);
      expect(pending.first.actionType, PendingActionType.star);

      syncEngine.dispose();
    });

    test('Local SQLite full-text search functions offline', () async {
      final localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      await localDb.saveThreads([
        ThreadModel(
          id: 't-sec',
          mailboxId: 'primary',
          subject: 'Security Audit Report',
          snippet: 'Zero-knowledge encryption metrics',
          sender: 'security@eazzio.com',
          lastMessageAt: DateTime.now(),
        ),
        ThreadModel(
          id: 't-dev',
          mailboxId: 'primary',
          subject: 'DevOps Deployment',
          snippet: 'K8s cluster metrics',
          sender: 'devops@eazzio.com',
          lastMessageAt: DateTime.now(),
        ),
      ]);

      final results = await localDb.searchLocalThreads(mailboxId: 'primary', query: 'security');
      expect(results.length, 1);
      expect(results.first.id, 't-sec');
    });
  });

  group('Background Push Notifications & Actionable Heads-Up Banner Tests (Step 8)', () {
    test('PushNotificationService registers tokens and parses incoming background payloads', () async {
      final pushService = PushNotificationService();
      await pushService.initialize();

      expect(pushService.isInitialized, true);
      expect(pushService.fcmToken != null || pushService.apnsToken != null, true);

      PushNotificationPayload? received;
      pushService.notificationStream.listen((p) => received = p);

      await pushService.handleIncomingBackgroundMessage({
        'message_id': 'm-99',
        'thread_id': 't-99',
        'mailbox_id': 'primary',
        'from': 'vip@client.com',
        'subject': 'Urgent Contract Review',
        'snippet': 'Please review the signature document.',
      });

      expect(received, isNotNull);
      expect(received!.subject, 'Urgent Contract Review');
      expect(received!.fromAddress, 'vip@client.com');

      pushService.dispose();
    });

    testWidgets('HeadsUpNotificationBanner renders actionable Mark Read & Quick Reply buttons', (tester) async {
      bool markedRead = false;
      String? repliedText;
      bool openedThread = false;

      const payload = PushNotificationPayload(
        messageId: 'msg-1',
        threadId: 'thread-1',
        mailboxId: 'primary',
        fromAddress: 'ceo@eazzio.com',
        subject: 'Board Meeting Tomorrow',
        snippet: 'Attached is the agenda for tomorrow morning.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HeadsUpNotificationBanner(
              payload: payload,
              onDismiss: () {},
              onOpenThread: () => openedThread = true,
              onMarkAsRead: () async => markedRead = true,
              onQuickReply: (text) async => repliedText = text,
            ),
          ),
        ),
      );

      expect(find.text('ceo@eazzio.com'), findsOneWidget);
      expect(find.text('Board Meeting Tomorrow'), findsOneWidget);
      expect(find.text('Mark Read'), findsOneWidget);
      expect(find.text('Quick Reply'), findsOneWidget);

      // Tap Mark Read
      await tester.tap(find.text('Mark Read'));
      await tester.pumpAndSettle();
      expect(markedRead, true);

      // Tap banner card opens thread
      await tester.tap(find.text('Board Meeting Tomorrow'));
      await tester.pumpAndSettle();
      expect(openedThread, true);

      // Tap Quick Reply reveals inline input
      await tester.tap(find.text('Quick Reply'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);

      // Type reply
      await tester.enterText(find.byType(TextField), 'Will be there on time!');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(repliedText, 'Will be there on time!');
    });
  });
}
