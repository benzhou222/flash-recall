import 'dart:math';
import 'package:flutter/material.dart';
import '../utils/theme.dart';

class CelebrationConfetti extends StatefulWidget {
  final int particleCount;

  const CelebrationConfetti({
    super.key,
    this.particleCount = 48,
  });

  @override
  State<CelebrationConfetti> createState() => _CelebrationConfettiState();
}

class _CelebrationConfettiState extends State<CelebrationConfetti>
    with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 2000);

  late final AnimationController _controller;
  late final List<_ConfettiParticle> _particles;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration)
      ..forward();

    final random = Random();
    final palette = [
      AppTheme.primaryColor,
      AppTheme.successColor,
      AppTheme.warningColor,
      AppTheme.dangerColor,
    ];
    _particles = List.generate(
      widget.particleCount,
      (_) => _ConfettiParticle(
        angle: random.nextDouble() * 2 * pi,
        speed: 120 + random.nextDouble() * 260,
        size: 4 + random.nextDouble() * 5,
        color: palette[random.nextInt(palette.length)],
        spin: (random.nextDouble() - 0.5) * 10,
        phase: random.nextDouble() * 2 * pi,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) => CustomPaint(
            painter: _ConfettiPainter(
              particles: _particles,
              progress: _controller.value,
            ),
            size: constraints.biggest,
          ),
        ),
      ),
    );
  }
}

class _ConfettiParticle {
  final double angle;
  final double speed;
  final double size;
  final Color color;
  final double spin;
  final double phase;

  const _ConfettiParticle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.color,
    required this.spin,
    required this.phase,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress;

  const _ConfettiPainter({
    required this.particles,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final fade = progress < 0.7 ? 1.0 : (1.0 - progress) / 0.3;

    for (final particle in particles) {
      final distance = particle.speed * progress * (1 - 0.4 * progress);
      final position = center +
          Offset(
            cos(particle.angle) * distance,
            sin(particle.angle) * distance + 80 * progress * progress,
          );
      final paint = Paint()..color = particle.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate(particle.phase + particle.spin * progress);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: particle.size,
            height: particle.size * 0.6,
          ),
          const Radius.circular(1),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}