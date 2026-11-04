import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/thread_model.dart';
import '../models/message_model.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import 'compose_screen.dart';

class MessageDetailScreen extends StatefulWidget {
  final ThreadModel thread;

  const MessageDetailScreen({super.key, required this.thread});

  @override
  State<MessageDetailScreen> createState() => _MessageDetailScreenState();
}

class _MessageDetailScreenState extends State<MessageDetailScreen> {
  late Future<List<MessageModel>> _messagesFuture;
  final TextEditingController _quickReplyController = TextEditingController();
  bool _isSendingReply = false;
  bool _isImagesBlocked = true; // Proton Mail-style privacy image protection

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mailbox = Provider.of<MailboxProvider>(context, listen: false);
    final mailboxId = auth.currentUser?.id ?? 'primary';
    _messagesFuture = mailbox.loadThreadMessages(
      mailboxId: mailboxId,
      threadId: widget.thread.id,
    );
  }

  @override
  void dispose() {
    _quickReplyController.dispose();
    super.dispose();
  }

  Future<void> _handleQuickReply() async {
    final text = _quickReplyController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isSendingReply = true);
    final mailbox = Provider.of<MailboxProvider>(context, listen: false);

    final success = await mailbox.sendEmail(
      to: [widget.thread.sender],
      subject: widget.thread.subject.startsWith('Re:') ? widget.thread.subject : 'Re: ${widget.thread.subject}',
      bodyText: text,
    );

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

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          widget.thread.subject,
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
            icon: Icon(
              widget.thread.isStarred ? Icons.star : Icons.star_border,
              color: widget.thread.isStarred ? Colors.amber : const Color(0xFF64748B),
            ),
            onPressed: () => mailboxProvider.toggleStar(widget.thread.id),
          ),
          IconButton(
            icon: const Icon(Icons.archive_outlined, color: Color(0xFF64748B)),
            onPressed: () {
              mailboxProvider.archiveThread(widget.thread.id);
              Navigator.pop(context);
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Color(0xFF64748B)),
            onPressed: () {
              mailboxProvider.deleteThread(widget.thread.id);
              Navigator.pop(context);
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
            child: FutureBuilder<List<MessageModel>>(
              future: _messagesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF14B8A6)));
                }

                final messages = snapshot.data ?? [];
                if (messages.isEmpty) {
                  return _buildSingleMessage(context, widget.thread);
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    return _buildMessageCard(context, messages[index]);
                  },
                );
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
            Text(
              thread.snippet,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, height: 1.5),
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
          Text(
            msg.bodyText.isNotEmpty ? msg.bodyText : msg.snippet,
            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, height: 1.5),
          ),
          if (msg.attachments.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: msg.attachments.map((att) {
                return Chip(
                  backgroundColor: const Color(0xFFF8FAFC),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  avatar: const Icon(Icons.attach_file, size: 16, color: Color(0xFF14B8A6)),
                  label: Text(att, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 12)),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
