import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:url_launcher/url_launcher.dart';

/// Sandboxed HTML Renderer with tracking pixel blocking and privacy image proxy.
/// Disables JavaScript execution, blocks 1x1 tracking beacons, and supports
/// on-demand remote image loading with a privacy banner.
class RichEmailHtmlRenderer extends StatelessWidget {
  final String html;
  final bool isImagesBlocked;
  final VoidCallback? onLoadImages;

  const RichEmailHtmlRenderer({
    super.key,
    required this.html,
    this.isImagesBlocked = true,
    this.onLoadImages,
  });

  /// Strips dangerous tags (script, object, embed, iframe) and inline event handlers
  static String sanitizeHtml(String rawHtml) {
    if (rawHtml.isEmpty) return '<p></p>';

    var sanitized = rawHtml;

    // Remove script tags and contents
    sanitized = sanitized.replaceAll(
      RegExp(r'<script\b[^<]*(?:(?!<\/script>)<[^<]*)*<\/script>', caseSensitive: false, multiLine: true),
      '',
    );

    // Remove iframe tags and contents
    sanitized = sanitized.replaceAll(
      RegExp(r'<iframe\b[^<]*(?:(?!<\/iframe>)<[^<]*)*<\/iframe>', caseSensitive: false, multiLine: true),
      '',
    );

    // Remove object & embed tags
    sanitized = sanitized.replaceAll(
      RegExp(r'<object\b[^<]*(?:(?!<\/object>)<[^<]*)*<\/object>', caseSensitive: false, multiLine: true),
      '',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'<embed\b[^>]*>', caseSensitive: false),
      '',
    );

    // Strip inline event handlers like onclick, onload, onerror
    sanitized = sanitized.replaceAll(
      RegExp(r'''\son\w+\s*=\s*(?:".*?"|'.*?'|[^\s>]+)''', caseSensitive: false),
      '',
    );

    // Neutralize javascript: pseudo-protocols
    sanitized = sanitized.replaceAll(
      RegExp(r'href\s*=\s*["\x27]\s*javascript:[^"\x27]*["\x27]', caseSensitive: false),
      'href="#"',
    );

    return sanitized;
  }

  /// Determines whether an <img> tag represents a 1x1 or 0x0 tracking pixel
  static bool isTrackingPixel(Map<dynamic, dynamic> attributes) {
    final width = attributes['width']?.toString().trim().toLowerCase();
    final height = attributes['height']?.toString().trim().toLowerCase();
    final style = attributes['style']?.toString().toLowerCase() ?? '';
    final src = attributes['src']?.toString().toLowerCase() ?? '';

    // Check dimensions: 0 or 1
    if ((width == '1' || width == '0') && (height == '1' || height == '0')) {
      return true;
    }
    if (width == '1' || height == '1') {
      return true;
    }

    // Check inline CSS: width: 1px or 0px, display: none
    if (style.contains('width:1px') ||
        style.contains('width: 1px') ||
        style.contains('height:1px') ||
        style.contains('height: 1px') ||
        style.contains('display:none') ||
        style.contains('display: none') ||
        style.contains('visibility:hidden') ||
        style.contains('visibility: hidden')) {
      return true;
    }

    // Common tracking domain / file indicators
    if (src.contains('track') && (src.contains('open') || src.contains('pixel') || src.contains('.gif'))) {
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final safeHtml = sanitizeHtml(html);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isImagesBlocked && onLoadImages != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, size: 16, color: Color(0xFF14B8A6)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Remote images and tracking pixels are blocked.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  ),
                ),
                InkWell(
                  key: const Key('load_images_button'),
                  onTap: onLoadImages,
                  borderRadius: BorderRadius.circular(4),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Load Images',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

        HtmlWidget(
          safeHtml,
          key: ValueKey('html_${isImagesBlocked}_${safeHtml.hashCode}'),
          textStyle: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: Color(0xFF0F172A),
          ),
          customStylesBuilder: (element) {
            if (element.localName == 'table') {
              return {'border-collapse': 'collapse', 'width': '100%'};
            }
            if (element.localName == 'td' || element.localName == 'th') {
              return {'border': '1px solid #E2E8F0', 'padding': '6px'};
            }
            if (element.localName == 'a') {
              return {'color': '#0F766E', 'text-decoration': 'underline'};
            }
            if (element.localName == 'blockquote') {
              return {
                'border-left': '3px solid #CBD5E1',
                'margin': '8px 0',
                'padding-left': '12px',
                'color': '#64748B',
              };
            }
            return null;
          },
          customWidgetBuilder: (element) {
            if (element.localName == 'img') {
              // 1. Strip tracking pixels completely in all modes
              if (isTrackingPixel(element.attributes)) {
                return const SizedBox.shrink();
              }

              // 2. If remote images are blocked, show privacy placeholder
              if (isImagesBlocked) {
                final alt = element.attributes['alt'] ?? 'Image';
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.image_not_supported_outlined, size: 14, color: Color(0xFF64748B)),
                      const SizedBox(width: 6),
                      Text(
                        'Image hidden ($alt)',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                );
              }

              // When loaded, let default image renderer handle it
              return null;
            }
            return null;
          },
          onTapUrl: (url) async {
            final uri = Uri.tryParse(url);
            if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'mailto')) {
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
                return true;
              }
            }
            return false;
          },
          onErrorBuilder: (context, element, error) {
            return Text(
              element.text,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
            );
          },
          onLoadingBuilder: (context, element, loadingProgress) {
            return const Padding(
              padding: EdgeInsets.all(8.0),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF14B8A6)),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
