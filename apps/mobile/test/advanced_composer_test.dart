import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:eazzio_mail_mobile/providers/auth_provider.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';
import 'package:eazzio_mail_mobile/services/secure_storage_service.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/screens/compose_screen.dart';
import 'package:eazzio_mail_mobile/widgets/recipient_chip_input.dart';
import 'package:eazzio_mail_mobile/widgets/rich_composer_toolbar.dart';

void main() {
  group('Step 3: Advanced Composer (Cc, Bcc, Chips & Autosave Drafts)', () {
    test('RecipientChipInput validates email formats correctly', () {
      expect(RecipientChipInput.isValidEmail('valid.user@eazzio.com'), isTrue);
      expect(RecipientChipInput.isValidEmail('alice+tag@company.co.uk'), isTrue);
      expect(RecipientChipInput.isValidEmail('plainaddress'), isFalse);
      expect(RecipientChipInput.isValidEmail('@missingusername.com'), isFalse);
      expect(RecipientChipInput.isValidEmail('user@.com'), isFalse);
    });

    testWidgets('RecipientChipInput converts valid text to chip and displays error on invalid text', (tester) async {
      List<String> recipients = [];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return RecipientChipInput(
                  label: 'To',
                  inputKey: const Key('test_email_input'),
                  recipients: recipients,
                  onChanged: (updated) {
                    setState(() {
                      recipients = updated;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter invalid email
      await tester.enterText(find.byKey(const Key('test_email_input')), 'not-an-email');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.textContaining('Invalid email address "not-an-email"'), findsOneWidget);
      expect(recipients, isEmpty);

      // Enter valid email with comma
      await tester.enterText(find.byKey(const Key('test_email_input')), 'user@domain.com,');
      await tester.pumpAndSettle();

      expect(recipients, contains('user@domain.com'));
      expect(find.text('user@domain.com'), findsOneWidget);
      expect(find.textContaining('Invalid email address'), findsNothing);

      // Remove chip
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(recipients, isEmpty);
    });

    testWidgets('RichComposerToolbar inserts Bold, Italic, and Bullet formatting', (tester) async {
      final controller = TextEditingController(text: 'Hello world');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(controller: controller),
                RichComposerToolbar(controller: controller),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select 'world'
      controller.selection = const TextSelection(baseOffset: 6, extentOffset: 11);

      // Tap Bold
      await tester.tap(find.byKey(const Key('format_bold_button')));
      await tester.pumpAndSettle();

      expect(controller.text, 'Hello <b>world</b>');

      // Tap Bullet Point
      await tester.tap(find.byKey(const Key('format_bullet_button')));
      await tester.pumpAndSettle();

      expect(controller.text, contains('• '));
    });

    testWidgets('ComposeScreen expands/collapses Cc & Bcc and triggers 5-second debounced draft autosave', (tester) async {
      final storage = InMemoryStorage();
      final authProvider = AuthProvider(SecureStorageService(storage));
      final mailboxProvider = MailboxProvider(
        mailboxService: MailboxService(),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: authProvider),
            ChangeNotifierProvider.value(value: mailboxProvider),
          ],
          child: const MaterialApp(
            home: ComposeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially Cc and Bcc are collapsed
      expect(find.byKey(const Key('compose_cc_input')), findsNothing);
      expect(find.byKey(const Key('compose_bcc_input')), findsNothing);

      // Tap expand Cc/Bcc
      await tester.tap(find.byKey(const Key('toggle_cc_bcc_button')));
      await tester.pumpAndSettle();

      // Now visible
      expect(find.byKey(const Key('compose_cc_input')), findsOneWidget);
      expect(find.byKey(const Key('compose_bcc_input')), findsOneWidget);

      // Enter subject and body
      await tester.enterText(find.byKey(const Key('compose_subject_input')), 'Quarterly Strategy Plan');
      await tester.enterText(find.byKey(const Key('compose_body_input')), 'Drafting confidential strategy notes...');

      // Advance clock by 3 seconds - autosave should NOT have triggered yet (debounced 5s)
      await tester.pump(const Duration(seconds: 3));
      expect(mailboxProvider.threads.where((t) => t.folderKind == 'drafts'), isEmpty);

      // Advance clock past the 5-second debounce window (another 3 seconds = 6 seconds total)
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Verify draft was autosaved into provider (allThreads includes all folders)
      final drafts = mailboxProvider.allThreads.where((t) => t.folderKind == 'drafts').toList();
      expect(drafts, isNotEmpty);
      expect(drafts.first.subject, 'Quarterly Strategy Plan');
      expect(find.textContaining('Saved at'), findsOneWidget);
    });
  });
}
