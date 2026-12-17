import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/theme.dart';

class ReviewButtonGroup extends StatelessWidget {
  final ValueChanged<int> onRating;
  final bool enabled;

  const ReviewButtonGroup({
    super.key,
    required this.onRating,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(5, (index) {
        // index 0-4 maps to quality 1-5
        final quality = index + 1;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spaceXs),
            child: _RatingButton(
              rating: quality,
              color: AppTheme.qualityColors[index],
              label: AppTheme.qualityLabels[index],
              onTap: enabled ? () => onRating(quality) : null,
            ),
          ),
        );
      }),
    );
  }
}

class _RatingButton extends StatefulWidget {
  final int rating;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  const _RatingButton({
    required this.rating,
    required this.color,
    required this.label,
    this.onTap,
  });

  @override
  State<_RatingButton> createState() => _RatingButtonState();
}

class _RatingButtonState extends State<_RatingButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.onTap == null || _pressed == value) return;
    setState(() {
      _pressed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final color = widget.color;
    return GestureDetector(
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: DesignTokens.durFast,
        curve: DesignTokens.curveStandard,
        child: AnimatedContainer(
          duration: DesignTokens.durFast,
          curve: DesignTokens.curveStandard,
          padding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: DesignTokens.spaceXs,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: _pressed ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
            border: Border.all(
              color: color.withValues(alpha: _pressed ? 0.5 : 0.3),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${widget.rating}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: enabled ? color : color.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: color.withValues(alpha: 0.8),
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}