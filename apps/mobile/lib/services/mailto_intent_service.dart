import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class MailtoComposeData {
  final List<String> to;
  final List<String> cc;
  final List<String> bcc;
  final String subject;
  final String body;

  const MailtoComposeData({
    this.to = const [],
    this.cc = const [],
    this.bcc = const [],
    this.subject = '',
    this.body = '',
  });
}

class MailtoIntentService {
  static const MethodChannel _channel = MethodChannel('com.eazzio.mail/intents');

  /// Parses a RFC 6068 `mailto:` URI into recipient lists, subject, and body.
  static MailtoComposeData? parseMailtoUri(String? rawUri) {
    if (rawUri == null || rawUri.trim().isEmpty) return null;
    final trimmed = rawUri.trim();
    if (!trimmed.toLowerCase().startsWith('mailto:')) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'mailto') return null;

    final qp = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      qp[key.toLowerCase()] = value;
    });

    List<String> splitEmails(String? value) {
      if (value == null || value.trim().isEmpty) return const [];
      return value
          .split(RegExp(r'[,;]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final toList = <String>[
      ...splitEmails(Uri.decodeComponent(uri.path)),
      ...splitEmails(qp['to']),
    ];

    return MailtoComposeData(
      to: toList.toSet().toList(),
      cc: splitEmails(qp['cc']),
      bcc: splitEmails(qp['bcc']),
      subject: qp['subject'] ?? '',
      body: qp['body'] ?? '',
    );
  }

  static Future<MailtoComposeData?> getInitialMailto() async {
    try {
      final raw = await _channel.invokeMethod<String>('getInitialMailto');
      return parseMailtoUri(raw);
    } catch (e) {
      debugPrint('Mailto initial intent unavailable: $e');
      return null;
    }
  }

  static void listenForMailtoIntents(void Function(MailtoComposeData data) onMailto) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onMailtoIntent') {
        final parsed = parseMailtoUri(call.arguments?.toString());
        if (parsed != null) {
          onMailto(parsed);
        }
      }
    });
  }
}
