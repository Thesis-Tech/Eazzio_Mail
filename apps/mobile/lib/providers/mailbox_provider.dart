import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/attachment_item.dart';
import '../models/thread_model.dart';
import '../models/message_model.dart';
import '../models/pending_action.dart';
import '../services/mailbox_service.dart';
import '../services/websocket_service.dart';
import '../services/local_database_service.dart';
import '../services/offline_sync_engine.dart';
import '../services/push_notification_service.dart';
import '../services/search_query_parser.dart';

class MailboxProvider extends ChangeNotifier {
  static const List<String> defaultCategories = [
    'Primary',
    'Social',
    'Updates',
    'Promotions',
  ];

  MailboxService _mailboxService;
  MobileWebSocketService? _wsService;
  final LocalDatabaseService _localDb;
  late OfflineSyncEngine _syncEngine;

  List<ThreadModel> _threads = [];
  final Map<String, List<MessageModel>> _threadMessages = {};
  final Map<String, Map<String, dynamic>> _draftMetadata = {};
  bool _isLoading = false;
  bool _isSearchingServer = false;
  List<ThreadModel>? _serverSearchResults;
  String _currentFolder = 'inbox';
  String _searchQuery = '';
  String? _error;
  String? _latestArrivalAlert;
  PushNotificationPayload? _latestArrivalPayload;

  String _emailSignature = '';
  bool _signatureEnabled = true;
  List<String> _customLabels = [];
  List<String> _blockedSenders = [];

  MailboxProvider({
    MailboxService? mailboxService,
    MobileWebSocketService? wsService,
    LocalDatabaseService? localDb,
    OfflineSyncEngine? syncEngine,
  })  : _mailboxService = mailboxService ?? MailboxService(),
        _wsService = wsService,
        _localDb = localDb ?? LocalDatabaseService() {
    _syncEngine = syncEngine ??
        OfflineSyncEngine(
          localDb: _localDb,
          mailboxService: _mailboxService,
        );
    _setupWebSocketListeners();
    _syncEngine.addListener(notifyListeners);
  }

  OfflineSyncEngine get syncEngine => _syncEngine;
  LocalDatabaseService get localDb => _localDb;
  String? get latestArrivalAlert => _latestArrivalAlert;
  PushNotificationPayload? get latestArrivalPayload => _latestArrivalPayload;
  MobileWebSocketService? get wsService => _wsService;
  bool get isOnline => _syncEngine.isOnline;
  int get pendingOfflineActions => _syncEngine.pendingActionCount;

  String get emailSignature => _emailSignature;
  bool get signatureEnabled => _signatureEnabled;
  List<String> get customLabels => List.unmodifiable(_customLabels);
  List<String> get allCategories => List.unmodifiable([...defaultCategories, ..._customLabels]);
  List<String> get blockedSenders => List.unmodifiable(_blockedSenders);

  String _activeMailboxId = 'primary';
  String? _activeUserEmail;

  String get activeMailboxId => _activeMailboxId;

  bool isSenderBlocked(String sender) {
    final normalized = sender.trim().toLowerCase();
    return _blockedSenders.any((blocked) =>
        normalized == blocked || normalized.contains('<$blocked>') || normalized.contains(blocked));
  }

  Future<int> setOnlineStatus(bool online) async {
    return await _syncEngine.setOnlineStatus(online);
  }

  void _resetInMemoryMailboxState() {
    _threads = [];
    _threadMessages.clear();
    _draftMetadata.clear();
    _serverSearchResults = null;
    _isSearchingServer = false;
    _searchQuery = '';
    _currentFolder = 'inbox';
    _error = null;
    _latestArrivalAlert = null;
    _latestArrivalPayload = null;
  }

  void clearSession() {
    _resetInMemoryMailboxState();
    _activeMailboxId = 'primary';
    _activeUserEmail = null;
    _emailSignature = '';
    _signatureEnabled = true;
    _customLabels = [];
    _blockedSenders = [];
    _wsService?.disconnect();
    notifyListeners();
  }

