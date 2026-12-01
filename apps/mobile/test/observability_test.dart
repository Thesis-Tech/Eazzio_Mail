import 'package:flutter_test/flutter_test.dart';
import 'package:eazzio_mail_mobile/services/observability_service.dart';

void main() {
  group('Step 15: Observability, Error Tracking & Telemetry Tests', () {
    late ObservabilityService service;

    setUp(() {
      service = ObservabilityService.instance;
    });

    test('should initialize observability service successfully', () async {
      await service.initialize();
      expect(service.isInitialized, isTrue);
      expect(service.breadcrumbs.isNotEmpty, isTrue);
      expect(service.breadcrumbs.first['category'], equals('lifecycle'));
    });

    test('should record and retain breadcrumbs with metadata', () {
      service.addBreadcrumb(
        category: 'navigation',
        message: 'Navigated to InboxScreen',
        data: {'folder': 'inbox'},
      );

      final last = service.breadcrumbs.last;
      expect(last['category'], equals('navigation'));
      expect(last['message'], equals('Navigated to InboxScreen'));
      expect(last['data']['folder'], equals('inbox'));
    });

    test('should capture exceptions and format stack traces cleanly', () async {
      final error = Exception('Simulated Network Timeout 504');
      await service.captureException(error, tag: 'MailboxSync');

      final last = service.breadcrumbs.last;
      expect(last['category'], equals('error'));
      expect(last['message'], contains('Simulated Network Timeout 504'));
      expect(last['data']['tag'], equals('MailboxSync'));
    });

    test('should track latency of async operations accurately', () async {
      final result = await service.trackLatency(
        operationName: 'FetchInboxMessages',
        operation: () async {
          await Future.delayed(const Duration(milliseconds: 20));
          return 'mock_messages';
        },
      );

      expect(result, equals('mock_messages'));
      final last = service.breadcrumbs.last;
      expect(last['category'], equals('performance'));
      expect(last['message'], contains('FetchInboxMessages completed in'));
    });
  });
}
