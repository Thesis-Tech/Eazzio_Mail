import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/widgets/rich_email_html_renderer.dart';

void main() {
  group('RichEmailHtmlRenderer Sanitization & Tracking Protection', () {
    test('should sanitize scripts, iframes, and javascript: links', () {
      const maliciousHtml = '''
        <div>
          <h2>Safe Headline</h2>
          <script>alert("hack")</script>
          <iframe src="http://evil.com"></iframe>
          <a href="javascript:doBadThings()">Click Me</a>
          <button onclick="stealCookies()">Button</button>
        </div>
      ''';

      final cleanHtml = RichEmailHtmlRenderer.sanitizeHtml(maliciousHtml);

      expect(cleanHtml.contains('<script>'), isFalse);
      expect(cleanHtml.contains('alert("hack")'), isFalse);
      expect(cleanHtml.contains('<iframe'), isFalse);
      expect(cleanHtml.contains('javascript:'), isFalse);
      expect(cleanHtml.contains('onclick='), isFalse);
      expect(cleanHtml.contains('Safe Headline'), isTrue);
    });

    test('should identify 1x1 tracking pixels accurately', () {
      expect(
        RichEmailHtmlRenderer.isTrackingPixel({'width': '1', 'height': '1', 'src': 'https://pixel.tracker.com/t.gif'}),
        isTrue,
      );
      expect(
        RichEmailHtmlRenderer.isTrackingPixel({'width': '0', 'height': '0', 'src': 'https://tracker.com'}),
        isTrue,
      );
      expect(
        RichEmailHtmlRenderer.isTrackingPixel({'style': 'width:1px; height:1px; display:none;', 'src': 'https://domain.com/img'}),
        isTrue,
      );
      expect(
        RichEmailHtmlRenderer.isTrackingPixel({'src': 'https://email.service.com/open/track.gif'}),
        isTrue,
      );
      // Legitimate user image should not be identified as a tracking pixel
      expect(
        RichEmailHtmlRenderer.isTrackingPixel({'width': '600', 'height': '400', 'src': 'https://company.com/newsletter-banner.png'}),
        isFalse,
      );
    });

    testWidgets('should render privacy placeholder when images are blocked and allow unblocking', (tester) async {
      bool imagesBlocked = true;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return RichEmailHtmlRenderer(
                  html: '''
                    <p>Hello newsletter</p>
                    <img src="https://company.com/hero.png" width="400" height="200" alt="Hero Banner" />
                    <img src="https://tracker.com/pixel.gif" width="1" height="1" alt="Tracker" />
                  ''',
                  isImagesBlocked: imagesBlocked,
                  onLoadImages: () {
                    setState(() {
                      imagesBlocked = false;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check text is rendered (search RichText spans with findRichText: true)
      expect(find.textContaining('Hello newsletter', findRichText: true), findsOneWidget);

      // Privacy banner must be visible
      expect(find.textContaining('Remote images and tracking pixels are blocked'), findsOneWidget);
      expect(find.text('Load Images'), findsOneWidget);
      expect(find.textContaining('Hero Banner'), findsOneWidget);

      // Tracking pixel is never rendered as a visible placeholder
      expect(find.textContaining('Tracker'), findsNothing);

      // Tap "Load Images"
      await tester.tap(find.byKey(const Key('load_images_button')));
      await tester.pump();

      // Banner should disappear because images are no longer blocked
      expect(find.text('Load Images'), findsNothing);
    });
  });
}
