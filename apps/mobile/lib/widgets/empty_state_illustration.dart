import 'dart:math' as math;
import 'package:flutter/material.dart';

enum EmptyIllustrationType {
  inbox,
  starred,
  sent,
  drafts,
  archive,
  spam,
}

class EmptyStateIllustration extends StatelessWidget {
  final EmptyIllustrationType type;
  final String title;
  final String subtitle;
  final double size;

  const EmptyStateIllustration({
    super.key,
    required this.type,
    required this.title,
    required this.subtitle,
    this.size = 190,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: CustomPaint(
                painter: _IllustrationPainter(type: type),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IllustrationPainter extends CustomPainter {
  final EmptyIllustrationType type;

  _IllustrationPainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    switch (type) {
      case EmptyIllustrationType.inbox:
        _drawInboxIllustration(canvas, size, cx, cy);
        break;
      case EmptyIllustrationType.starred:
        _drawStarredIllustration(canvas, size, cx, cy);
        break;
      case EmptyIllustrationType.sent:
        _drawSentIllustration(canvas, size, cx, cy);
        break;
      case EmptyIllustrationType.drafts:
        _drawDraftsIllustration(canvas, size, cx, cy);
        break;
      case EmptyIllustrationType.archive:
        _drawArchiveIllustration(canvas, size, cx, cy);
        break;
      case EmptyIllustrationType.spam:
        _drawSpamIllustration(canvas, size, cx, cy);
        break;
    }
  }

  // -------------------------------------------------------------
  // 1. INBOX: Pastel blue/mint backdrop + Open envelope + Sparkles
  // -------------------------------------------------------------
  void _drawInboxIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Backdrop soft pastel circular cloud
    final bgPaint = Paint()..color = const Color(0xFFE0F7F6).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 6), size.width * 0.40, bgPaint);

    // Little cyan sparkles
    _drawSparkle(canvas, Offset(cx + 30, cy - 40), 6, const Color(0xFF5EEAD4));
    _drawSparkle(canvas, Offset(cx - 52, cy + 12), 6, const Color(0xFF5EEAD4));
    _drawSparkle(canvas, Offset(cx + 56, cy - 6), 5, const Color(0xFF5EEAD4));

    // Open envelope body (Teal gradient fill)
    final rect = Rect.fromCenter(center: Offset(cx, cy + 12), width: 92, height: 60);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    final envFill = Paint()
      ..color = const Color(0xFF5EEAD4)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, envFill);

