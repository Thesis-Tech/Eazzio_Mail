import 'package:flutter/material.dart';
import '../services/push_notification_service.dart';

class HeadsUpNotificationBanner extends StatefulWidget {
  final PushNotificationPayload payload;
  final VoidCallback onDismiss;
  final VoidCallback onOpenThread;
  final Future<void> Function() onMarkAsRead;
  final Future<void> Function(String replyText) onQuickReply;

  const HeadsUpNotificationBanner({
    super.key,
    required this.payload,
    required this.onDismiss,
    required this.onOpenThread,
    required this.onMarkAsRead,
    required this.onQuickReply,
  });

  @override
  State<HeadsUpNotificationBanner> createState() => _HeadsUpNotificationBannerState();
}

class _HeadsUpNotificationBannerState extends State<HeadsUpNotificationBanner> {
  bool _isReplying = false;
  final TextEditingController _replyController = TextEditingController();

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
              border: Border.all(color: const Color(0xFF334155), width: 1),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header (App Name + Dismiss)
                Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: const Color(0xFF00BFA5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.mail, size: 12, color: Colors.white),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Eazzio Mail',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Semantics(
                      label: 'Dismiss notification',
                      button: true,
                      child: GestureDetector(
                        onTap: widget.onDismiss,
                        child: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Content (Sender + Subject + Snippet)
                GestureDetector(
                  onTap: widget.onOpenThread,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.payload.fromAddress,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.payload.subject,
                        style: const TextStyle(
                          color: Color(0xFFF1F5F9),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.payload.snippet.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.payload.snippet,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Quick reply inline field
                if (_isReplying)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replyController,
                          autofocus: true,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                          decoration: InputDecoration(
                            hintText: 'Type quick reply...',
                            hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            filled: true,
                            fillColor: const Color(0xFF1E293B),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Send quick reply',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(6),
                        icon: const Icon(Icons.send_rounded, size: 16, color: Color(0xFF00BFA5)),
                        onPressed: () async {
                          final text = _replyController.text.trim();
                          if (text.isNotEmpty) {
                            await widget.onQuickReply(text);
                            widget.onDismiss();
                          }
                        },
                      ),
                    ],
                  )
                else
                  // Actionable Buttons (Mark as Read / Quick Reply)
                  Row(
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF00BFA5),
                          side: const BorderSide(color: Color(0xFF00BFA5), width: 1),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.done_all, size: 14),
                        label: const Text('Mark Read', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () async {
                          await widget.onMarkAsRead();
                          widget.onDismiss();
                        },
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF475569), width: 1),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.reply, size: 14),
                        label: const Text('Quick Reply', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () {
                          setState(() => _isReplying = true);
                        },
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
