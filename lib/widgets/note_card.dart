import 'package:flutter/material.dart';
import '../models/note.dart';
import '../utils/theme.dart';
import 'package:intl/intl.dart';

// Cached DateFormat instances to avoid creating new ones on every build.
// DateFormat is expensive to instantiate due to locale/data loading.
final _dateFormatCalendar = DateFormat('yyyy-MM-dd');
final _dateFormatPrecise = DateFormat('yyyy-MM-dd HH:mm');

class NoteCard extends StatefulWidget {
  final Note note;
  final VoidCallback onTap;
  final bool showDueBadge;
  final bool isCalendarMode;

  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.showDueBadge = true,
    this.isCalendarMode = true,
  });

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() {
      _pressed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    final isOverdue =
        note.isDue && DateTime.now().difference(note.nextReviewAt).inDays > 0;

    // Use cached DateFormat instance based on calendar mode.
    final dateFormat =
        widget.isCalendarMode ? _dateFormatCalendar : _dateFormatPrecise;

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: DesignTokens.durFast,
        curve: DesignTokens.curveStandard,
        child: Card(
          margin: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spaceMd,
            vertical: 6,
          ),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (widget.showDueBadge && note.isDue)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: DesignTokens.spaceSm,
                            vertical: DesignTokens.spaceXs,
                          ),
                          decoration: BoxDecoration(
                            color: isOverdue
                                ? AppTheme.dangerColor
                                : AppTheme.warningColor,
                            borderRadius:
                                BorderRadius.circular(DesignTokens.radiusSm),
                            boxShadow: isOverdue
                                ? [
                                    BoxShadow(
                                      color: AppTheme.dangerColor.withValues(
                                        alpha: 0.4,
                                      ),
                                      blurRadius: 10,
                                    ),
                                  ]
                                : null,
                            border: isOverdue
                                ? Border.all(
                                    color: Colors.white.withValues(alpha: 0.3),
                                    width: 1,
                                  )
                                : null,
                          ),
                          child: Text(
                            isOverdue ? '逾期' : '待复习',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      const SizedBox(width: DesignTokens.spaceSm),
                      Text(
                        dateFormat.format(note.createdAt),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      const Spacer(),
                      if (note.imagePaths.isNotEmpty)
                        Icon(
                          Icons.image,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.spaceSm),
                  Text(
                    note.content,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Tags
                  if (note.tags.isNotEmpty) ...[
                    const SizedBox(height: DesignTokens.spaceSm),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: note.tags.map((tag) {
                        return Chip(
                          label: Text(tag, style: const TextStyle(fontSize: 11)),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: DesignTokens.spaceSm),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: DesignTokens.spaceXs),
                      Text(
                        '下次复习: ${dateFormat.format(note.nextReviewAt)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: AppTheme.primaryColor,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}