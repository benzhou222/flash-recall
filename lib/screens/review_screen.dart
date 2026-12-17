import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/note.dart';
import '../providers/notes_provider.dart';
import '../widgets/review_button_group.dart';
import '../widgets/image_preview.dart';
import '../widgets/celebration_confetti.dart';
import '../utils/theme.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  final Note note;

  const ReviewScreen({super.key, required this.note});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  String? _currentNoteId;
  // True while a rating request is in flight. Blocks new submissions so a
  // rapid second click cannot rate the same note twice before the provider
  // refreshes (the old code only discarded the UI update, not the write).
  bool _isSubmitting = false;
  // Sequence number to track the latest rating request.
  // Older requests are discarded when a newer one arrives,
  // allowing button clicks to immediately interrupt pending operations.
  int _requestSequence = 0;
  // Track note IDs skipped during the current review session.
  // Skipped notes are excluded from the display queue but their
  // review scheduling data (nextReviewAt, stage, etc.) remains unchanged.
  final Set<String> _skippedNoteIds = {};
  // Total due notes at the start of this review session, used to compute
  // real progress (how many notes have been processed out of the original total).
  late int _totalAtStart;

  @override
  void initState() {
    super.initState();
    _currentNoteId = widget.note.id;
    // Read initial total from provider in the current build context.
    _totalAtStart = ref.read(notesProvider).dueNotes.length;
  }

  // Reactive: get due notes from provider, excluding those skipped this session.
  List<Note> get _reviewQueue => ref
      .read(notesProvider)
      .dueNotes
      .where((n) => !_skippedNoteIds.contains(n.id))
      .toList();

  Note? get _currentNote {
    if (_reviewQueue.isEmpty) return null;
    try {
      return _reviewQueue.firstWhere(
        (n) => n.id == _currentNoteId,
        orElse: () => _reviewQueue.first,
      );
    } catch (_) {
      return null;
    }
  }

  bool get _isValid => _currentNote != null && _reviewQueue.isNotEmpty;

  Future<void> _submitRating(int quality) async {
    if (!_isValid || _isSubmitting) return;

    // Capture the sequence number for this request.
    // If a newer request arrives while this one is pending,
    // the newer one will bump _requestSequence, causing this
    // request to be discarded when it completes.
    final mySequence = _requestSequence;

    // Block further submissions until this one completes.
    setState(() {
      _isSubmitting = true;
      _requestSequence++;
    });

    final currentId = _currentNote!.id;

    try {
      await ref.read(notesProvider.notifier).rateAndReview(currentId, quality);

      if (!mounted) return;

      // Only apply the result if this is still the latest request.
      if (mySequence != _requestSequence - 1) {
        // A newer request has arrived; discard this result.
        return;
      }

      // After rating, provider state is refreshed.
      // Use a single setState to avoid race conditions during tab switches.
      final remainingDue = ref.read(notesProvider).dueNotes;
      if (remainingDue.isEmpty) {
        // No more notes due - just clear current note.
        // Dialog will be shown via a post-frame callback to avoid
        // conflicts with potential route transitions.
        setState(() {
          _currentNoteId = null;
        });
        // Use addPostFrameCallback to ensure dialog is shown after
        // all pending frame updates (including route transitions).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(notesProvider).dueNotes.isEmpty) {
            _showCompleteDialog();
          }
        });
      } else {
        // Auto-select the first remaining due note.
        setState(() {
          _currentNoteId = remainingDue.first.id;
        });
      }
    } catch (e) {
      debugPrint('[_submitRating] Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _skipNote() {
    if (!_isValid) return;
    final currentId = _currentNote!.id;

    // Mark current note as skipped in this session.
    setState(() {
      _skippedNoteIds.add(currentId);
    });

    // After marking as skipped, _reviewQueue getter will exclude it.
    // If no notes remain, show completion dialog.
    if (_reviewQueue.isEmpty) {
      _showCompleteDialog();
    } else {
      setState(() {
        // Auto-select the first remaining due note.
        _currentNoteId = _reviewQueue.first.id;
      });
    }
  }

  void _showCompleteDialog() {
    if (!mounted) return;
    // Use a post-frame callback to ensure the dialog is shown after
    // all pending frame updates and route transitions are complete.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showGeneralDialog(
        context: context,
        barrierDismissible: false,
        barrierLabel: '完成',
        transitionDuration: DesignTokens.durMed,
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                ),
              ),
              child: child,
            ),
          );
        },
        pageBuilder: (context, animation, secondaryAnimation) =>
            const _CompleteDialogContent(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final note = _currentNote;
    final queue = _reviewQueue;

    if (!_isValid || note == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('复习')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('没有待复习的笔记'),
              const SizedBox(height: DesignTokens.spaceMd),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('返回'),
              ),
            ],
          ),
        ),
      );
    }

    // Calculate real progress: how many notes have been processed (rated + skipped)
    // out of the total due notes at the start of this session.
    final processed = _totalAtStart - queue.length;
    final progress = '${processed + 1}/$_totalAtStart';
    final progressValue = processed / _totalAtStart;

    return Scaffold(
      appBar: AppBar(
        title: const Text('复习'),
        leading: Padding(
          padding: const EdgeInsets.only(left: DesignTokens.spaceMd),
          child: Center(
            child: Text(
              progress,
              style: TextStyle(
                color: AppTheme.primaryColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.arrow_forward_ios),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: '返回',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(DesignTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Progress Bar
            LinearProgressIndicator(
              value: progressValue,
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation(AppTheme.primaryColor),
              borderRadius: BorderRadius.circular(4),
              minHeight: 6,
            ),
            const SizedBox(height: DesignTokens.spaceXl),
            AnimatedSwitcher(
              duration: DesignTokens.durFast,
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[
                    ...previousChildren,
                    ?currentChild,
                  ],
                );
              },
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<String>(note.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Date badge
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius:
                              BorderRadius.circular(DesignTokens.radiusSm),
                        ),
                        child: Text(
                          '${note.createdAt.year}-${note.createdAt.month.toString().padLeft(2, '0')}-${note.createdAt.day.toString().padLeft(2, '0')} 记录',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spaceMd),

                    // Content Section - Title
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '内容',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.spaceSm),

                    // Text Content Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(DesignTokens.spaceMd),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(
                          alpha:
                              Theme.of(context).brightness == Brightness.dark
                                  ? 0.10
                                  : 0.06,
                        ),
                        borderRadius:
                            BorderRadius.circular(DesignTokens.radiusMd),
                      ),
                      child: SelectableText(
                        note.content,
                        style: TextStyle(
                          fontSize: 18,
                          height: 1.8,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),

                    // Images Section
                    if (note.imagePaths.isNotEmpty) ...[
                      const SizedBox(height: DesignTokens.spaceXl),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '图片',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DesignTokens.spaceSm),
                      Container(
                        padding: const EdgeInsets.all(DesignTokens.spaceXs),
                        child: ImagePreview(imagePaths: note.imagePaths),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Review Buttons Section
            Text(
              '复习评价',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            ReviewButtonGroup(
              onRating: _submitRating,
              enabled: !_isSubmitting,
            ),

            const SizedBox(height: DesignTokens.spaceMd),

            // Skip button - only enabled when there are other notes to skip to.
            Center(
              child: TextButton(
                onPressed: queue.length > 1 ? _skipNote : null,
                child: const Text('跳过此条'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompleteDialogContent extends StatefulWidget {
  const _CompleteDialogContent();

  @override
  State<_CompleteDialogContent> createState() => _CompleteDialogContentState();
}

class _CompleteDialogContentState extends State<_CompleteDialogContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iconScale = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeOutBack),
    );
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
      ),
      title: Row(
        children: [
          ScaleTransition(
            scale: iconScale,
            child: const Icon(
              Icons.celebration,
              color: AppTheme.successColor,
              size: 28,
            ),
          ),
          const SizedBox(width: DesignTokens.spaceSm),
          const Text('复习完成！'),
        ],
      ),
      content: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('今日所有待复习内容已完成'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(DesignTokens.spaceMd),
                decoration: BoxDecoration(
                  color: AppTheme.successColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
                ),
                child: Text(
                  '继续保持，明天见！',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.successColor,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const Positioned.fill(child: CelebrationConfetti()),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).maybePop();
          },
          child: const Text('返回'),
        ),
      ],
    );
  }
}
