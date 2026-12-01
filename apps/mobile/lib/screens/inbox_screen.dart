import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../models/thread_model.dart';
import '../services/search_query_parser.dart';
import '../widgets/empty_state_illustration.dart';
import '../widgets/search_operator_bar.dart';
import 'message_detail_screen.dart';
import 'compose_screen.dart';

class InboxScreen extends StatefulWidget {
  final String folderKind;
  final bool showBackButton;

  const InboxScreen({
    super.key,
    this.folderKind = 'inbox',
    this.showBackButton = false,
  });

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _selectedCategory = 'Primary';
  final Set<String> _selectedThreadIds = {};
  bool get _isBatchMode => _selectedThreadIds.isNotEmpty;
  String? _selectedDetailThreadId;

  Timer? _searchDebounceTimer;
  bool _isSyncing = false;

  void _seedShowcase(MailboxProvider mailbox, String mailboxId) {
    mailbox.setThreads([
      ThreadModel(
        id: 'thread-showcase-1',
        mailboxId: mailboxId,
        subject: 'Quarterly Security Briefing & Policy',
        snippet: 'Please review the attached security briefing and architecture specification.',
        sender: 'security@eazzio.com',
        lastMessageAt: DateTime.now().subtract(const Duration(minutes: 15)),
        isRead: false,
        isStarred: true,
        folderKind: 'inbox',
        hasAttachments: true,
      ),
      ThreadModel(
        id: 'thread-showcase-2',
        mailboxId: mailboxId,
        subject: 'Eazzio Weekly Privacy Newsletter #42',
        snippet: 'Real-world styled newsletter with tables, tracking protection, and proxy image proxy.',
        sender: 'newsletter@eazzio.com',
        lastMessageAt: DateTime.now().subtract(const Duration(hours: 2)),
        isRead: true,
        isStarred: false,
        folderKind: 'inbox',
        hasAttachments: false,
      ),
      ThreadModel(
        id: 'thread-showcase-3',
        mailboxId: mailboxId,
        subject: 'Cloud Storage & Quota Metrics',
        snippet: 'Attached are the Q4 infrastructure and cloud storage utilization metrics.',
        sender: 'devops@eazzio.com',
        lastMessageAt: DateTime.now().subtract(const Duration(days: 1)),
        isRead: false,
        isStarred: false,
        folderKind: 'inbox',
        hasAttachments: true,
      ),
    ]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final mailbox = Provider.of<MailboxProvider>(context, listen: false);
      if (widget.folderKind == 'inbox' || widget.showBackButton) {
        mailbox.setFolder(widget.folderKind);
      }
      final mailboxId = auth.currentUser?.mailboxId ?? auth.currentUser?.id ?? 'primary';
      final isDemoAccount = auth.currentUser?.isDemoUser ?? false;
      if (widget.folderKind == 'inbox' && isDemoAccount && mailbox.allThreads.isEmpty) {
        _seedShowcase(mailbox, mailboxId);
      }
      if (auth.currentUser != null) {
        unawaited(() async {
          await mailbox.loadThreads(mailboxId: mailboxId, folderKind: widget.folderKind);
          if (!isDemoAccount) {
            await mailbox.purgeShowcaseThreads();
          }
        }());
      }
    });
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchQueryChanged(String query) {
    _searchDebounceTimer?.cancel();
    _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final mailbox = Provider.of<MailboxProvider>(context, listen: false);
      mailbox.searchServer(
        query: query,
        mailboxId: auth.currentUser?.mailboxId ?? auth.currentUser?.id ?? mailbox.activeMailboxId,
      );
    });
    setState(() {});
  }

  void _showSnoozeBottomSheet(BuildContext context, String threadId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.schedule_outlined, color: Color(0xFF00BFA5), size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Snooze until...',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.wb_sunny_outlined, color: Color(0xFF64748B)),
                  title: const Text('Later today (6:00 PM)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  onTap: () {
                    final now = DateTime.now();
                    var target = DateTime(now.year, now.month, now.day, 18, 0);
                    if (!target.isAfter(now)) {
                      target = target.add(const Duration(days: 1));
                    }
                    Navigator.pop(ctx);
                    Provider.of<MailboxProvider>(context, listen: false).snoozeThread(threadId, target);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Snoozed until 6:00 PM')));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.wb_twilight_outlined, color: Color(0xFF64748B)),
                  title: const Text('Tomorrow morning (8:00 AM)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  onTap: () {
                    final now = DateTime.now();
                    final target = DateTime(now.year, now.month, now.day + 1, 8, 0);
                    Navigator.pop(ctx);
                    Provider.of<MailboxProvider>(context, listen: false).snoozeThread(threadId, target);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Snoozed until tomorrow 8:00 AM')));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined, color: Color(0xFF64748B)),
                  title: const Text('Next week (Mon, 8:00 AM)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  onTap: () {
                    final now = DateTime.now();
                    final daysUntilMon = (DateTime.monday - now.weekday + 7) % 7;
                    final offset = daysUntilMon == 0 ? 7 : daysUntilMon;
                    final target = DateTime(now.year, now.month, now.day + offset, 8, 0);
                    Navigator.pop(ctx);
                    Provider.of<MailboxProvider>(context, listen: false).snoozeThread(threadId, target);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Snoozed until next Monday')));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<ThreadModel> _getFilteredThreads(MailboxProvider provider) {
    if (_isSearching && _searchController.text.trim().isNotEmpty) {
      if (provider.serverSearchResults != null) {
        return provider.serverSearchResults!;
      }
      final filters = SearchQueryParser.parse(_searchController.text.trim());
      return provider.allThreads.where((t) => filters.matches(t)).toList();
    }

    var list = provider.allThreads;
    if (widget.folderKind == 'starred') {
      list = list.where((t) => t.isStarred || t.folderKind == 'starred').toList();
    } else {
      list = list.where((t) => t.folderKind == widget.folderKind).toList();
    }

    if (widget.folderKind == 'inbox') {
      list = list.where((t) => !provider.isSenderBlocked(t.sender)).toList();
    }

    if (widget.folderKind == 'inbox' && _selectedCategory != 'Primary') {
      list = list.where((t) => t.labels.contains(_selectedCategory.toLowerCase())).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final mailboxProvider = Provider.of<MailboxProvider>(context);
    final user = authProvider.currentUser;
    final threads = _getFilteredThreads(mailboxProvider);
    final isWideSplit = MediaQuery.of(context).size.width >= 900;

    final listColumn = Column(
      children: [
        if (_isSearching)
          SearchOperatorBar(
            controller: _searchController,
            onQueryChanged: _onSearchQueryChanged,
            onSearchSubmitted: () {
              _searchDebounceTimer?.cancel();
              mailboxProvider.searchServer(
                query: _searchController.text,
                mailboxId: user?.mailboxId ?? user?.id ?? mailboxProvider.activeMailboxId,
              );
            },
          ),

        if (widget.folderKind == 'inbox' && !_isSearching)
          _buildCategoryTabs(mailboxProvider.allCategories),

        if (_isSyncing)
          Container(
            color: const Color(0xFFF0FDFA),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00BFA5)),
                ),
                SizedBox(width: 8),
                Text(
                  'Syncing mailbox with server...',
                  style: TextStyle(fontSize: 12, color: Color(0xFF0F766E), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),

        if (_isSearching && mailboxProvider.isSearchingServer)
          const LinearProgressIndicator(
            minHeight: 2,
            color: Color(0xFF00BFA5),
            backgroundColor: Color(0xFFE2E8F0),
          ),

        Expanded(
          child: RefreshIndicator(
            color: const Color(0xFF00BFA5),
            onRefresh: () async {
              setState(() => _isSyncing = true);
              HapticFeedback.lightImpact();
              try {
                if (user != null) {
                  await mailboxProvider.loadThreads(
                    mailboxId: user.mailboxId,
                    folderKind: widget.folderKind,
                  );
                } else {
                  await Future.delayed(const Duration(milliseconds: 600));
                }
              } finally {
                if (mounted) {
                  setState(() => _isSyncing = false);
                }
              }
            },
            child: threads.isEmpty
                ? _buildEmptyState(mailboxProvider.isLoading)
                : ListView.separated(
                    key: const Key('threads_list'),
                    itemCount: threads.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) {
                      final thread = threads[index];
                      return TweenAnimationBuilder<double>(
                        key: ValueKey('anim_${thread.id}'),
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: Duration(milliseconds: 250 + (index * 30).clamp(0, 200)),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) {
                          return Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, 10 * (1.0 - value)),
                              child: child,
                            ),
                          );
                        },
                        child: _buildThreadCard(thread, mailboxProvider, index, isWideSplit: isWideSplit),
                      );
                    },
                  ),
          ),
        ),
      ],
    );

    final selectedMatches = _selectedDetailThreadId == null
        ? const <ThreadModel>[]
        : threads.where((t) => t.id == _selectedDetailThreadId);
    final activeSplitThread = selectedMatches.isNotEmpty
        ? selectedMatches.first
        : (threads.isNotEmpty ? threads.first : null);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _isBatchMode ? _buildBatchAppBar(mailboxProvider) : _buildStandardAppBar(),
      body: isWideSplit
          ? Row(
              children: [
                Expanded(flex: 5, child: listColumn),
                const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
                Expanded(
                  flex: 6,
                  child: activeSplitThread == null
                      ? const Center(
                          child: Text(
                            'Select a conversation to read',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                          ),
                        )
                      : MessageDetailScreen(
                          key: ValueKey('split_${activeSplitThread.id}'),
                          thread: activeSplitThread,
                          embedded: true,
                        ),
                ),
              ],
            )
          : listColumn,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('compose_fab'),
        heroTag: 'compose_fab_${widget.folderKind}',
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ComposeScreen()),
          );
        },
        backgroundColor: const Color(0xFF00BFA5),
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 18),
        label: const Text(
          'Compose',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  AppBar _buildBatchAppBar(MailboxProvider mailboxProvider) {
    return AppBar(
      backgroundColor: const Color(0xFF0F172A),
      foregroundColor: Colors.white,
      leading: IconButton(
        icon: const Icon(Icons.close_rounded),
        onPressed: () => setState(() => _selectedThreadIds.clear()),
      ),
      title: Text(
        '${_selectedThreadIds.length} selected',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.archive_outlined),
          tooltip: 'Archive',
          onPressed: () {
            for (final id in _selectedThreadIds) {
              mailboxProvider.archiveThread(id);
            }
            setState(() => _selectedThreadIds.clear());
          },
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline_rounded),
          tooltip: 'Delete',
          onPressed: () {
            for (final id in _selectedThreadIds) {
              mailboxProvider.deleteThread(id);
            }
            setState(() => _selectedThreadIds.clear());
          },
        ),
        IconButton(
          icon: const Icon(Icons.mark_email_read_outlined),
          tooltip: 'Mark as read',
          onPressed: () {
            for (final id in _selectedThreadIds) {
              mailboxProvider.markAsRead(id, true);
            }
            setState(() => _selectedThreadIds.clear());
          },
        ),
      ],
    );
  }

  AppBar _buildStandardAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF0F172A),
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: widget.showBackButton
          ? IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A), size: 22),
              onPressed: () => Navigator.of(context).maybePop(),
            )
          : Padding(
              padding: const EdgeInsets.only(left: 16, top: 12, bottom: 12),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFF00BFA5),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.mail_rounded, color: Colors.white, size: 18),
              ),
            ),
      leadingWidth: widget.showBackButton ? 48 : 48,
      title: _isSearching
          ? TextField(
              key: const Key('search_input'),
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
              decoration: const InputDecoration(
                hintText: 'Search or type operator...',
                hintStyle: TextStyle(color: Color(0xFF94A3B8)),
                border: InputBorder.none,
              ),
              onChanged: _onSearchQueryChanged,
            )
          : Text(
              _getFolderTitle(widget.folderKind),
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
      actions: [
        IconButton(
          key: const Key('search_toggle_button'),
          tooltip: _isSearching ? 'Close search' : 'Search mail',
          icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded, color: const Color(0xFF0F172A), size: 22),
          onPressed: () {
            setState(() {
              if (_isSearching) {
                _searchController.clear();
                _isSearching = false;
                final mailbox = Provider.of<MailboxProvider>(context, listen: false);
                mailbox.clearSearch();
              } else {
                _isSearching = true;
              }
            });
          },
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildCategoryTabs(List<String> categories) {
    final activeCat = categories.contains(_selectedCategory) ? _selectedCategory : 'Primary';
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: categories.map((cat) {
            final isSelected = activeCat == cat;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: isSelected,
                label: Text(cat),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                ),
                backgroundColor: const Color(0xFFF1F5F9),
                selectedColor: const Color(0xFF00BFA5),
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide.none,
                ),
                onSelected: (_) => setState(() => _selectedCategory = cat),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isLoading) {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF00BFA5)),
      );
    }

    if (_isSearching) {
      return const EmptyStateIllustration(
        type: EmptyIllustrationType.inbox,
        title: 'No matching emails',
        subtitle: 'Try adjusting your search terms or query operators.',
      );
    }

    final EmptyIllustrationType type;
    final String title;
    final String subtitle;

    switch (widget.folderKind) {
      case 'starred':
        type = EmptyIllustrationType.starred;
        title = 'No starred emails';
        subtitle = 'Tap the star icon to mark important emails.';
        break;
      case 'sent':
        type = EmptyIllustrationType.sent;
        title = 'No sent emails';
        subtitle = 'Your sent emails will appear here.';
        break;
      case 'drafts':
        type = EmptyIllustrationType.drafts;
        title = 'No drafts yet';
        subtitle = 'Save your drafts to continue later.';
        break;
      case 'archive':
        type = EmptyIllustrationType.archive;
        title = 'No archived emails';
        subtitle = 'Your archived emails will appear here.';
        break;
      case 'snoozed':
        type = EmptyIllustrationType.archive;
        title = 'No snoozed emails';
        subtitle = 'Snoozed emails will return to your inbox when due.';
        break;
      case 'trash':
        type = EmptyIllustrationType.archive;
        title = 'Trash is empty';
        subtitle = 'Deleted emails appear here before permanent removal.';
        break;
      case 'spam':
        type = EmptyIllustrationType.spam;
        title = 'No spam emails';
        subtitle = 'Spam emails will appear here.';
        break;
      case 'inbox':
      default:
        type = EmptyIllustrationType.inbox;
        title = 'No messages here';
        subtitle = 'Your inbox is organized and up to date.';
        break;
    }

    return EmptyStateIllustration(
      type: type,
      title: title,
      subtitle: subtitle,
    );
  }

  Widget _buildThreadCard(
    ThreadModel thread,
    MailboxProvider provider,
    int index, {
    bool isWideSplit = false,
  }) {
    final isSelected = _selectedThreadIds.contains(thread.id);

    return Dismissible(
      key: Key('dismiss_${thread.id}'),
      direction: DismissDirection.horizontal,
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          HapticFeedback.selectionClick();
        }
      },
      background: Container(
        color: const Color(0xFF0F766E),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: const Row(
          children: [
            Icon(Icons.archive_outlined, color: Colors.white, size: 24),
            SizedBox(width: 8),
            Text(
              'Archive',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: const Color(0xFFDC2626),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Trash',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.delete_outline_rounded, color: Colors.white, size: 24),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        HapticFeedback.mediumImpact();
        try {
          if (direction == DismissDirection.startToEnd) {
            provider.archiveThread(thread.id);
            if (mounted) {
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Thread archived'),
                  action: SnackBarAction(
                    label: 'UNDO',
                    textColor: const Color(0xFF2DD4BF),
                    onPressed: () => provider.restoreThread(thread, atIndex: index),
                  ),
                ),
              );
            }
            return true;
          } else {
            provider.deleteThread(thread.id);
            if (mounted) {
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Thread moved to trash'),
                  action: SnackBarAction(
                    label: 'UNDO',
                    textColor: const Color(0xFF2DD4BF),
                    onPressed: () => provider.restoreThread(thread, atIndex: index),
                  ),
                ),
              );
            }
            return true;
          }
        } catch (_) {
          return false;
        }
      },
      child: InkWell(
        onLongPress: () {
          HapticFeedback.lightImpact();
          setState(() {
            if (isSelected) {
              _selectedThreadIds.remove(thread.id);
            } else {
              _selectedThreadIds.add(thread.id);
            }
          });
        },
        onTap: () {
          if (_isBatchMode) {
            setState(() {
              if (isSelected) {
                _selectedThreadIds.remove(thread.id);
              } else {
                _selectedThreadIds.add(thread.id);
              }
            });
          } else if (thread.folderKind == 'drafts') {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ComposeScreen(
                  initialDraftId: thread.id,
                  initialSubject: thread.subject == '(Draft) No Subject' ? '' : thread.subject,
                  initialBody: thread.snippet == 'No draft content' ? '' : thread.snippet,
                ),
              ),
            );
          } else {
            provider.markAsRead(thread.id, true);
            if (isWideSplit) {
              setState(() => _selectedDetailThreadId = thread.id);
            } else {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MessageDetailScreen(thread: thread),
                ),
              );
            }
          }
        },
        child: Container(
          color: isSelected
              ? const Color(0xFFCCFBF1).withValues(alpha: 0.4)
              : (thread.isRead ? Colors.white : const Color(0xFFF8FAFC)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(thread, isSelected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.sender,
                            style: TextStyle(
                              color: const Color(0xFF0F172A),
                              fontSize: 14,
                              fontWeight: thread.isRead ? FontWeight.w500 : FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          _formatDate(thread.lastMessageAt),
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      thread.subject,
                      style: TextStyle(
                        color: const Color(0xFF0F172A),
                        fontSize: 13,
                        fontWeight: thread.isRead ? FontWeight.normal : FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (thread.hasAttachments)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.attach_file, size: 14, color: Color(0xFF64748B)),
                          ),
                        Expanded(
                          child: Text(
                            thread.snippet,
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  IconButton(
                    tooltip: thread.isStarred ? 'Unstar conversation' : 'Star conversation',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      thread.isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 20,
                      color: thread.isStarred ? Colors.amber : const Color(0xFFCBD5E1),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      provider.toggleStar(thread.id);
                    },
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Snooze conversation',
                    button: true,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _showSnoozeBottomSheet(context, thread.id);
                      },
                      child: const Icon(Icons.schedule_outlined, size: 16, color: Color(0xFF94A3B8)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(ThreadModel thread, bool isSelected) {
    if (isSelected) {
      return const CircleAvatar(
        radius: 19,
        backgroundColor: Color(0xFF00BFA5),
        child: Icon(Icons.check, size: 18, color: Colors.white),
      );
    }

    final initial = thread.sender.isNotEmpty ? thread.sender[0].toUpperCase() : 'E';
    final colors = _getAvatarColor(initial);

    return CircleAvatar(
      radius: 19,
      backgroundColor: colors.background,
      child: Text(
        initial,
        style: TextStyle(
          color: colors.foreground,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }

  ({Color background, Color foreground}) _getAvatarColor(String letter) {
    switch (letter) {
      case 'G':
        return (background: const Color(0xFFE0F2FE), foreground: const Color(0xFF0284C7));
      case 'M':
        return (background: const Color(0xFFFCE7F3), foreground: const Color(0xFFDB2777));
      case 'E':
        return (background: const Color(0xFFCCFBF1), foreground: const Color(0xFF0F766E));
      case 'N':
        return (background: const Color(0xFFEDE9FE), foreground: const Color(0xFF7C3AED));
      default:
        return (background: const Color(0xFFF1F5F9), foreground: const Color(0xFF475569));
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day}/${dt.month}';
  }

  String _getFolderTitle(String kind) {
    switch (kind) {
      case 'inbox':
        return 'Inbox';
      case 'sent':
        return 'Sent';
      case 'drafts':
        return 'Drafts';
      case 'starred':
        return 'Starred';
      case 'snoozed':
        return 'Snoozed';
      case 'archive':
        return 'Archive';
      case 'spam':
        return 'Spam';
      case 'trash':
        return 'Trash';
      default:
        return 'Eazzio Mail';
    }
  }
}
