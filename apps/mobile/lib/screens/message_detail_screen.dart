import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/thread_model.dart';
import '../models/message_model.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../widgets/rich_email_html_renderer.dart';
import '../widgets/attachment_view_tile.dart';
import 'compose_screen.dart';

class MessageDetailScreen extends StatefulWidget {
  final ThreadModel thread;
  final bool embedded;

  const MessageDetailScreen({
    super.key,
    required this.thread,
    this.embedded = false,
  });

  @override
  State<MessageDetailScreen> createState() => _MessageDetailScreenState();
}

class _MessageDetailScreenState extends State<MessageDetailScreen> {
  List<MessageModel> _messages = [];
  bool _isLoadingMessages = true;
  final TextEditingController _quickReplyController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSendingReply = false;
  bool _isImagesBlocked = true; // Proton Mail-style privacy image protection

  @override
  void initState() {
    super.initState();
    _fetchMessages();
  }

  Future<void> _fetchMessages({bool scrollToBottom = false}) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mailbox = Provider.of<MailboxProvider>(context, listen: false);
    final mailboxId = auth.currentUser?.mailboxId ?? auth.currentUser?.id ?? 'primary';
    final loaded = await mailbox.loadThreadMessages(
      mailboxId: mailboxId,
      threadId: widget.thread.id,
    );
    if (!mounted) return;
    setState(() {
      _messages = loaded;
      _isLoadingMessages = false;
    });
    if (scrollToBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  @override
  void dispose() {
    _quickReplyController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleQuickReply() async {
    final text = _quickReplyController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isSendingReply = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mailbox = Provider.of<MailboxProvider>(context, listen: false);
    final subject = widget.thread.subject.startsWith('Re:') ? widget.thread.subject : 'Re: ${widget.thread.subject}';

    final success = await mailbox.sendEmail(
      to: [widget.thread.sender],
      subject: subject,
      bodyText: text,
    );

    if (success) {
      await mailbox.addLocalReplyToThread(
        threadId: widget.thread.id,
        fromAddress: auth.currentUser?.email ?? 'me',
        to: [widget.thread.sender],
        subject: subject,
        bodyText: text,
      );
      await _fetchMessages(scrollToBottom: true);
    }

    if (mounted) {
      setState(() => _isSendingReply = false);
      if (success) {
        _quickReplyController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reply sent successfully'), backgroundColor: Color(0xFF0F766E)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mailboxProvider = Provider.of<MailboxProvider>(context);
    final matching = mailboxProvider.allThreads.where((t) => t.id == widget.thread.id);
    final currentThread = matching.isNotEmpty ? matching.first : widget.thread;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(
          currentThread.subject,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: const Color(0xFFE2E8F0), height: 1.0),
        ),
        actions: [
          IconButton(
            tooltip: currentThread.isStarred ? 'Unstar' : 'Star',
            icon: Icon(
              currentThread.isStarred ? Icons.star : Icons.star_border,
              color: currentThread.isStarred ? Colors.amber : const Color(0xFF64748B),
            ),
            onPressed: () => mailboxProvider.toggleStar(currentThread.id),
          ),
          IconButton(
            tooltip: 'Archive',
            icon: const Icon(Icons.archive_outlined, color: Color(0xFF64748B)),
            onPressed: () {
              mailboxProvider.archiveThread(widget.thread.id);
              if (!widget.embedded) Navigator.pop(context);
            },
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline, color: Color(0xFF64748B)),
            onPressed: () {
              mailboxProvider.deleteThread(widget.thread.id);
              if (!widget.embedded) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Proton Mail-style Tracking Protection Banner
          if (_isImagesBlocked)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: const Color(0xFFF1F5F9),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined, size: 18, color: Color(0xFF14B8A6)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Remote images & tracking pixels blocked.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _isImagesBlocked = false),
                    child: const Text('Load via Proxy', style: TextStyle(fontSize: 12, color: Color(0xFF14B8A6), fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),

          Expanded(
            child: _isLoadingMessages
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF14B8A6)))
                : _messages.isEmpty
                    ? _buildSingleMessage(context, currentThread)
                    : ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 16),
                        itemBuilder: (context, index) {
                          return _buildMessageCard(context, _messages[index]);
                        },
                      ),
          ),

          // Gmail-style Action Bar with Reply & Forward
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('reply_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F172A),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.reply, size: 18, color: Color(0xFF14B8A6)),
                          label: const Text('Reply'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ComposeScreen(
                                  initialTo: widget.thread.sender,
                                  initialSubject: widget.thread.subject.startsWith('Re:')
                                      ? widget.thread.subject
                                      : 'Re: ${widget.thread.subject}',
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('forward_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F172A),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.forward, size: 18, color: Color(0xFF64748B)),
                          label: const Text('Forward'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ComposeScreen(
                                  initialSubject: widget.thread.subject.startsWith('Fwd:')
                                      ? widget.thread.subject
                                      : 'Fwd: ${widget.thread.subject}',
                                  initialBody: '\n\n---------- Forwarded message ---------\n${widget.thread.snippet}',
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Inline Quick Reply input
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _quickReplyController,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                          decoration: InputDecoration(
                            hintText: 'Quick reply to ${widget.thread.sender}...',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _isSendingReply
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF14B8A6)))
                          : IconButton(
                              tooltip: 'Send quick reply',
                              icon: const Icon(Icons.send_rounded, color: Color(0xFF14B8A6)),
                              onPressed: _handleQuickReply,
                            ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleMessage(BuildContext context, ThreadModel thread) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF14B8A6),
                  child: Text(
                    thread.sender.isNotEmpty ? thread.sender[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        thread.sender,
                        style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        thread.lastMessageAt.toIso8601String().split('T')[0],
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(color: Color(0xFFF1F5F9), height: 24),
            RichEmailHtmlRenderer(
              html: '<p>${thread.snippet}</p>',
              isImagesBlocked: _isImagesBlocked,
              onLoadImages: () => setState(() => _isImagesBlocked = false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageCard(BuildContext context, MessageModel msg) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFF14B8A6),
                child: Text(
                  msg.fromAddress.isNotEmpty ? msg.fromAddress[0].toUpperCase() : '?',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      msg.fromAddress,
                      style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      'To: ${msg.toAddresses.join(', ')}',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                msg.receivedAt.toIso8601String().split('T')[0],
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
              ),
            ],
          ),
          const Divider(color: Color(0xFFF1F5F9), height: 24),
          RichEmailHtmlRenderer(
            html: msg.bodyHtml.isNotEmpty
                ? msg.bodyHtml
                : '<p>${msg.bodyText.isNotEmpty ? msg.bodyText : msg.snippet}</p>',
            isImagesBlocked: _isImagesBlocked,
            onLoadImages: () => setState(() => _isImagesBlocked = false),
          ),
          if (msg.attachments.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Attachments',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF64748B),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: msg.attachments.map((att) {
                return AttachmentViewTile(
                  attachmentName: att,
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
