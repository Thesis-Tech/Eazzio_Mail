import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/services/search_query_parser.dart';
import 'package:eazzio_mail_mobile/widgets/search_operator_bar.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';

void main() {
  group('SearchQueryParser Tests', () {
    test('Parses has:attachment and from: operator cleanly', () {
      final filters = SearchQueryParser.parse('from:security@eazzio.com has:attachment Q4');
      expect(filters.from, 'security@eazzio.com');
      expect(filters.hasAttachment, true);
      expect(filters.freeTextTerms, contains('Q4'));
    });

    test('Parses is:unread, is:starred, and after: operator', () {
      final filters = SearchQueryParser.parse('is:unread is:starred after:2026-11-01');
      expect(filters.isUnread, true);
      expect(filters.isStarred, true);
      expect(filters.afterDate, DateTime(2026, 11, 1));
    });

    test('Matches thread with matching operator criteria', () {
      final threadWithAtt = ThreadModel(
        id: 't-1',
        mailboxId: 'mb-1',
        subject: 'Q4 Budget Report',
        snippet: 'Here is the attached budget spreadsheet.',
        sender: 'finance@eazzio.com',
        lastMessageAt: DateTime(2026, 11, 15),
        isRead: false,
        isStarred: true,
        hasAttachments: true,
      );

      final filter1 = SearchQueryParser.parse('has:attachment from:finance');
      expect(filter1.matches(threadWithAtt), true);

      final filter2 = SearchQueryParser.parse('is:unread is:starred');
      expect(filter2.matches(threadWithAtt), true);

      final filterMismatch = SearchQueryParser.parse('is:read');
      expect(filterMismatch.matches(threadWithAtt), false);
    });

    test('Provides operator suggestions for partial input', () {
      final suggestionsHas = SearchQueryParser.getOperatorSuggestions('has');
      expect(suggestionsHas, contains('has:attachment'));

      final suggestionsFrom = SearchQueryParser.getOperatorSuggestions('fro');
      expect(suggestionsFrom, contains('from:'));

      final suggestionsEmpty = SearchQueryParser.getOperatorSuggestions('');
      expect(suggestionsEmpty, contains('has:attachment'));
      expect(suggestionsEmpty, contains('is:unread'));
      expect(suggestionsEmpty, contains('after:'));
    });
  });

  group('SearchOperatorBar Widget Tests', () {
    testWidgets('Renders quick filter chips and toggles operator', (tester) async {
      final controller = TextEditingController(text: '');
      String lastQuery = '';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchOperatorBar(
              controller: controller,
              onQueryChanged: (q) => lastQuery = q,
            ),
          ),
        ),
      );

      expect(find.text('Has Attachment'), findsOneWidget);
      expect(find.text('Unread'), findsOneWidget);
      expect(find.text('Starred'), findsOneWidget);

      // Tap 'Has Attachment' chip
      await tester.tap(find.text('Has Attachment'));
      await tester.pumpAndSettle();

      expect(controller.text, contains('has:attachment'));
      expect(lastQuery, contains('has:attachment'));
    });
  });

  group('Inbox Ergonomics & Swipe Restoration Tests', () {
    test('MailboxProvider restoreThread restores dismissed item at original position', () {
      final provider = MailboxProvider();
      final thread1 = ThreadModel(
        id: 't-1',
        mailboxId: 'primary',
        subject: 'Thread 1',
        snippet: 'Snippet 1',
        sender: 'alice@eazzio.com',
        lastMessageAt: DateTime.now(),
        folderKind: 'inbox',
      );
      final thread2 = ThreadModel(
        id: 't-2',
        mailboxId: 'primary',
        subject: 'Thread 2',
        snippet: 'Snippet 2',
        sender: 'bob@eazzio.com',
        lastMessageAt: DateTime.now(),
        folderKind: 'inbox',
      );

      provider.setThreads([thread1, thread2]);
      expect(provider.threads.length, 2);

      // Archive thread 1
      provider.archiveThread(thread1.id);
      expect(provider.threads.length, 1);
      expect(provider.threads.first.id, 't-2');

      // Undo / restore thread 1
      provider.restoreThread(thread1, atIndex: 0);
      expect(provider.threads.length, 2);
      expect(provider.threads.first.id, 't-1');
    });
  });
}
