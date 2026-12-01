import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import '../models/thread_model.dart';
import '../models/message_model.dart';
import '../models/pending_action.dart';

abstract class DatabaseInterface {
  Future<void> saveThreads(List<ThreadModel> threads);
  Future<List<ThreadModel>> getThreads({required String mailboxId, required String folderKind});
  Future<List<ThreadModel>> searchLocalThreads({required String mailboxId, required String query});
  Future<void> updateThreadFlags(String threadId, {bool? isRead, bool? isStarred, String? folderKind});
  Future<void> deleteThread(String threadId);
  Future<void> saveMessages(List<MessageModel> messages);
  Future<List<MessageModel>> getMessagesForThread(String threadId);
  Future<void> clearAll();

  // Offline Pending Actions Queue (Step 7)
  Future<void> enqueuePendingAction(PendingAction action);
  Future<List<PendingAction>> getPendingActions({String? mailboxId});
  Future<void> deletePendingAction(String actionId);
  Future<void> updatePendingActionRetry(String actionId, int retryCount, String? lastError);

  // Key-Value Preferences (Draft metadata, Signature, Custom Labels, Blocked Senders)
  Future<void> setPreference(String key, String value);
  Future<String?> getPreference(String key);
  Future<void> removePreference(String key);
}

class SqfliteDatabaseAdapter implements DatabaseInterface {
  sqflite.Database? _db;

