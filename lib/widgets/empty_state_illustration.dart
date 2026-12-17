import 'package:flutter/material.dart';
import '../utils/theme.dart';

enum EmptyStateArt { notes, check, search }

class EmptyStateIllustration extends StatelessWidget {
  final EmptyStateArt kind;
  final double size;

  const EmptyStateIllustration({
    super.key,
    required this.kind,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final painter = switch (kind) {
      EmptyStateArt.check => _CheckPainter(
          primary: AppTheme.primaryColor,
          success: AppTheme.successColor,
        ),
      EmptyStateArt.notes => _NotesPainter(
          primary: AppTheme.primaryColor,
          neutral: scheme.onSurfaceVariant,
        ),
      EmptyStateArt.search => _SearchPainter(
          primary: AppTheme.primaryColor,
          neutral: scheme.onSurfaceVariant,
        ),
    };
    return CustomPaint(
      painter: painter,
      size: Size.square(size),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final Color primary;
  final Color success;

  const _CheckPainter({required this.primary, required this.success});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.36;

    final fillPaint = Paint()
      ..color = primary.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, r, fillPaint);

    final ringPaint = Paint()
      ..color = primary.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045;
    canvas.drawCircle(center, r, ringPaint);

    final checkPaint = Paint()
      ..color = success
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(center.dx - r * 0.42, center.dy + r * 0.02)
      ..lineTo(center.dx - r * 0.10, center.dy + r * 0.34)
      ..lineTo(center.dx + r * 0.46, center.dy - r * 0.30);
    canvas.drawPath(path, checkPaint);
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.success != success;
}

class _NotesPainter extends CustomPainter {
  final Color primary;
  final Color neutral;

  const _NotesPainter({required this.primary, required this.neutral});

  @override
  void paint(Canvas canvas, Size size) {
    final pageW = size.width * 0.60;
    final pageH = size.height * 0.74;
    final left = (size.width - pageW) / 2;
    final top = (size.height - pageH) / 2;
    final rect = Rect.fromLTWH(left, top, pageW, pageH);
    final radius = Radius.circular(size.width * 0.05);

    final pagePaint = Paint()
      ..color = neutral.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), pagePaint);

    final borderPaint = Paint()
      ..color = neutral.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.022;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), borderPaint);

    final titlePaint = Paint()
      ..color = primary.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.032
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(left + pageW * 0.18, top + pageH * 0.28),
      Offset(left + pageW * 0.62, top + pageH * 0.28),
      titlePaint,
    );

    final linePaint = Paint()
      ..color = neutral.withValues(alpha: 0.40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.026
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(left + pageW * 0.18, top + pageH * 0.50),
      Offset(left + pageW * 0.82, top + pageH * 0.50),
      linePaint,
    );
    canvas.drawLine(
      Offset(left + pageW * 0.18, top + pageH * 0.70),
      Offset(left + pageW * 0.70, top + pageH * 0.70),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(_NotesPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.neutral != neutral;
}

class _SearchPainter extends CustomPainter {
  final Color primary;
  final Color neutral;

  const _SearchPainter({required this.primary, required this.neutral});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width / 2 - size.width * 0.09,
      size.height / 2 - size.height * 0.09,
    );
    final r = size.width * 0.26;

    final lensPaint = Paint()
      ..color = primary.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, r, lensPaint);

    final ringPaint = Paint()
      ..color = primary.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.05;
    canvas.drawCircle(center, r, ringPaint);

    const dir = Offset(0.7071, 0.7071);
    final handlePaint = Paint()
      ..color = neutral.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      center + dir * r,
      center + dir * (r + size.width * 0.28),
      handlePaint,
    );
  }

  @override
  bool shouldRepaint(_SearchPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.neutral != neutral;
}