  Future<void> purgeShowcaseThreads() async {
    final showcaseIds = _threads
        .where((t) => t.id.startsWith('thread-showcase-'))
        .map((t) => t.id)
        .toList();
    if (showcaseIds.isEmpty) return;
    _threads.removeWhere((t) => t.id.startsWith('thread-showcase-'));
    for (final id in showcaseIds) {
      _threadMessages.remove(id);
      await _localDb.deleteThread(id);
    }
    notifyListeners();
  }

  void updateAuth({String? token, String? userEmail, String? mailboxId}) {
    final nextMailbox = (mailboxId != null && mailboxId.isNotEmpty) ? mailboxId : _activeMailboxId;
    final nextEmail = (userEmail != null && userEmail.isNotEmpty) ? userEmail.trim().toLowerCase() : _activeUserEmail;
    final switchedAccount = nextMailbox != _activeMailboxId ||
        (_activeUserEmail != null && nextEmail != null && nextEmail != _activeUserEmail);

    if (switchedAccount) {
      _resetInMemoryMailboxState();
      _wsService?.disconnect();
    }

    _activeMailboxId = nextMailbox;
    if (nextEmail != null) {
      _activeUserEmail = nextEmail;
    }

    _syncEngine.removeListener(notifyListeners);
    _syncEngine.dispose();
    _mailboxService = MailboxService(
      token: token,
      userEmail: userEmail ?? _activeUserEmail,
    );
    _syncEngine = OfflineSyncEngine(
      localDb: _localDb,
      mailboxService: _mailboxService,
      mailboxIdFilter: _activeMailboxId,
    );
    _syncEngine.addListener(notifyListeners);
    unawaited(loadMailboxPreferences());
    notifyListeners();
  }