    // Envelope outline
    final envStroke = Paint()
      ..color = const Color(0xFF0F766E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(rrect, envStroke);

    // Letter insert inside envelope (Soft white/cream)
    final letterRect = Rect.fromCenter(center: Offset(cx, cy + 2), width: 78, height: 42);
    final letterRRect = RRect.fromRectAndRadius(letterRect, const Radius.circular(8));
    final letterFill = Paint()..color = Colors.white;
    canvas.drawRRect(letterRRect, letterFill);
    canvas.drawRRect(letterRRect, envStroke..strokeWidth = 2.2);

    // Letter lines
    final linePaint = Paint()
      ..color = const Color(0xFF99F6E4)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 24, cy - 4), Offset(cx + 12, cy - 4), linePaint);
    canvas.drawLine(Offset(cx - 24, cy + 4), Offset(cx + 24, cy + 4), linePaint);

    // Front flap fold lines of envelope
    final flapPath = Path()
      ..moveTo(rect.left, rect.bottom)
      ..lineTo(cx, cy + 24)
      ..lineTo(rect.right, rect.bottom);
    canvas.drawPath(flapPath, envStroke..strokeWidth = 2.4);

    // Top open flap
    final topFlap = Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(cx, cy - 14)
      ..lineTo(rect.right, rect.top);
    canvas.drawPath(topFlap, envStroke..strokeWidth = 2.4);
  }

  // -------------------------------------------------------------
  // 2. STARRED: Pastel pink backdrop + Large hollow star + Sparkles
  // -------------------------------------------------------------
  void _drawStarredIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Soft pink/coral backdrop cloud
    final bgPaint = Paint()..color = const Color(0xFFFCE7F3).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 2), size.width * 0.42, bgPaint);

    // Pink / Magenta sparkles
    _drawSparkle(canvas, Offset(cx - 48, cy - 28), 6, const Color(0xFFF472B6));
    _drawSparkle(canvas, Offset(cx + 52, cy - 24), 8, const Color(0xFFF472B6));
    _drawSparkle(canvas, Offset(cx - 44, cy + 32), 7, const Color(0xFFF472B6));
    _drawSparkle(canvas, Offset(cx + 46, cy + 28), 5, const Color(0xFFF472B6));

    // Large hollow star
    final starPath = _createStarPath(cx, cy, 5, 42, 21);
    final fillPaint = Paint()..color = Colors.white;
    canvas.drawPath(starPath, fillPaint);

    final strokePaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(starPath, strokePaint);
  }

  // -------------------------------------------------------------
  // 3. SENT: Light blue/mint backdrop + Paper airplane + Dashed trail
  // -------------------------------------------------------------
  void _drawSentIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Soft mint/sky backdrop cloud
    final bgPaint = Paint()..color = const Color(0xFFE0F2FE).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 2), size.width * 0.40, bgPaint);

    // Cyan small accents
    _drawSparkle(canvas, Offset(cx - 50, cy - 30), 6, const Color(0xFF38BDF8));
    _drawSparkle(canvas, Offset(cx + 44, cy + 26), 5, const Color(0xFF38BDF8));

    // Dashed flight loop
    final trailPaint = Paint()
      ..color = const Color(0xFF00A884)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final trailPath = Path()
      ..moveTo(cx - 56, cy + 28)
      ..cubicTo(cx - 42, cy + 36, cx - 30, cy + 24, cx - 34, cy + 10)
      ..cubicTo(cx - 38, cy - 2, cx - 20, cy + 4, cx - 10, cy + 12);
    _drawDashedPath(canvas, trailPath, trailPaint, 5, 4);

    // Paper Airplane Body
    final planePath = Path()
      ..moveTo(cx + 46, cy - 28) // Nose
      ..lineTo(cx - 30, cy + 6) // Left wing back
      ..lineTo(cx - 12, cy - 2) // Inner center back
      ..close();

    final planeFill = Paint()..color = Colors.white;
    canvas.drawPath(planePath, planeFill);

    final planeStroke = Paint()
      ..color = const Color(0xFF0F766E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(planePath, planeStroke);

    // Right wing fold
    final foldPath = Path()
      ..moveTo(cx + 46, cy - 28)
      ..lineTo(cx - 12, cy - 2)
      ..lineTo(cx + 8, cy + 18) // Bottom flap
      ..close();
    final foldFill = Paint()..color = const Color(0xFFCCFBF1);
    canvas.drawPath(foldPath, foldFill);
    canvas.drawPath(foldPath, planeStroke);
  }

  // -------------------------------------------------------------
  // 4. DRAFTS: Pastel pink/cream backdrop + Document notepad + Pencil
  // -------------------------------------------------------------
  void _drawDraftsIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Soft blush pink backdrop
    final bgPaint = Paint()..color = const Color(0xFFFCE7F3).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 2), size.width * 0.40, bgPaint);

    // Cyan sparkles
    _drawSparkle(canvas, Offset(cx + 40, cy - 38), 6, const Color(0xFF5EEAD4));
    _drawSparkle(canvas, Offset(cx - 48, cy - 24), 5, const Color(0xFF5EEAD4));

    // Document Card (Rounded rectangle with white fill)
    final docRect = Rect.fromCenter(center: Offset(cx - 6, cy + 4), width: 68, height: 82);
    final docRRect = RRect.fromRectAndRadius(docRect, const Radius.circular(12));

    final docFill = Paint()..color = Colors.white;
    canvas.drawRRect(docRRect, docFill);

    final docStroke = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(docRRect, docStroke);

    // Lines inside document
    final linePaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 26, cy - 18), Offset(cx + 10, cy - 18), linePaint);
    canvas.drawLine(Offset(cx - 26, cy - 6), Offset(cx + 8, cy - 6), linePaint);
    canvas.drawLine(Offset(cx - 26, cy + 6), Offset(cx - 2, cy + 6), linePaint);

    // Cute Yellow/Mint Pencil tilted across bottom right
    canvas.save();
    canvas.translate(cx + 18, cy + 18);
    canvas.rotate(-math.pi / 4);

    final pencilRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-8, -26, 16, 36),
      const Radius.circular(4),
    );
    final pencilFill = Paint()..color = const Color(0xFFFDE047); // Yellow body
    canvas.drawRRect(pencilRect, pencilFill);
    canvas.drawRRect(pencilRect, docStroke..strokeWidth = 2.4);

    // Pencil tip
    final tipPath = Path()
      ..moveTo(-8, 10)
      ..lineTo(0, 22)
      ..lineTo(8, 10)
      ..close();
    final tipFill = Paint()..color = const Color(0xFFFDBA74);
    canvas.drawPath(tipPath, tipFill);
    canvas.drawPath(tipPath, docStroke..strokeWidth = 2.4);

    // Graphite point
    final pointPath = Path()
      ..moveTo(-3, 17.5)
      ..lineTo(0, 22)
      ..lineTo(3, 17.5)
      ..close();
    canvas.drawPath(pointPath, Paint()..color = const Color(0xFF334155));

    canvas.restore();
  }

  // -------------------------------------------------------------
  // 5. ARCHIVE: Soft cyan backdrop + Archive Box + Downward Arrow
  // -------------------------------------------------------------
  void _drawArchiveIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Soft cyan/mint backdrop
    final bgPaint = Paint()..color = const Color(0xFFE0F7F6).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 4), size.width * 0.40, bgPaint);

    _drawSparkle(canvas, Offset(cx - 50, cy - 24), 6, const Color(0xFF5EEAD4));
    _drawSparkle(canvas, Offset(cx + 52, cy + 12), 7, const Color(0xFF5EEAD4));

    // Archive Box outline
    final boxRect = Rect.fromCenter(center: Offset(cx, cy + 8), width: 78, height: 68);
    final boxRRect = RRect.fromRectAndRadius(boxRect, const Radius.circular(14));

    final boxFill = Paint()..color = Colors.white;
    canvas.drawRRect(boxRRect, boxFill);

    final boxStroke = Paint()
      ..color = const Color(0xFF0F766E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(boxRRect, boxStroke);

    // Box top lid line
    canvas.drawLine(Offset(boxRect.left, boxRect.top + 18), Offset(boxRect.right, boxRect.top + 18), boxStroke);

    // Downward arrow in box center
    final arrowPaint = Paint()
      ..color = const Color(0xFF00A884)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(Offset(cx, cy - 2), Offset(cx, cy + 24), arrowPaint);
    final arrowHead = Path()
      ..moveTo(cx - 10, cy + 14)
      ..lineTo(cx, cy + 24)
      ..lineTo(cx + 10, cy + 14);
    canvas.drawPath(arrowHead, arrowPaint);
  }

  // -------------------------------------------------------------
  // 6. SPAM: Pastel rose/pink backdrop + Security Shield + '!'
  // -------------------------------------------------------------
  void _drawSpamIllustration(Canvas canvas, Size size, double cx, double cy) {
    // Soft rose/pink backdrop
    final bgPaint = Paint()..color = const Color(0xFFFEE2E2).withValues(alpha: 0.85);
    canvas.drawCircle(Offset(cx, cy + 2), size.width * 0.40, bgPaint);

    _drawSparkle(canvas, Offset(cx - 48, cy + 18), 6, const Color(0xFF99F6E4));
    _drawSparkle(canvas, Offset(cx + 46, cy - 24), 7, const Color(0xFF99F6E4));

    // Shield path
    final shieldPath = Path()
      ..moveTo(cx - 36, cy - 30)
      ..lineTo(cx + 36, cy - 30)
      ..cubicTo(cx + 36, cy + 4, cx + 24, cy + 26, cx, cy + 38)
      ..cubicTo(cx - 24, cy + 26, cx - 36, cy + 4, cx - 36, cy - 30)
      ..close();

    final shieldFill = Paint()..color = Colors.white;
    canvas.drawPath(shieldPath, shieldFill);

    final shieldStroke = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(shieldPath, shieldStroke);

    // Inner Exclamation Mark '!'
    final markPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(cx, cy - 16), Offset(cx, cy + 4), markPaint);
    canvas.drawCircle(Offset(cx, cy + 15), 2.4, Paint()..color = const Color(0xFF0F172A));
  }

  // -------------------------------------------------------------
  // Helpers: Star, Sparkles, Dashed lines
  // -------------------------------------------------------------
  Path _createStarPath(double cx, double cy, int points, double outerR, double innerR) {
    final path = Path();
    final step = math.pi / points;
    double angle = -math.pi / 2;

    for (int i = 0; i < 2 * points; i++) {
      final r = (i % 2 == 0) ? outerR : innerR;
      final x = cx + math.cos(angle) * r;
      final y = cy + math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      angle += step;
    }
    path.close();
    return path;
  }

  void _drawSparkle(Canvas canvas, Offset center, double r, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint, double dashWidth, double dashSpace) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final length = math.min(dashWidth, metric.length - distance);
        canvas.drawPath(metric.extractPath(distance, distance + length), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IllustrationPainter oldDelegate) {
    return oldDelegate.type != type;
  }
}
