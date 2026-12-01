import 'package:flutter/material.dart';
import '../models/attachment_item.dart';
import '../services/attachment_service.dart';

/// Interactive attachment card displayed in MessageDetailScreen.
/// Handles download caching and opening with native document/image viewers.
class AttachmentViewTile extends StatefulWidget {
  final String attachmentName;
  final String? attachmentUrl;
  final int? sizeBytes;
  final AttachmentService? attachmentService;

  const AttachmentViewTile({
    super.key,
    required this.attachmentName,
    this.attachmentUrl,
    this.sizeBytes,
    this.attachmentService,
  });

  @override
  State<AttachmentViewTile> createState() => _AttachmentViewTileState();
}

class _AttachmentViewTileState extends State<AttachmentViewTile> {
  late final AttachmentService _service;
  bool _isDownloading = false;
  double _progress = 0.0;
  bool _isCached = false;
  String? _cachedPath;

  @override
  void initState() {
    super.initState();
    _service = widget.attachmentService ?? AttachmentService();
  }

  Future<void> _handleTap() async {
    if (_isDownloading) return;

    if (_cachedPath != null) {
      final opened = await _service.openAttachment(_cachedPath!);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved to cache: ${widget.attachmentName}. Install a compatible app to open.'),
            backgroundColor: const Color(0xFF0F766E),
          ),
        );
      }
      return;
    }

    final url = widget.attachmentUrl ?? widget.attachmentName;

    setState(() {
      _isDownloading = true;
      _progress = 0.0;
    });

    try {
      final path = await _service.downloadAndCacheAttachment(
        url: url,
        fileName: widget.attachmentName,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _isCached = path != null;
          _cachedPath = path;
        });

        if (path != null) {
          final opened = await _service.openAttachment(path);
          if (!opened && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Saved to cache: ${widget.attachmentName}. Install a compatible app to open.'),
                backgroundColor: const Color(0xFF0F766E),
              ),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to download ${widget.attachmentName}'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dummyItem = AttachmentItem(
      id: widget.attachmentName,
      name: widget.attachmentName,
      sizeBytes: widget.sizeBytes ?? 1024 * 45, // default ~45 KB
    );

    return InkWell(
      key: Key('attachment_tile_${widget.attachmentName}'),
      onTap: _handleTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(dummyItem.icon, size: 20, color: dummyItem.iconColor),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.attachmentName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _isCached
                            ? 'Ready • ${dummyItem.formattedSize}'
                            : _isDownloading
                                ? 'Downloading ${(_progress * 100).toInt()}%'
                                : dummyItem.formattedSize,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _isDownloading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF14B8A6)),
                      )
                    : Icon(
                        _isCached ? Icons.check_circle_outline : Icons.download_outlined,
                        size: 16,
                        color: _isCached ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                      ),
              ],
            ),
            if (_isDownloading) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 2,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF14B8A6)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