  Future<void> loadMailboxPreferences() async {
    try {
      final sigText = await _localDb.getPreference('sig_text_$_activeMailboxId');
      final sigEnabled = await _localDb.getPreference('sig_enabled_$_activeMailboxId');
      final labelsRaw = await _localDb.getPreference('labels_$_activeMailboxId');
      final blockedRaw = await _localDb.getPreference('blocked_$_activeMailboxId');

      _emailSignature = sigText ?? '';
      _signatureEnabled = sigEnabled == null ? true : sigEnabled == 'true';

      if (labelsRaw != null && labelsRaw.isNotEmpty) {
        final decoded = jsonDecode(labelsRaw);
        if (decoded is List) {
          _customLabels = decoded.map((e) => e.toString()).toList();
        }
      } else {
        _customLabels = [];
      }

      if (blockedRaw != null && blockedRaw.isNotEmpty) {
        final decoded = jsonDecode(blockedRaw);
        if (decoded is List) {
          _blockedSenders = decoded.map((e) => e.toString().toLowerCase()).toList();
        }
      } else {
        _blockedSenders = [];
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setEmailSignature({required String signature, required bool enabled}) async {
    _emailSignature = signature.trim();
    _signatureEnabled = enabled;
    await _localDb.setPreference('sig_text_$_activeMailboxId', _emailSignature);
    await _localDb.setPreference('sig_enabled_$_activeMailboxId', enabled ? 'true' : 'false');
    notifyListeners();
  }

  Future<bool> addCustomLabel(String label) async {
    final clean = label.trim();
    if (clean.isEmpty) return false;
    final lower = clean.toLowerCase();
    final alreadyExists = allCategories.any((c) => c.toLowerCase() == lower);
    if (alreadyExists) return false;

    _customLabels = [..._customLabels, clean];
    await _localDb.setPreference('labels_$_activeMailboxId', jsonEncode(_customLabels));
    notifyListeners();
    return true;
  }

  Future<void> removeCustomLabel(String label) async {
    _customLabels = _customLabels.where((l) => l.toLowerCase() != label.toLowerCase()).toList();
    await _localDb.setPreference('labels_$_activeMailboxId', jsonEncode(_customLabels));
    notifyListeners();
  }

  Future<bool> blockSender(String email) async {
    final clean = email.trim().toLowerCase();
    if (clean.isEmpty || !clean.contains('@')) return false;
    if (_blockedSenders.contains(clean)) return false;

    _blockedSenders = [..._blockedSenders, clean];
    await _localDb.setPreference('blocked_$_activeMailboxId', jsonEncode(_blockedSenders));
    notifyListeners();
    return true;
  }

  Future<void> unblockSender(String email) async {
    final clean = email.trim().toLowerCase();
    _blockedSenders = _blockedSenders.where((e) => e != clean).toList();
    await _localDb.setPreference('blocked_$_activeMailboxId', jsonEncode(_blockedSenders));
    notifyListeners();
  }

  void _setupWebSocketListeners() {
    if (_wsService != null) {
      _wsService!.onNewEmail = (thread) async {
        final exists = _threads.any((t) => t.id == thread.id);
        if (!exists) {
          _threads.insert(0, thread);
          _latestArrivalAlert = 'New email from ${thread.sender}: ${thread.subject}';
          _latestArrivalPayload = PushNotificationPayload(
            messageId: 'ws_${thread.id}',
            threadId: thread.id,
            mailboxId: thread.mailboxId.isNotEmpty ? thread.mailboxId : _activeMailboxId,
            fromAddress: thread.sender,
            subject: thread.subject,
            snippet: thread.snippet,
          );
          await _localDb.saveThreads([thread]);
          notifyListeners();
        }
      };

      _wsService!.onThreadUpdate = (threadId, action) async {
        if (action == 'delete' || action == 'archive') {
          _threads.removeWhere((t) => t.id == threadId);
          if (action == 'delete') {
            await _localDb.deleteThread(threadId);
          } else {
            await _localDb.updateThreadFlags(threadId, folderKind: 'archive');
          }
          notifyListeners();
        }
      };

      _wsService!.onMailRead = (threadId, isRead) async {
        final idx = _threads.indexWhere((t) => t.id == threadId);
        if (idx != -1) {
          _threads[idx] = _threads[idx].copyWith(isRead: isRead);
          await _localDb.updateThreadFlags(threadId, isRead: isRead);
          notifyListeners();
        }
      };

      _wsService!.onThreadDeleted = (threadId) async {
        _threads.removeWhere((t) => t.id == threadId);
        await _localDb.deleteThread(threadId);
        notifyListeners();
      };
    }
  }

  void connectWebSocket({required String mailboxId, String? token}) {
    if (_wsService == null) {
      _wsService = MobileWebSocketService(token: token);
      _setupWebSocketListeners();
    }
    _wsService!.connect(mailboxId: mailboxId);
  }

  void showArrivalBanner(PushNotificationPayload payload) {
    _latestArrivalPayload = payload;
    _latestArrivalAlert = 'New email from ${payload.fromAddress}: ${payload.subject}';
    notifyListeners();
  }

  void clearArrivalBanner() {
    _latestArrivalPayload = null;
    _latestArrivalAlert = null;
    notifyListeners();
  }

  void clearArrivalAlert() {
    _latestArrivalAlert = null;
    _latestArrivalPayload = null;
    notifyListeners();
  }

  List<ThreadModel> get threads {
    if (_serverSearchResults != null) {
      return _serverSearchResults!;
    }
    if (_searchQuery.isEmpty) {
      return _threads.where((t) => t.folderKind == _currentFolder).toList();
    }
    final filters = SearchQueryParser.parse(_searchQuery);
    return _threads.where((t) => t.folderKind == _currentFolder && filters.matches(t)).toList();
  }

  List<ThreadModel> get allThreads => _threads;
  bool get isLoading => _isLoading;
  bool get isSearchingServer => _isSearchingServer;
  List<ThreadModel>? get serverSearchResults => _serverSearchResults;
  String get currentFolder => _currentFolder;
  String get searchQuery => _searchQuery;
  String? get error => _error;
  int get unreadCount => _threads.where((t) => !t.isRead && t.folderKind == 'inbox').length;

  void updateService(MailboxService service) {
    _mailboxService = service;
    notifyListeners();
  }

  void setFolder(String folder) {
    _currentFolder = folder;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    if (query.trim().isEmpty) {
      _serverSearchResults = null;
      _isSearchingServer = false;
    }
    notifyListeners();
  }

  /// Search local SQLite as the single source of truth first, then optionally query server
  Future<void> searchServer({required String query, String? mailboxId}) async {
    _searchQuery = query;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _serverSearchResults = null;
      _isSearchingServer = false;
      notifyListeners();
      return;
    }

    _isSearchingServer = true;
    notifyListeners();

    // 1. Immediately search local SQLite database (single source of truth)
    if (mailboxId != null && mailboxId.isNotEmpty) {
      try {
        final localMatches = await _localDb.searchLocalThreads(
          mailboxId: mailboxId,
          query: trimmed,
        );
        if (localMatches.isNotEmpty) {
          _serverSearchResults = localMatches;
          notifyListeners();
        }
      } catch (_) {}
    }

    // 2. If online, fetch from backend search API
    if (_syncEngine.isOnline) {
      try {
        final results = await _mailboxService.searchThreads(
          query: trimmed,
          mailboxId: mailboxId,
        );

        if (results.isNotEmpty) {
          _serverSearchResults = results;
          // Cache server results into local DB
          await _localDb.saveThreads(results);
        } else if (_serverSearchResults == null) {
          final filters = SearchQueryParser.parse(trimmed);
          _serverSearchResults = _threads.where((t) => filters.matches(t)).toList();
        }
      } catch (_) {
        if (_serverSearchResults == null) {
          final filters = SearchQueryParser.parse(trimmed);
          _serverSearchResults = _threads.where((t) => filters.matches(t)).toList();
        }
      }
    } else {
      if (_serverSearchResults == null) {
        final filters = SearchQueryParser.parse(trimmed);
        _serverSearchResults = _threads.where((t) => filters.matches(t)).toList();
      }
    }

    _isSearchingServer = false;
    notifyListeners();
  }

  void clearSearch() {
    _searchQuery = '';
    _serverSearchResults = null;
    _isSearchingServer = false;
    notifyListeners();
  }

  void setThreads(List<ThreadModel> threads) {
    _threads = List.from(threads);
    _localDb.saveThreads(_threads);
    notifyListeners();
  }

  void _mergeThreads(List<ThreadModel> incoming, {String? replaceFolderKind}) {
    final map = <String, ThreadModel>{
      for (final t in _threads) t.id: t,
    };
    if (replaceFolderKind != null) {
      final incomingIds = incoming.map((t) => t.id).toSet();
      map.removeWhere((id, t) =>
          t.folderKind == replaceFolderKind && !incomingIds.contains(id));
    }
    for (final t in incoming) {
      map[t.id] = t;
    }
    _threads = map.values.toList()
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
  }

  /// Loads threads with SQLite local database as the single source of truth
  Future<void> loadThreads({required String mailboxId, String? folderKind}) async {
    if (mailboxId.isNotEmpty) {
      _activeMailboxId = mailboxId;
    }
    final targetFolder = folderKind ?? _currentFolder;
    _isLoading = true;
    _error = null;
    notifyListeners();

    await loadMailboxPreferences();

    // 1. Always read from SQLite first (instant offline UI)
    try {
      final foldersToLoad = folderKind != null
          ? <String>[folderKind]
          : <String>{targetFolder, 'inbox', 'sent', 'drafts', 'snoozed', 'archive', 'spam', 'trash'}.toList();

      final cachedAll = <ThreadModel>[];
      for (final f in foldersToLoad) {
        final rows = await _localDb.getThreads(mailboxId: mailboxId, folderKind: f);
        cachedAll.addAll(rows);
      }

      if (cachedAll.isNotEmpty) {
        _mergeThreads(cachedAll);
        _isLoading = false;
        notifyListeners();
      }
    } catch (_) {}

    // 2. If online, sync from server and update local DB
    if (_syncEngine.isOnline) {
      try {
        final items = await _mailboxService
            .fetchThreads(
              mailboxId: mailboxId,
              folderKind: targetFolder,
            )
            .timeout(const Duration(seconds: 4), onTimeout: () => []);
        if (items.isNotEmpty) {
          _mergeThreads(items, replaceFolderKind: targetFolder);
          await _localDb.saveThreads(items);
        }
      } catch (e) {
        if (_threads.isEmpty) {
          _error = e.toString();
        }
      } finally {
        _isLoading = false;
        notifyListeners();
      }
    } else {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<MessageModel>> loadThreadMessages({
    required String mailboxId,
    required String threadId,
  }) async {
    if (_threadMessages.containsKey(threadId)) {
      return _threadMessages[threadId]!;
    }

    // 1. Read from SQLite first
    try {
      final localMsgs = await _localDb.getMessagesForThread(threadId);
      if (localMsgs.isNotEmpty) {
        _threadMessages[threadId] = localMsgs;
        notifyListeners();
        return localMsgs;
      }
    } catch (_) {}

    // 2. Fetch from server if online
    if (_syncEngine.isOnline) {
      try {
        final messages = await _mailboxService.fetchThreadMessages(
          mailboxId: mailboxId,
          threadId: threadId,
        );
        if (messages.isNotEmpty) {
          _threadMessages[threadId] = messages;
          await _localDb.saveMessages(messages);
          notifyListeners();
          return messages;
        }
      } catch (_) {}
    }

    // 3. Fallback local preview / showcase message
    final matchingThreads = _threads.where((t) => t.id == threadId);
    final parentThread = matchingThreads.isNotEmpty ? matchingThreads.first : null;
    final isShowcase = threadId.startsWith('thread-showcase-');
    final sender = parentThread?.sender ?? 'security@eazzio.com';
    final subject = parentThread?.subject ?? 'Quarterly Security Briefing & Policy';
    final snippet = parentThread?.snippet ??
        'Please review the attached security briefing and architecture specification.';
    final recipient = _activeUserEmail ?? 'me';

    final showcaseMessages = [
      MessageModel(
        id: 'msg-$threadId',
        mailboxId: mailboxId,
        threadId: threadId,
        fromAddress: sender,
        toAddresses: [isShowcase ? 'rahul@eazzio.com' : recipient],
        subject: subject,
        snippet: snippet,
        bodyText: snippet,
        bodyHtml: isShowcase
            ? '''
          <h3>$subject</h3>
          <p>Dear Rahul,</p>
          <p>$snippet</p>
          <table border="1">
            <tr><th>Component</th><th>Status</th><th>Algorithm</th></tr>
            <tr><td>MIME Storage</td><td>Encrypted</td><td>AES-256-GCM</td></tr>
            <tr><td>Key Custody</td><td>Isolated</td><td>Zero-Knowledge Vault</td></tr>
          </table>
          <p>Attached are the executive summary PDF and architecture diagram for your review.</p>
          <img src="https://tracking.beacon.com/pixel.gif" width="1" height="1" alt="Tracker" />
          <img src="https://images.unsplash.com/photo-1563986768609-322da13575f3?w=500" alt="Eazzio Security Shield" />
        '''
            : '<p>${const HtmlEscape().convert(snippet)}</p>',
        receivedAt: parentThread?.lastMessageAt ??
            DateTime.now().subtract(const Duration(minutes: 15)),
        attachments: isShowcase &&
                (parentThread?.hasAttachments == true ||
                    snippet.toLowerCase().contains('attached'))
            ? ['Security_Policy_Q4.pdf', 'Architecture_Diagram.png', 'audit_report.docx']
            : const [],
      ),
    ];
    _threadMessages[threadId] = showcaseMessages;
    await _localDb.saveMessages(showcaseMessages);
    notifyListeners();
    return showcaseMessages;
  }

  Future<bool> sendEmail({
    required List<String> to,
    List<String> cc = const [],
    List<String> bcc = const [],
    required String subject,
    required String bodyText,
    String? bodyHtml,
    List<String> attachments = const [],
    String? draftIdToRemove,
  }) async {
    final targetMailboxId = _activeMailboxId;
    // 1. Optimistic local message & thread creation
    final newThread = ThreadModel(
      id: 'thread_${DateTime.now().millisecondsSinceEpoch}',
      mailboxId: targetMailboxId,
      subject: subject,
      snippet: bodyText,
      sender: 'me',
      lastMessageAt: DateTime.now(),
      isRead: true,
      folderKind: 'sent',
      hasAttachments: attachments.isNotEmpty,
    );
    _threads.insert(0, newThread);
    await _localDb.saveThreads([newThread]);

    final sentMessage = MessageModel(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      mailboxId: targetMailboxId,
      threadId: newThread.id,
      fromAddress: _mailboxService.userEmail ?? 'me',
      toAddresses: to,
      subject: subject,
      snippet: bodyText,
      bodyText: bodyText,
      bodyHtml: bodyHtml ?? '<p>$bodyText</p>',
      receivedAt: DateTime.now(),
      isRead: true,
      attachments: attachments,
    );
    _threadMessages[newThread.id] = [sentMessage];
    await _localDb.saveMessages([sentMessage]);

    if (draftIdToRemove != null) {
      _threads.removeWhere((t) => t.id == draftIdToRemove);
      _draftMetadata.remove(draftIdToRemove);
      await _localDb.deleteThread(draftIdToRemove);
      await _localDb.removePreference('draft_meta_$draftIdToRemove');
    }
    notifyListeners();

    // 2. Queue action in replay queue
    await _syncEngine.queueAction(
      mailboxId: targetMailboxId,
      threadId: newThread.id,
      actionType: PendingActionType.send,
      payload: {
        'to': to,
        'cc': cc,
        'bcc': bcc,
        'subject': subject,
        'bodyText': bodyText,
        'bodyHtml': bodyHtml,
        'attachments': attachments,
      },
    );

    return true;
  }

  Future<void> addLocalReplyToThread({
    required String threadId,
    required String fromAddress,
    required List<String> to,
    required String subject,
    required String bodyText,
  }) async {
    final replyMsg = MessageModel(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      mailboxId: _activeMailboxId,
      threadId: threadId,
      fromAddress: fromAddress,
      toAddresses: to,
      subject: subject,
      snippet: bodyText,
      bodyText: bodyText,
      bodyHtml: '<p>$bodyText</p>',
      receivedAt: DateTime.now(),
      isRead: true,
    );
    final existing = List<MessageModel>.from(_threadMessages[threadId] ?? []);
    existing.add(replyMsg);
    _threadMessages[threadId] = existing;
    await _localDb.saveMessages([replyMsg]);
    notifyListeners();
  }

  Future<void> saveDraft({
    required String draftId,
    required List<String> to,
    List<String> cc = const [],
    List<String> bcc = const [],
    required String subject,
    required String bodyText,
    String? bodyHtml,
    List<String> attachments = const [],
    List<AttachmentItem> attachmentItems = const [],
  }) async {
    final draftThread = ThreadModel(
      id: draftId,
      mailboxId: _activeMailboxId,
      subject: subject.isEmpty ? '(Draft) No Subject' : subject,
      snippet: bodyText.isEmpty ? 'No draft content' : bodyText,
      sender: 'Draft',
      lastMessageAt: DateTime.now(),
      isRead: true,
      folderKind: 'drafts',
      hasAttachments: attachments.isNotEmpty || attachmentItems.isNotEmpty,
    );

    final idx = _threads.indexWhere((t) => t.id == draftId);
    if (idx != -1) {
      _threads[idx] = draftThread;
    } else {
      _threads.insert(0, draftThread);
    }

    final metadata = <String, dynamic>{
      'to': List<String>.from(to),
      'cc': List<String>.from(cc),
      'bcc': List<String>.from(bcc),
      'subject': subject,
      'bodyText': bodyText,
      'bodyHtml': bodyHtml ?? '',
      'attachments': List<String>.from(attachments),
      'attachmentItems': attachmentItems.map((item) => item.toJson()).toList(),
    };
    _draftMetadata[draftId] = metadata;

    await _localDb.saveThreads([draftThread]);
    await _localDb.setPreference('draft_meta_$draftId', jsonEncode(metadata));
    notifyListeners();
  }

  Future<Map<String, dynamic>?> getDraftMetadata(String draftId) async {
    if (_draftMetadata.containsKey(draftId)) {
      return _draftMetadata[draftId];
    }
    try {
      final raw = await _localDb.getPreference('draft_meta_$draftId');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _draftMetadata[draftId] = decoded;
          return decoded;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> snoozeThread(String threadId, DateTime snoozeUntil) async {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx != -1) {
      final t = _threads[idx];
      _threads[idx] = t.copyWith(folderKind: 'snoozed');
      await _localDb.updateThreadFlags(threadId, folderKind: 'snoozed');
      notifyListeners();

      await _syncEngine.queueAction(
        mailboxId: t.mailboxId,
        threadId: t.id,
        actionType: PendingActionType.move,
        payload: {
          'targetFolder': 'snoozed',
          'snoozeUntil': snoozeUntil.toIso8601String(),
        },
      );
      unawaited(_mailboxService.snoozeThread(
        messageId: t.id,
        snoozeUntil: snoozeUntil.toIso8601String(),
      ));
    }
  }

  void toggleStar(String threadId) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx != -1) {
      final t = _threads[idx];
      final newStarred = !t.isStarred;
      _threads[idx] = t.copyWith(isStarred: newStarred);
      _localDb.updateThreadFlags(threadId, isStarred: newStarred);
      notifyListeners();

      _syncEngine.queueAction(
        mailboxId: t.mailboxId,
        threadId: t.id,
        actionType: newStarred ? PendingActionType.star : PendingActionType.unstar,
      );
    }
  }

  void markAsRead(String threadId, bool isRead) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx != -1) {
      final t = _threads[idx];
      _threads[idx] = t.copyWith(isRead: isRead);
      _localDb.updateThreadFlags(threadId, isRead: isRead);
      notifyListeners();

      _syncEngine.queueAction(
        mailboxId: t.mailboxId,
        threadId: t.id,
        actionType: isRead ? PendingActionType.markRead : PendingActionType.markUnread,
      );
    }
  }

  void archiveThread(String threadId) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx != -1) {
      final t = _threads[idx];
      _threads[idx] = t.copyWith(folderKind: 'archive');
      _localDb.updateThreadFlags(threadId, folderKind: 'archive');
      notifyListeners();

      _syncEngine.queueAction(
        mailboxId: t.mailboxId,
        threadId: t.id,
        actionType: PendingActionType.archive,
      );
    }
  }

  void deleteThread(String threadId) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx != -1) {
      final t = _threads[idx];
      _threads[idx] = t.copyWith(folderKind: 'trash');
      _localDb.updateThreadFlags(threadId, folderKind: 'trash');
      notifyListeners();

      _syncEngine.queueAction(
        mailboxId: t.mailboxId,
        threadId: t.id,
        actionType: PendingActionType.trash,
      );
    }
  }

  void restoreThread(ThreadModel thread, {int? atIndex}) {
    final existingIdx = _threads.indexWhere((t) => t.id == thread.id);
    if (existingIdx != -1) {
      _threads[existingIdx] = thread;
    } else {
      if (atIndex != null && atIndex >= 0 && atIndex <= _threads.length) {
        _threads.insert(atIndex, thread);
      } else {
        _threads.insert(0, thread);
      }
    }
    _localDb.saveThreads([thread]);
    notifyListeners();

    _syncEngine.queueAction(
      mailboxId: thread.mailboxId,
      threadId: thread.id,
      actionType: PendingActionType.move,
      payload: {'targetFolder': thread.folderKind},
    );
  }

  @override
  void dispose() {
    _wsService?.dispose();
    _syncEngine.removeListener(notifyListeners);
    _syncEngine.dispose();
    super.dispose();
  }
}