  Future<sqflite.Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<sqflite.Database> _initDatabase() async {
    final dbPath = await sqflite.getDatabasesPath();
    final path = '$dbPath/eazzio_mail.db';

    return await sqflite.openDatabase(
      path,
      version: 3,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS pending_actions_queue (
              id TEXT PRIMARY KEY,
              mailbox_id TEXT NOT NULL,
              thread_id TEXT NOT NULL,
              action_type TEXT NOT NULL,
              payload TEXT NOT NULL DEFAULT '{}',
              created_at TEXT NOT NULL,
              retry_count INTEGER NOT NULL DEFAULT 0,
              last_error TEXT
            )
          ''');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_pending_created ON pending_actions_queue(created_at);');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_preferences (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        }
      },
    );
  }

  Future<void> _createTables(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE threads (
        id TEXT PRIMARY KEY,
        mailbox_id TEXT NOT NULL,
        subject TEXT NOT NULL,
        snippet TEXT NOT NULL,
        sender TEXT NOT NULL,
        last_message_at TEXT NOT NULL,
        message_count INTEGER NOT NULL DEFAULT 1,
        is_read INTEGER NOT NULL DEFAULT 0,
        is_starred INTEGER NOT NULL DEFAULT 0,
        folder_kind TEXT NOT NULL DEFAULT 'inbox',
        labels TEXT NOT NULL DEFAULT '[]',
        has_attachments INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE messages (
        id TEXT PRIMARY KEY,
        mailbox_id TEXT NOT NULL,
        thread_id TEXT NOT NULL,
        from_address TEXT NOT NULL,
        to_addresses TEXT NOT NULL DEFAULT '[]',
        subject TEXT NOT NULL,
        snippet TEXT NOT NULL,
        body_text TEXT NOT NULL,
        body_html TEXT NOT NULL,
        received_at TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        is_starred INTEGER NOT NULL DEFAULT 0,
        attachments TEXT NOT NULL DEFAULT '[]',
        security_verdicts TEXT NOT NULL DEFAULT '{}'
      )
    ''');

    await db.execute('''
      CREATE TABLE pending_actions_queue (
        id TEXT PRIMARY KEY,
        mailbox_id TEXT NOT NULL,
        thread_id TEXT NOT NULL,
        action_type TEXT NOT NULL,
        payload TEXT NOT NULL DEFAULT '{}',
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE app_preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_threads_mailbox_folder ON threads(mailbox_id, folder_kind);');
    await db.execute('CREATE INDEX idx_messages_thread ON messages(thread_id);');
    await db.execute('CREATE INDEX idx_pending_created ON pending_actions_queue(created_at);');
  }

  @override
  Future<void> saveThreads(List<ThreadModel> threads) async {
    final db = await database;
    final batch = db.batch();
    for (final thread in threads) {
      batch.insert(
        'threads',
        {
          'id': thread.id,
          'mailbox_id': thread.mailboxId,
          'subject': thread.subject,
          'snippet': thread.snippet,
          'sender': thread.sender,
          'last_message_at': thread.lastMessageAt.toIso8601String(),
          'message_count': thread.messageCount,
          'is_read': thread.isRead ? 1 : 0,
          'is_starred': thread.isStarred ? 1 : 0,
          'folder_kind': thread.folderKind,
          'labels': jsonEncode(thread.labels),
          'has_attachments': thread.hasAttachments ? 1 : 0,
        },
        conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<ThreadModel>> getThreads({
    required String mailboxId,
    required String folderKind,
  }) async {
    final db = await database;
    final results = await db.query(
      'threads',
      where: 'mailbox_id = ? AND folder_kind = ?',
      whereArgs: [mailboxId, folderKind],
      orderBy: 'last_message_at DESC',
    );

    return results.map(_rowToThread).toList();
  }

  @override
  Future<List<ThreadModel>> searchLocalThreads({
    required String mailboxId,
    required String query,
  }) async {
    final db = await database;
    final likePattern = '%$query%';
    final results = await db.query(
      'threads',
      where: 'mailbox_id = ? AND (subject LIKE ? OR snippet LIKE ? OR sender LIKE ?)',
      whereArgs: [mailboxId, likePattern, likePattern, likePattern],
      orderBy: 'last_message_at DESC',
    );
    return results.map(_rowToThread).toList();
  }

  ThreadModel _rowToThread(Map<String, dynamic> row) {
    List<String> labels = [];
    try {
      final decoded = jsonDecode(row['labels'] as String? ?? '[]');
      if (decoded is List) {
        labels = decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}

    return ThreadModel(
      id: row['id'] as String,
      mailboxId: row['mailbox_id'] as String,
      subject: row['subject'] as String,
      snippet: row['snippet'] as String,
      sender: row['sender'] as String,
      lastMessageAt: DateTime.tryParse(row['last_message_at'] as String) ?? DateTime.now(),
      messageCount: row['message_count'] as int? ?? 1,
      isRead: (row['is_read'] as int? ?? 0) == 1,
      isStarred: (row['is_starred'] as int? ?? 0) == 1,
      folderKind: row['folder_kind'] as String? ?? 'inbox',
      labels: labels,
      hasAttachments: (row['has_attachments'] as int? ?? 0) == 1,
    );
  }

  @override
  Future<void> updateThreadFlags(
    String threadId, {
    bool? isRead,
    bool? isStarred,
    String? folderKind,
  }) async {
    final db = await database;
    final Map<String, dynamic> updates = {};
    if (isRead != null) updates['is_read'] = isRead ? 1 : 0;
    if (isStarred != null) updates['is_starred'] = isStarred ? 1 : 0;
    if (folderKind != null) updates['folder_kind'] = folderKind;

    if (updates.isNotEmpty) {
      await db.update(
        'threads',
        updates,
        where: 'id = ?',
        whereArgs: [threadId],
      );
    }
  }

  @override
  Future<void> deleteThread(String threadId) async {
    final db = await database;
    await db.delete('threads', where: 'id = ?', whereArgs: [threadId]);
  }

  @override
  Future<void> saveMessages(List<MessageModel> messages) async {
    final db = await database;
    final batch = db.batch();
    for (final message in messages) {
      batch.insert(
        'messages',
        {
          'id': message.id,
          'mailbox_id': message.mailboxId,
          'thread_id': message.threadId,
          'from_address': message.fromAddress,
          'to_addresses': jsonEncode(message.toAddresses),
          'subject': message.subject,
          'snippet': message.snippet,
          'body_text': message.bodyText,
          'body_html': message.bodyHtml,
          'received_at': message.receivedAt.toIso8601String(),
          'is_read': message.isRead ? 1 : 0,
          'is_starred': message.isStarred ? 1 : 0,
          'attachments': jsonEncode(message.attachments),
          'security_verdicts': jsonEncode(message.securityVerdicts),
        },
        conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<MessageModel>> getMessagesForThread(String threadId) async {
    final db = await database;
    final results = await db.query(
      'messages',
      where: 'thread_id = ?',
      whereArgs: [threadId],
      orderBy: 'received_at ASC',
    );

    return results.map((row) {
      List<String> toAddresses = [];
      try {
        final decoded = jsonDecode(row['to_addresses'] as String? ?? '[]');
        if (decoded is List) {
          toAddresses = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}

      List<String> attachments = [];
      try {
        final decoded = jsonDecode(row['attachments'] as String? ?? '[]');
        if (decoded is List) {
          attachments = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}

      Map<String, dynamic> verdicts = {};
      try {
        final decoded = jsonDecode(row['security_verdicts'] as String? ?? '{}');
        if (decoded is Map<String, dynamic>) {
          verdicts = decoded;
        }
      } catch (_) {}

      return MessageModel(
        id: row['id'] as String,
        mailboxId: row['mailbox_id'] as String,
        threadId: row['thread_id'] as String,
        fromAddress: row['from_address'] as String,
        toAddresses: toAddresses,
        subject: row['subject'] as String,
        snippet: row['snippet'] as String,
        bodyText: row['body_text'] as String,
        bodyHtml: row['body_html'] as String? ?? '',
        receivedAt: DateTime.tryParse(row['received_at'] as String) ?? DateTime.now(),
        isRead: (row['is_read'] as int? ?? 0) == 1,
        isStarred: (row['is_starred'] as int? ?? 0) == 1,
        attachments: attachments,
        securityVerdicts: verdicts,
      );
    }).toList();
  }

  @override
  Future<void> enqueuePendingAction(PendingAction action) async {
    final db = await database;
    await db.insert(
      'pending_actions_queue',
      action.toMap(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<PendingAction>> getPendingActions({String? mailboxId}) async {
    final db = await database;
    final results = mailboxId != null && mailboxId.isNotEmpty
        ? await db.query(
            'pending_actions_queue',
            where: 'mailbox_id = ?',
            whereArgs: [mailboxId],
            orderBy: 'created_at ASC',
          )
        : await db.query(
            'pending_actions_queue',
            orderBy: 'created_at ASC',
          );
    return results.map(PendingAction.fromMap).toList();
  }

  @override
  Future<void> deletePendingAction(String actionId) async {
    final db = await database;
    await db.delete('pending_actions_queue', where: 'id = ?', whereArgs: [actionId]);
  }

  @override
  Future<void> updatePendingActionRetry(String actionId, int retryCount, String? lastError) async {
    final db = await database;
    await db.update(
      'pending_actions_queue',
      {
        'retry_count': retryCount,
        'last_error': lastError,
      },
      where: 'id = ?',
      whereArgs: [actionId],
    );
  }

  @override
  Future<void> setPreference(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_preferences',
      {'key': key, 'value': value},
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String?> getPreference(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_preferences',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> removePreference(String key) async {
    final db = await database;
    await db.delete('app_preferences', where: 'key = ?', whereArgs: [key]);
  }

  @override
  Future<void> clearAll() async {
    final db = await database;
    await db.delete('threads');
    await db.delete('messages');
    await db.delete('pending_actions_queue');
    await db.delete('app_preferences');
  }
}

class InMemoryDatabaseAdapter implements DatabaseInterface {
  final Map<String, ThreadModel> _threads = {};
  final Map<String, MessageModel> _messages = {};
  final Map<String, PendingAction> _pendingActions = {};
  final Map<String, String> _preferences = {};

  @override
  Future<void> saveThreads(List<ThreadModel> threads) async {
    for (final t in threads) {
      _threads[t.id] = t;
    }
  }

  @override
  Future<List<ThreadModel>> getThreads({
    required String mailboxId,
    required String folderKind,
  }) async {
    final list = _threads.values
        .where((t) => t.mailboxId == mailboxId && t.folderKind == folderKind)
        .toList();
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return list;
  }

  @override
  Future<List<ThreadModel>> searchLocalThreads({
    required String mailboxId,
    required String query,
  }) async {
    final q = query.toLowerCase();
    final list = _threads.values
        .where((t) =>
            t.mailboxId == mailboxId &&
            (t.subject.toLowerCase().contains(q) ||
                t.snippet.toLowerCase().contains(q) ||
                t.sender.toLowerCase().contains(q)))
        .toList();
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return list;
  }

  @override
  Future<void> updateThreadFlags(
    String threadId, {
    bool? isRead,
    bool? isStarred,
    String? folderKind,
  }) async {
    final existing = _threads[threadId];
    if (existing != null) {
      _threads[threadId] = existing.copyWith(
        isRead: isRead ?? existing.isRead,
        isStarred: isStarred ?? existing.isStarred,
        folderKind: folderKind ?? existing.folderKind,
      );
    }
  }

  @override
  Future<void> deleteThread(String threadId) async {
    _threads.remove(threadId);
    _messages.removeWhere((_, m) => m.threadId == threadId);
  }

  @override
  Future<void> saveMessages(List<MessageModel> messages) async {
    for (final m in messages) {
      _messages[m.id] = m;
    }
  }

  @override
  Future<List<MessageModel>> getMessagesForThread(String threadId) async {
    final list = _messages.values.where((m) => m.threadId == threadId).toList();
    list.sort((a, b) => a.receivedAt.compareTo(b.receivedAt));
    return list;
  }

  @override
  Future<void> enqueuePendingAction(PendingAction action) async {
    _pendingActions[action.id] = action;
  }

  @override
  Future<List<PendingAction>> getPendingActions({String? mailboxId}) async {
    var list = _pendingActions.values.toList();
    if (mailboxId != null && mailboxId.isNotEmpty) {
      list = list.where((a) => a.mailboxId == mailboxId).toList();
    }
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<void> deletePendingAction(String actionId) async {
    _pendingActions.remove(actionId);
  }

  @override
  Future<void> updatePendingActionRetry(String actionId, int retryCount, String? lastError) async {
    final item = _pendingActions[actionId];
    if (item != null) {
      _pendingActions[actionId] = item.copyWith(
        retryCount: retryCount,
        lastError: lastError,
      );
    }
  }

  @override
  Future<void> setPreference(String key, String value) async {
    _preferences[key] = value;
  }

  @override
  Future<String?> getPreference(String key) async => _preferences[key];

  @override
  Future<void> removePreference(String key) async {
    _preferences.remove(key);
  }

  @override
  Future<void> clearAll() async {
    _threads.clear();
    _messages.clear();
    _pendingActions.clear();
    _preferences.clear();
  }
}

class LocalDatabaseService {
  final DatabaseInterface _adapter;

  LocalDatabaseService([DatabaseInterface? adapter])
      : _adapter = adapter ?? _createDefaultAdapter();

  static DatabaseInterface _createDefaultAdapter() {
    if (kIsWeb) {
      return InMemoryDatabaseAdapter();
    }
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        return InMemoryDatabaseAdapter();
      }
    } catch (_) {
      // Platform check may fail on non-IO runtimes
    }
    return SqfliteDatabaseAdapter();
  }

  Future<void> saveThreads(List<ThreadModel> threads) => _adapter.saveThreads(threads);

  Future<List<ThreadModel>> getThreads({
    required String mailboxId,
    required String folderKind,
  }) =>
      _adapter.getThreads(mailboxId: mailboxId, folderKind: folderKind);

  Future<List<ThreadModel>> searchLocalThreads({
    required String mailboxId,
    required String query,
  }) =>
      _adapter.searchLocalThreads(mailboxId: mailboxId, query: query);

  Future<void> updateThreadFlags(
    String threadId, {
    bool? isRead,
    bool? isStarred,
    String? folderKind,
  }) =>
      _adapter.updateThreadFlags(
        threadId,
        isRead: isRead,
        isStarred: isStarred,
        folderKind: folderKind,
      );

  Future<void> deleteThread(String threadId) => _adapter.deleteThread(threadId);

  Future<void> saveMessages(List<MessageModel> messages) => _adapter.saveMessages(messages);

  Future<List<MessageModel>> getMessagesForThread(String threadId) =>
      _adapter.getMessagesForThread(threadId);

  Future<void> enqueuePendingAction(PendingAction action) =>
      _adapter.enqueuePendingAction(action);

  Future<List<PendingAction>> getPendingActions({String? mailboxId}) =>
      _adapter.getPendingActions(mailboxId: mailboxId);

  Future<void> deletePendingAction(String actionId) =>
      _adapter.deletePendingAction(actionId);

  Future<void> updatePendingActionRetry(String actionId, int retryCount, String? lastError) =>
      _adapter.updatePendingActionRetry(actionId, retryCount, lastError);

  Future<void> setPreference(String key, String value) =>
      _adapter.setPreference(key, value);

  Future<String?> getPreference(String key) => _adapter.getPreference(key);

  Future<void> removePreference(String key) => _adapter.removePreference(key);

  Future<void> clearAll() => _adapter.clearAll();
}
