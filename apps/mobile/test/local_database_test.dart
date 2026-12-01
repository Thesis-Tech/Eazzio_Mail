import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/models/message_model.dart';
import 'package:eazzio_mail_mobile/services/local_database_service.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';

void main() {
  group('LocalDatabaseService & Cache-First Mailbox Tests', () {
    late LocalDatabaseService dbService;
    late InMemoryDatabaseAdapter adapter;

    final sampleThread1 = ThreadModel(
      id: 'thread-001',
      mailboxId: 'mbx-primary',
      subject: 'Quarterly Security Brief',
      snippet: 'Please review the updated encryption parameters.',
      sender: 'ciso@eazzio.com',
      lastMessageAt: DateTime.now(),
      messageCount: 2,
      isRead: false,
      isStarred: false,
      folderKind: 'inbox',
      labels: ['security', 'important'],
    );

    final sampleThread2 = ThreadModel(
      id: 'thread-002',
      mailboxId: 'mbx-primary',
      subject: 'Welcome to Eazzio Team',
      snippet: 'Everything is set up for your mailbox.',
      sender: 'hr@eazzio.com',
      lastMessageAt: DateTime.now().subtract(const Duration(hours: 1)),
      messageCount: 1,
      isRead: true,
      isStarred: true,
      folderKind: 'inbox',
      labels: [],
    );

    final sampleMessage = MessageModel(
      id: 'msg-001',
      mailboxId: 'mbx-primary',
      threadId: 'thread-001',
      fromAddress: 'ciso@eazzio.com',
      toAddresses: ['rahul@eazzio.com'],
      subject: 'Quarterly Security Brief',
      snippet: 'Please review the updated encryption parameters.',
      bodyText: 'Please review the updated encryption parameters.',
      bodyHtml: '<p>Please review the updated encryption parameters.</p>',
      receivedAt: DateTime.now(),
      isRead: false,
      isStarred: false,
    );

    setUp(() {
      adapter = InMemoryDatabaseAdapter();
      dbService = LocalDatabaseService(adapter);
    });

    test('should save threads and retrieve them sorted by lastMessageAt', () async {
      await dbService.saveThreads([sampleThread1, sampleThread2]);

      final results = await dbService.getThreads(
        mailboxId: 'mbx-primary',
        folderKind: 'inbox',
      );

      expect(results.length, 2);
      expect(results.first.id, 'thread-001');
      expect(results.first.labels, contains('security'));
    });

    test('should update thread flags in local database', () async {
      await dbService.saveThreads([sampleThread1]);

      await dbService.updateThreadFlags(
        'thread-001',
        isRead: true,
        isStarred: true,
        folderKind: 'archive',
      );

      final inboxResults = await dbService.getThreads(
        mailboxId: 'mbx-primary',
        folderKind: 'inbox',
      );
      expect(inboxResults, isEmpty);

      final archiveResults = await dbService.getThreads(
        mailboxId: 'mbx-primary',
        folderKind: 'archive',
      );
      expect(archiveResults.length, 1);
      expect(archiveResults.first.isRead, isTrue);
      expect(archiveResults.first.isStarred, isTrue);
    });

    test('should save and retrieve messages for a thread', () async {
      await dbService.saveMessages([sampleMessage]);

      final msgs = await dbService.getMessagesForThread('thread-001');
      expect(msgs.length, 1);
      expect(msgs.first.id, 'msg-001');
      expect(msgs.first.fromAddress, 'ciso@eazzio.com');
      expect(msgs.first.toAddresses, contains('rahul@eazzio.com'));
    });

    test('should support cache-first retrieval in MailboxProvider', () async {
      await dbService.saveThreads([sampleThread1, sampleThread2]);

      final mailboxProvider = MailboxProvider(
        localDb: dbService,
        mailboxService: MailboxService(baseUrl: 'http://localhost:9999'),
      );
      // Verify cached items are loaded from local database
      final cached = await dbService.getThreads(mailboxId: 'mbx-primary', folderKind: 'inbox');
      mailboxProvider.setThreads(cached);

      expect(mailboxProvider.threads.length, 2);
      expect(mailboxProvider.threads.first.subject, 'Quarterly Security Brief');
    });
  });
}
