import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/services/local_database_service.dart';
import 'package:eazzio_mail_mobile/services/websocket_service.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';

void main() {
  group('Realtime WebSocket Event Broker & Device Sync Tests (Step 11)', () {
    test('MobileWebSocketService parses MAIL_ACCEPTED, MAIL_READ, and THREAD_DELETED payloads', () {
      final wsService = MobileWebSocketService();
      ThreadModel? receivedThread;
      String? readThreadId;
      bool? isReadStatus;
      String? deletedThreadId;

      wsService.onNewEmail = (thread) => receivedThread = thread;
      wsService.onMailRead = (threadId, isRead) {
        readThreadId = threadId;
        isReadStatus = isRead;
      };
      wsService.onThreadDeleted = (threadId) => deletedThreadId = threadId;

      // 1. Inbound accepted mail event
      wsService.simulateIncomingEvent({
        'type': 'MAIL_ACCEPTED',
        'payload': {
          'id': 'th-realtime-1',
          'mailboxId': 'mb-1',
          'subject': 'Live Sync Test',
          'snippet': 'Sub-2-second sync across devices',
          'sender': 'vip@client.com',
          'lastMessageAt': DateTime.now().toIso8601String(),
          'isRead': false,
        },
      });

      expect(receivedThread, isNotNull);
      expect(receivedThread!.id, 'th-realtime-1');
      expect(receivedThread!.subject, 'Live Sync Test');

      // 2. Mark as read broadcast
      wsService.simulateIncomingEvent({
        'type': 'MAIL_READ',
        'payload': {
          'mailboxId': 'mb-1',
          'threadId': 'th-realtime-1',
          'isRead': true,
        },
      });

      expect(readThreadId, 'th-realtime-1');
      expect(isReadStatus, true);

      // 3. Thread deleted broadcast
      wsService.simulateIncomingEvent({
        'type': 'THREAD_DELETED',
        'payload': {
          'mailboxId': 'mb-1',
          'threadId': 'th-realtime-1',
        },
      });

      expect(deletedThreadId, 'th-realtime-1');
    });

    test('MailboxProvider synchronizes live WebSocket events with SQLite single source of truth', () async {
      final localDb = LocalDatabaseService(InMemoryDatabaseAdapter());
      final wsService = MobileWebSocketService();
      final provider = MailboxProvider(
        localDb: localDb,
        wsService: wsService,
      );

      // Initially empty
      expect(provider.threads, isEmpty);

      // 1. Simulate new incoming email arrived on another device
      wsService.simulateIncomingEvent({
        'type': 'MAIL_ACCEPTED',
        'payload': {
          'id': 'th-sync-100',
          'mailboxId': 'primary',
          'subject': 'Urgent Contract',
          'snippet': 'Please sign',
          'sender': 'ceo@eazzio.com',
          'lastMessageAt': DateTime.now().toIso8601String(),
          'isRead': false,
        },
      });

      expect(provider.threads.length, 1);
      expect(provider.threads.first.id, 'th-sync-100');
      expect(provider.threads.first.isRead, false);

      // Verified saved to local SQLite
      final localThreads = await localDb.getThreads(mailboxId: 'primary', folderKind: 'inbox');
      expect(localThreads.any((t) => t.id == 'th-sync-100'), true);

      // 2. User opened and read message on desktop client -> broadcast MAIL_READ
      wsService.simulateIncomingEvent({
        'type': 'MAIL_READ',
        'payload': {
          'mailboxId': 'primary',
          'threadId': 'th-sync-100',
          'isRead': true,
        },
      });

      expect(provider.threads.first.isRead, true);

      // 3. User deleted thread on web client -> broadcast THREAD_DELETED
      wsService.simulateIncomingEvent({
        'type': 'THREAD_DELETED',
        'payload': {
          'mailboxId': 'primary',
          'threadId': 'th-sync-100',
        },
      });

      expect(provider.threads, isEmpty);
      final remainingLocal = await localDb.getThreads(mailboxId: 'primary', folderKind: 'inbox');
      expect(remainingLocal.any((t) => t.id == 'th-sync-100'), false);

      provider.dispose();
    });
  });
}
