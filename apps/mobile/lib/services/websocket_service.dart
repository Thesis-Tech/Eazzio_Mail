import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../config/app_env.dart';
import '../models/thread_model.dart';

typedef OnNewEmailCallback = void Function(ThreadModel thread);
typedef OnThreadUpdateCallback = void Function(String threadId, String action);
typedef OnMailReadCallback = void Function(String threadId, bool isRead);
typedef OnThreadDeletedCallback = void Function(String threadId);

class MobileWebSocketService {
  final String wsUrl;
  final String? token;
  WebSocket? _socket;
  bool _isConnected = false;
  bool _isDisposed = false;
  bool _manualDisconnect = false;
  Timer? _reconnectTimer;

  OnNewEmailCallback? onNewEmail;
  OnThreadUpdateCallback? onThreadUpdate;
  OnMailReadCallback? onMailRead;
  OnThreadDeletedCallback? onThreadDeleted;

  String? _connectedMailboxId;

  MobileWebSocketService({
    String? wsUrl,
    this.token,
  }) : wsUrl = wsUrl ?? AppEnv.wsUrl;

  bool get isConnected => _isConnected;
  String? get connectedMailboxId => _connectedMailboxId;

  Future<void> connect({required String mailboxId}) async {
    if (_isDisposed) return;
    _manualDisconnect = false;
    if (_isConnected && _connectedMailboxId == mailboxId) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      _connectedMailboxId = mailboxId;
      return;
    }

    _connectedMailboxId = mailboxId;
    try {
      final uri = Uri.parse('$wsUrl?token=${token ?? ''}&mailboxId=$mailboxId');
      _socket = await WebSocket.connect(uri.toString())
          .timeout(const Duration(seconds: 5));
      _isConnected = true;

      // Subscribe to both channel variations
      _socket?.add(jsonEncode({
        'action': 'subscribe',
        'channel': 'mailbox:$mailboxId:events',
      }));
      _socket?.add(jsonEncode({
        'action': 'subscribe',
        'channel': 'mailbox:$mailboxId',
      }));

      _socket?.listen(
        (data) {
          _handleMessage(data.toString());
        },
        onError: (err) {
          _handleDisconnect(mailboxId);
        },
        onDone: () {
          _handleDisconnect(mailboxId);
        },
        cancelOnError: true,
      );
    } catch (_) {
      _handleDisconnect(mailboxId);
    }
  }

  void _handleMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rawType = (map['type'] as String? ?? map['event'] as String? ?? '').toUpperCase();
      final payload = map['payload'] as Map<String, dynamic>? ?? map;

      if (rawType == 'MAIL_ACCEPTED' ||
          rawType == 'MAIL_ARRIVED' ||
          rawType == 'MAIL.ACCEPTED' ||
          rawType == 'EMAIL.ARRIVED') {
        final thread = ThreadModel.fromJson(payload);
        onNewEmail?.call(thread);
      } else if (rawType == 'MAIL_READ' || rawType == 'THREAD.READ') {
        final threadId = payload['threadId'] as String? ?? '';
        final isRead = payload['isRead'] as bool? ?? true;
        if (threadId.isNotEmpty) {
          onMailRead?.call(threadId, isRead);
        }
      } else if (rawType == 'THREAD_DELETED' || rawType == 'THREAD.DELETED') {
        final threadId = payload['threadId'] as String? ?? '';
        if (threadId.isNotEmpty) {
          onThreadDeleted?.call(threadId);
        }
      } else if (rawType == 'THREAD.UPDATED' || rawType == 'THREAD_MOVED') {
        final threadId = payload['threadId'] as String? ?? '';
        final action = payload['action'] as String? ?? payload['targetFolder'] as String? ?? 'update';
        if (threadId.isNotEmpty) {
          onThreadUpdate?.call(threadId, action);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error parsing WebSocket message: $e');
      }
    }
  }

  void _handleDisconnect(String mailboxId) {
    _isConnected = false;
    _socket?.close();
    _socket = null;

    if (!_isDisposed && !_manualDisconnect) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 5), () {
        if (!_isConnected && !_isDisposed && !_manualDisconnect) {
          connect(mailboxId: mailboxId);
        }
      });
    }
  }

  void simulateIncomingEvent(Map<String, dynamic> eventData) {
    _handleMessage(jsonEncode(eventData));
  }

  void disconnect() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _socket?.close();
    _socket = null;
    _isConnected = false;
    _connectedMailboxId = null;
  }

  void dispose() {
    _isDisposed = true;
    disconnect();
  }
}
