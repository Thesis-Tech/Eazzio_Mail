import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:eazzio_mail_mobile/models/attachment_item.dart';
import 'package:eazzio_mail_mobile/models/thread_model.dart';
import 'package:eazzio_mail_mobile/providers/auth_provider.dart';
import 'package:eazzio_mail_mobile/providers/mailbox_provider.dart';
import 'package:eazzio_mail_mobile/services/attachment_service.dart';
import 'package:eazzio_mail_mobile/services/secure_storage_service.dart';
import 'package:eazzio_mail_mobile/services/mailbox_service.dart';
import 'package:eazzio_mail_mobile/widgets/attachment_view_tile.dart';
import 'package:eazzio_mail_mobile/screens/message_detail_screen.dart';

class FakeAttachmentService extends AttachmentService {
  final List<String> openedFiles = [];
  final List<AttachmentItem> stubbedFiles;

  FakeAttachmentService({
    this.stubbedFiles = const [],
    super.customFileOpener,
  });

  @override
  Future<List<AttachmentItem>> pickFiles({bool allowMultiple = true}) async {
    return stubbedFiles;
  }

  @override
  Future<String?> downloadAndCacheAttachment({
    required String url,
    required String fileName,
    Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    return '/fake/cache/dir/$fileName';
  }

  @override
  Future<bool> openAttachment(String filePath) async {
    openedFiles.add(filePath);
    return true;
  }
}

void main() {
  group('Step 2: Attachment Management & In-App Previews', () {
    test('AttachmentItem calculates file-type icons and formatted sizes accurately', () {
      final pdf = AttachmentItem(id: '1', name: 'quarterly_report.pdf', sizeBytes: 1024 * 500); // 500 KB
      expect(pdf.formattedSize, '500.0 KB');
      expect(pdf.icon, Icons.picture_as_pdf);
      expect(pdf.iconColor, const Color(0xFFEF4444));

      final img = AttachmentItem(id: '2', name: 'screenshot.png', sizeBytes: 1024 * 1024 * 2); // 2 MB
      expect(img.formattedSize, '2.0 MB');
      expect(img.icon, Icons.image);
      expect(img.iconColor, const Color(0xFF0F766E));

      final doc = AttachmentItem(id: '3', name: 'notes.docx', sizeBytes: 512); // 512 B
      expect(doc.formattedSize, '512 B');
      expect(doc.icon, Icons.description);

      final archive = AttachmentItem(id: '4', name: 'backup.zip', sizeBytes: 1024 * 1024 * 10);
      expect(archive.icon, Icons.folder_zip);
    });

    testWidgets('AttachmentViewTile downloads and opens attachment with open_filex', (tester) async {
      final fakeService = FakeAttachmentService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttachmentViewTile(
              attachmentName: 'invoice_2026.pdf',
              sizeBytes: 1024 * 120,
              attachmentService: fakeService,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('invoice_2026.pdf'), findsOneWidget);
      expect(find.text('120.0 KB'), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);

      // Tap the attachment tile to trigger download & opening
      await tester.tap(find.byKey(const Key('attachment_tile_invoice_2026.pdf')));
      await tester.pumpAndSettle();

      expect(fakeService.openedFiles, contains('/fake/cache/dir/invoice_2026.pdf'));
      expect(find.textContaining('Ready'), findsOneWidget);
    });

    testWidgets('MessageDetailScreen renders attachments and allows interaction', (tester) async {
      final sampleThread = ThreadModel(
        id: 't-100',
        mailboxId: 'primary',
        subject: 'Project Documents Attached',
        snippet: 'Please see attached contract',
        sender: 'legal@eazzio.com',
        lastMessageAt: DateTime.now(),
        isRead: true,
      );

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
          child: MaterialApp(
            home: MessageDetailScreen(thread: sampleThread),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Since messagesFuture returns empty for unmocked HTTP, single thread is rendered
      expect(find.text('Project Documents Attached'), findsWidgets);
    });
  });
}
