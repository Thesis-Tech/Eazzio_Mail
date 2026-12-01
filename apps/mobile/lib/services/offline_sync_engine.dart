import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/pending_action.dart';
import 'local_database_service.dart';
import 'mailbox_service.dart';

class OfflineSyncEngine extends ChangeNotifier {
  final LocalDatabaseService _localDb;
  final MailboxService _mailboxService;
  final String? mailboxIdFilter;

  bool _isOnline = true;
  bool _isReplaying = false;
  int _pendingActionCount = 0;
  String? _lastSyncError;
  DateTime? _lastSyncTime;
  Timer? _periodicSyncTimer;

  OfflineSyncEngine({
    required LocalDatabaseService localDb,
    required MailboxService mailboxService,
    this.mailboxIdFilter,
    bool enablePeriodicSync = false,
  })  : _localDb = localDb,
        _mailboxService = mailboxService {
    _refreshPendingCount();
    if (enablePeriodicSync) {
      startPeriodicReplay();
    }
  }

  bool get isOnline => _isOnline;
  bool get isReplaying => _isReplaying;
  int get pendingActionCount => _pendingActionCount;
  String? get lastSyncError => _lastSyncError;
  DateTime? get lastSyncTime => _lastSyncTime;

  Future<int> setOnlineStatus(bool online) async {
    if (_isOnline != online) {
      _isOnline = online;
      notifyListeners();
      if (_isOnline) {
        return await replayPendingActions();
      }
    }
    return 0;
  }

  void startPeriodicReplay([Duration interval = const Duration(seconds: 15)]) {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = Timer.periodic(interval, (_) {
      if (_isOnline && !_isReplaying) {
        replayPendingActions();
      }
    });
  }

  void stopPeriodicReplay() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
  }

  @override
  void dispose() {
    _periodicSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPendingCount() async {
    try {
      final actions = await _localDb.getPendingActions(mailboxId: mailboxIdFilter);
      _pendingActionCount = actions.length;
      notifyListeners();
    } catch (_) {}
  }

  static int _idCounter = 0;

  /// Optimistically applies an action locally, saves to SQLite single source of truth,
  /// enqueues it into `pending_actions_queue`, and immediately attempts to send if online.
  Future<void> queueAction({
    required String mailboxId,
    required String threadId,
    required PendingActionType actionType,
    Map<String, dynamic> payload = const {},
  }) async {
    final action = PendingAction(
      id: 'act_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      mailboxId: mailboxId,
      threadId: threadId,
      actionType: actionType,
      payload: payload,
      createdAt: DateTime.now(),
    );

    // 1. Persist to local pending actions table
    await _localDb.enqueuePendingAction(action);
    await _refreshPendingCount();

    // 2. If online, attempt immediate replay in background
    if (_isOnline) {
      unawaited(replayPendingActions(mailboxId: mailboxIdFilter));
    }
  }

  /// Replays pending actions FIFO to the server
  Future<int> replayPendingActions({String? mailboxId}) async {
    if (_isReplaying) return 0;
    _isReplaying = true;
    _lastSyncError = null;
    notifyListeners();

    int successCount = 0;
    try {
      final actions = await _localDb.getPendingActions(mailboxId: mailboxId ?? mailboxIdFilter);
      for (final action in actions) {
        bool sentSuccessfully = false;
        try {
          switch (action.actionType) {
            case PendingActionType.markRead:
              sentSuccessfully = await _mailboxService.updateThreadFlags(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                isRead: true,
              );
              break;

            case PendingActionType.markUnread:
              sentSuccessfully = await _mailboxService.updateThreadFlags(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                isRead: false,
              );
              break;

            case PendingActionType.star:
              sentSuccessfully = await _mailboxService.updateThreadFlags(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                isStarred: true,
              );
              break;

            case PendingActionType.unstar:
              sentSuccessfully = await _mailboxService.updateThreadFlags(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                isStarred: false,
              );
              break;

            case PendingActionType.archive:
              sentSuccessfully = await _mailboxService.moveThread(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                targetFolder: 'archive',
              );
              break;

            case PendingActionType.trash:
              sentSuccessfully = await _mailboxService.moveThread(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                targetFolder: 'trash',
              );
              break;

            case PendingActionType.move:
              final target = action.payload['targetFolder']?.toString() ?? 'inbox';
              sentSuccessfully = await _mailboxService.moveThread(
                mailboxId: action.mailboxId,
                threadId: action.threadId,
                targetFolder: target,
              );
              break;

            case PendingActionType.send:
              final to = (action.payload['to'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
              final cc = (action.payload['cc'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
              final bcc = (action.payload['bcc'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
              final subject = action.payload['subject']?.toString() ?? '';
              final bodyText = action.payload['bodyText']?.toString() ?? '';
              final bodyHtml = action.payload['bodyHtml']?.toString();
              final attachments = (action.payload['attachments'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];

              sentSuccessfully = await _mailboxService.sendMessage(
                to: to,
                cc: cc,
                bcc: bcc,
                subject: subject,
                bodyText: bodyText,
                bodyHtml: bodyHtml,
                attachments: attachments,
              );
              break;
          }
        } catch (e) {
          sentSuccessfully = false;
          _lastSyncError = e.toString();
        }

        if (sentSuccessfully) {
          await _localDb.deletePendingAction(action.id);
          successCount++;
        } else {
          // Increment retry count with exponential wait or retain for next pass
          await _localDb.updatePendingActionRetry(
            action.id,
            action.retryCount + 1,
            _lastSyncError ?? 'Network delivery failed',
          );
        }
      }

      _lastSyncTime = DateTime.now();
    } finally {
      _isReplaying = false;
      await _refreshPendingCount();
      notifyListeners();
    }

    return successCount;
  }
}
