import 'dart:async';
import 'package:flutter/foundation.dart';

enum NotificationPlatform {
  fcm,
  apns,
  local,
}

class PushNotificationPayload {
  final String messageId;
  final String threadId;
  final String mailboxId;
  final String fromAddress;
  final String subject;
  final String snippet;
  final Map<String, dynamic> rawData;

  const PushNotificationPayload({
    required this.messageId,
    required this.threadId,
    required this.mailboxId,
    required this.fromAddress,
    required this.subject,
    required this.snippet,
    this.rawData = const {},
  });

  factory PushNotificationPayload.fromMap(Map<String, dynamic> map) {
    return PushNotificationPayload(
      messageId: map['messageId']?.toString() ?? map['message_id']?.toString() ?? '',
      threadId: map['threadId']?.toString() ?? map['thread_id']?.toString() ?? '',
      mailboxId: map['mailboxId']?.toString() ?? map['mailbox_id']?.toString() ?? '',
      fromAddress: map['fromAddress']?.toString() ?? map['from']?.toString() ?? map['sender']?.toString() ?? '',
      subject: map['subject']?.toString() ?? 'New Message',
      snippet: map['snippet']?.toString() ?? '',
      rawData: map,
    );
  }
}

class ActionableNotificationEvent {
  final String actionId; // 'mark_read', 'quick_reply', 'open_thread'
  final PushNotificationPayload payload;
  final String? replyText;

  const ActionableNotificationEvent({
    required this.actionId,
    required this.payload,
    this.replyText,
  });
}

typedef NotificationActionCallback = Future<void> Function(ActionableNotificationEvent event);
typedef DeepLinkNavigationCallback = void Function(String threadId);

class PushNotificationService extends ChangeNotifier {
  String? _fcmToken;
  String? _apnsToken;
  bool _isInitialized = false;
  NotificationPlatform _activePlatform = NotificationPlatform.local;

  NotificationActionCallback? onActionTriggered;
  DeepLinkNavigationCallback? onDeepLinkTriggered;

  final StreamController<PushNotificationPayload> _notificationStreamController =
      StreamController<PushNotificationPayload>.broadcast();

  PushNotificationService({
    this.onActionTriggered,
    this.onDeepLinkTriggered,
  });

  Stream<PushNotificationPayload> get notificationStream => _notificationStreamController.stream;
  String? get fcmToken => _fcmToken;
  String? get apnsToken => _apnsToken;
  bool get isInitialized => _isInitialized;
  NotificationPlatform get activePlatform => _activePlatform;

  /// Initializes notification handlers and registers client device token
  Future<void> initialize({
    String? preferredPlatform,
  }) async {
    if (_isInitialized) return;

    // Simulate token acquisition or platform registration
    if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      _activePlatform = NotificationPlatform.apns;
      _apnsToken = 'apns_dev_${DateTime.now().millisecondsSinceEpoch}_token';
    } else {
      _activePlatform = NotificationPlatform.fcm;
      _fcmToken = 'fcm_dev_${DateTime.now().millisecondsSinceEpoch}_token';
    }

    _isInitialized = true;
    notifyListeners();
  }

  /// Called when a push notification arrives while app is in background or closed
  Future<void> handleIncomingBackgroundMessage(Map<String, dynamic> data) async {
    final payload = PushNotificationPayload.fromMap(data);
    _notificationStreamController.add(payload);
    notifyListeners();
  }

  /// Simulates action triggered from actionable heads-up notification (Mark as Read / Quick Reply)
  Future<void> handleActionableNotificationTap({
    required String actionId,
    required Map<String, dynamic> rawPayload,
    String? replyText,
  }) async {
    final payload = PushNotificationPayload.fromMap(rawPayload);
    final event = ActionableNotificationEvent(
      actionId: actionId,
      payload: payload,
      replyText: replyText,
    );

    if (onActionTriggered != null) {
      await onActionTriggered!(event);
    }

    if (actionId == 'open_thread' && onDeepLinkTriggered != null) {
      onDeepLinkTriggered!(payload.threadId);
    }
  }

  @override
  void dispose() {
    _notificationStreamController.close();
    super.dispose();
  }
}
