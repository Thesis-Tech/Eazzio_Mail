import 'dart:convert';

enum PendingActionType {
  markRead,
  markUnread,
  star,
  unstar,
  archive,
  trash,
  move,
  send,
}

class PendingAction {
  final String id;
  final String mailboxId;
  final String threadId;
  final PendingActionType actionType;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int retryCount;
  final String? lastError;

  const PendingAction({
    required this.id,
    required this.mailboxId,
    required this.threadId,
    required this.actionType,
    this.payload = const {},
    required this.createdAt,
    this.retryCount = 0,
    this.lastError,
  });

  PendingAction copyWith({
    String? id,
    String? mailboxId,
    String? threadId,
    PendingActionType? actionType,
    Map<String, dynamic>? payload,
    DateTime? createdAt,
    int? retryCount,
    String? lastError,
  }) {
    return PendingAction(
      id: id ?? this.id,
      mailboxId: mailboxId ?? this.mailboxId,
      threadId: threadId ?? this.threadId,
      actionType: actionType ?? this.actionType,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      retryCount: retryCount ?? this.retryCount,
      lastError: lastError ?? this.lastError,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'mailbox_id': mailboxId,
      'thread_id': threadId,
      'action_type': actionType.name,
      'payload': jsonEncode(payload),
      'created_at': createdAt.toIso8601String(),
      'retry_count': retryCount,
      'last_error': lastError,
    };
  }

  factory PendingAction.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> parsedPayload = {};
    try {
      final raw = map['payload'];
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          parsedPayload = decoded;
        }
      } else if (raw is Map<String, dynamic>) {
        parsedPayload = raw;
      }
    } catch (_) {}

    final typeStr = map['action_type'] as String? ?? 'markRead';
    final actionType = PendingActionType.values.firstWhere(
      (e) => e.name == typeStr,
      orElse: () => PendingActionType.markRead,
    );

    return PendingAction(
      id: map['id'] as String,
      mailboxId: map['mailbox_id'] as String? ?? '',
      threadId: map['thread_id'] as String? ?? '',
      actionType: actionType,
      payload: parsedPayload,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      retryCount: map['retry_count'] as int? ?? 0,
      lastError: map['last_error'] as String?,
    );
  }
}
