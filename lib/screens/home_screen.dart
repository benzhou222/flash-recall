import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/notes_provider.dart';
import '../widgets/note_card.dart';
import '../widgets/staggered_entrance.dart';
import '../widgets/empty_state_illustration.dart';
import '../utils/theme.dart';
import '../utils/navigation_observer.dart';
import '../models/note.dart';
import '../routes/sliding_route.dart';
import 'create_note_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;
  late final PageController _pageController;
  // FocusNode for the search TextField in _AllNotesTab.
  // skipTraversal: true prevents automatic focus traversal.
  final FocusNode _searchFocusNode = FocusNode(skipTraversal: true);

  @override
  void initState() {
    super.initState();
    // PageController with keepAlive: true preserves state of each page
    _pageController = PageController(initialPage: 0, keepPage: true);
    // Wire up the global navigator observer to unfocus search field
    // when navigating to/from other pages.
    globalNavigatorObserver.onNavigationChange = () {
      if (mounted) {
        _searchFocusNode.unfocus();
      }
    };
  }

  @override
  void dispose() {
    // Clean up the callback reference to avoid memory leaks
    globalNavigatorObserver.onNavigationChange = null;
    _pageController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    // Unfocus search field when switching away from the notes tab (index 1)
    if (index != 1) {
      _searchFocusNode.unfocus();
    }
    setState(() {
      _currentIndex = index;
    });
  }

  void _onBottomNavTap(int index) {
    // Interrupt any ongoing route transitions by popping back to home.
    // This prevents the user from feeling "unresponsive" when clicking
    // the bottom nav while a page transition animation is still playing.
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    setState(() {
      _currentIndex = index;
    });
    // Animate PageView to the selected page
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.settings),
          onPressed: () => Navigator.push(
            context,
            SlidingRoute(
              builder: (_) => const SettingsScreen(),
              forwardDuration: const Duration(milliseconds: 300),
              reverseDuration: const Duration(milliseconds: 250),
              reverseDirection: true,
            ),
          ),
        ),
        title: const Text('FlashRecall'),
        actions: [
          Consumer(
            builder: (context, ref, child) {
              final isLoading = ref.watch(notesProvider).isLoading;
              return IconButton(
                icon: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                onPressed: isLoading ? null : _refresh,
              );
            },
          ),
        ],
      ),
      // PageView enables horizontal swipe navigation between tabs.
      // Each page keeps its state (search query, scroll position) thanks to keepPage: true.
      // Horizontal drag on PageView does not conflict with vertical scrolling inside each tab.
      body: PageView(
        controller: _pageController,
        onPageChanged: _onPageChanged,
        children: [
          const _DashboardTab(),
          _AllNotesTab(searchFocusNode: _searchFocusNode),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _BottomItem(
                icon: Icons.menu_book,
                label: '复习',
                isActive: _currentIndex == 0,
                onTap: () => _onBottomNavTap(0),
              ),
              const SizedBox(width: 28),
              _BottomItem(
                icon: Icons.note,
                label: '浏览',
                isActive: _currentIndex == 1,
                onTap: () => _onBottomNavTap(1),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: Builder(
        builder: (context) => SizedBox(
          key: _fabKey,
          width: 72,
          height: 72,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow:
                  DesignTokens.fabShadow(Theme.of(context).brightness),
            ),
            child: FloatingActionButton(
              onPressed: () => _navigateToCreate(context),
              elevation: 0,
              shape: const CircleBorder(),
              child: const Icon(Icons.add, size: 36),
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: _CenterDockedWithOffset(),
    );
  }

  final GlobalKey _fabKey = GlobalKey();

  Future<void> _refresh() async {
    await ref.read(notesProvider.notifier).refresh();
  }

  void _navigateToCreate(BuildContext fabContext) {
    final renderBox = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) {
      Navigator.pushNamed(context, '/create');
      return;
    }

    // Calculate the center of the FAB in the overlay area
    final fabCenter = renderBox.localToGlobal(Offset.zero,
        ancestor: context.findRenderObject());
    final size = renderBox.size;
    final origin =
        Offset(fabCenter.dx + size.width / 2, fabCenter.dy + size.height / 2);

    // Calculate the radius needed to cover the entire screen
    final screenSize = MediaQuery.of(context).size;
    final diagonal = sqrt(
      screenSize.width * screenSize.width +
          screenSize.height * screenSize.height,
    );
    final maxRadius = diagonal * 2;

    Navigator.push(
      context,
      _CircularRevealRoute(
        page: const CreateNoteScreen(),
        origin: origin,
        maxRadius: maxRadius,
      ),
    );
  }
}

/// A custom page route that animates a circular reveal from a given origin point.
/// Uses ClipPath to clip the new page to a growing circle, revealing it over the home page.
class _CircularRevealRoute extends PageRoute<void> {
  final Widget page;
  final Offset origin;
  final double maxRadius;

  _CircularRevealRoute({
    required this.page,
    required this.origin,
    required this.maxRadius,
  }) : super(settings: const RouteSettings(name: '/create'));

  @override
  bool get opaque => true;

  @override
  bool get barrierDismissible => true;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 600);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 600);

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return page;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Opening: easeIn (slow start, then accelerate)
    // Closing: easeIn applied in reverse direction (fast shrink first, then slow convergence)
    // Note: reverseCurve receives input 1->0, so easeIn (t^2) has high derivative near t=1 (fast), low near t=0 (slow)
    final curve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeIn,
      reverseCurve: Curves.easeIn,
    );

    // Use ClipPath to clip the new page to a growing circle.
    // The area outside the circle naturally shows the home page underneath.
    return ClipPath(
      clipper: _CircularRevealClipper(
        origin: origin,
        progress: curve,
      ),
      child: child,
    );
  }
}

/// Clipper that reveals a circle expanding from an origin point.
class _CircularRevealClipper extends CustomClipper<Path> {
  final Offset origin;
  final Animation<double> progress;

  _CircularRevealClipper({
    required this.origin,
    required this.progress,
  });

  @override
  Path getClip(Size size) {
    final diagonal = sqrt(
      size.width * size.width + size.height * size.height,
    );
    final radius = progress.value * diagonal * 1.5;
    return Path()..addOval(Rect.fromCircle(center: origin, radius: radius));
  }

  @override
  bool shouldReclip(_CircularRevealClipper oldClipper) {
    return origin != oldClipper.origin || progress != oldClipper.progress;
  }
}

// ========== Dashboard Tab - Due Notes ==========

class _DashboardTab extends ConsumerWidget {
  const _DashboardTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notesProvider);
    final dueNotes = state.dueNotes;
    final todayReviewed = state.todayReviewedCount;
    // Get calendar mode once at the parent level instead of per-card.
    final storage = ref.watch(storageServiceProvider);
    final isCalendarMode = storage.isCalendarDayScheduling();

    return RefreshIndicator(
      onRefresh: () => ref.read(notesProvider.notifier).refresh(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stats Banner
            _StatsBanner(
              dueCount: dueNotes.length,
              reviewedToday: todayReviewed,
            ),
            const SizedBox(height: DesignTokens.spaceMd),

            // Section Title
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spaceMd,
              ),
              child: Row(
                children: [
                  Icon(Icons.timer, color: AppTheme.primaryColor, size: 20),
                  const SizedBox(width: DesignTokens.spaceSm),
                  Text(
                    '今日待复习',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DesignTokens.spaceSm),

            // Due Notes List
            if (dueNotes.isEmpty)
              _EmptyState()
            else
              ...dueNotes.asMap().entries.map(
                (entry) {
                  final note = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: StaggeredEntrance(
                      key: ValueKey<String>(note.id),
                      index: entry.key,
                      child: NoteCard(
                        note: note,
                        isCalendarMode: isCalendarMode,
                        onTap: () => _startReview(context, note),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  void _startReview(BuildContext context, Note note) {
    Navigator.pushNamed(context, '/review', arguments: note);
  }
}

class _StatsBanner extends StatelessWidget {
  final int dueCount;
  final int reviewedToday;

  const _StatsBanner({required this.dueCount, required this.reviewedToday});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(DesignTokens.spaceMd),
      padding: const EdgeInsets.all(DesignTokens.spaceLg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor,
            AppTheme.primaryColor.withValues(alpha: 0.7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        boxShadow: DesignTokens.cardShadow(Theme.of(context).brightness),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '今日学习进度',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _StatItem(icon: Icons.pending, value: '$dueCount', label: '待复习'),
              Container(
                width: 1,
                height: 40,
                color: Colors.white.withValues(alpha: 0.3),
              ),
              _StatItem(
                icon: Icons.check_circle,
                value: '$reviewedToday',
                label: '已复习',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _StatItem({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 28),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyStateIllustration(kind: EmptyStateArt.check),
            const SizedBox(height: DesignTokens.spaceMd),
            Text(
              '暂无待复习内容',
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: DesignTokens.spaceSm),
            Text(
              '点击右下角按钮记录新的学习要点吧！',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ========== All Notes Tab (with Search) ==========

class _AllNotesTab extends ConsumerStatefulWidget {
  final FocusNode searchFocusNode;

  const _AllNotesTab({required this.searchFocusNode});

  @override
  ConsumerState<_AllNotesTab> createState() => _AllNotesTabState();
}

class _AllNotesTabState extends ConsumerState<_AllNotesTab> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _selectedTag;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value.trim().toLowerCase();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
    });
  }

  void _selectTag(String? tag) {
    setState(() {
      _selectedTag = tag;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesProvider);
    // Get calendar mode once at the parent level instead of per-card.
    final storage = ref.watch(storageServiceProvider);
    final isCalendarMode = storage.isCalendarDayScheduling();

    var allNotes = <Note>[...state.allNotes]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    // Use pre-computed tags from provider state instead of collecting in build.
    final allTags = state.allTags;

    // Filter by selected tag
    if (_selectedTag != null) {
      allNotes =
          allNotes.where((note) => note.tags.contains(_selectedTag)).toList();
    }

    // Filter by search query (content + tags)
    if (_query.isNotEmpty) {
      allNotes = allNotes.where((note) {
        final content = note.content.toLowerCase();
        final hasContentMatch = content.contains(_query);
        final hasTagMatch = note.tags.any(
          (tag) => tag.toLowerCase().contains(_query),
        );
        return hasContentMatch || hasTagMatch;
      }).toList();
    }

    final isFiltering = _selectedTag != null || _query.isNotEmpty;

    // Wrap entire tab content with GestureDetector to unfocus search field
    // when tapping anywhere outside the search box.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Unfocus the search field when tapping anywhere in the tab
        widget.searchFocusNode.unfocus();
      },
      child: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DesignTokens.spaceMd,
              12,
              DesignTokens.spaceMd,
              DesignTokens.spaceSm,
            ),
            child: TextField(
              focusNode: widget.searchFocusNode,
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: '搜索笔记内容或标签...',
                prefixIcon: Icon(Icons.search,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: _clearSearch,
                      )
                    : null,
                filled: true,
                fillColor: Theme.of(context).cardColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spaceMd,
                  vertical: 12,
                ),
              ),
            ),
          ),
          // Tag Filter Chips (horizontal scrollable)
          if (allTags.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spaceMd,
                ),
                itemCount: allTags.length + 1, // +1 for "全部" chip
                separatorBuilder: (_, _) =>
                    const SizedBox(width: DesignTokens.spaceSm),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return FilterChip(
                      label: const Text('全部'),
                      selected: _selectedTag == null,
                      onSelected: (_) => _selectTag(null),
                      selectedColor:
                          AppTheme.primaryColor.withValues(alpha: 0.2),
                      checkmarkColor: AppTheme.primaryColor,
                      side: _selectedTag == null
                          ? BorderSide(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.45,
                              ),
                            )
                          : null,
                    );
                  }
                  final tag = allTags[index - 1];
                  final isSelected = _selectedTag == tag;
                  return FilterChip(
                    label: Text(tag),
                    selected: isSelected,
                    onSelected: (_) => _selectTag(isSelected ? null : tag),
                    selectedColor:
                        AppTheme.primaryColor.withValues(alpha: 0.2),
                    checkmarkColor: AppTheme.primaryColor,
                    side: isSelected
                        ? BorderSide(
                            color: AppTheme.primaryColor.withValues(
                              alpha: 0.45,
                            ),
                          )
                        : null,
                  );
                },
              ),
            ),
          // Results count (when filtering)
          if (isFiltering)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spaceMd,
                vertical: DesignTokens.spaceXs,
              ),
              child: Text(
                '找到 ${allNotes.length} 条结果',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          // Notes List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(notesProvider.notifier).refresh(),
              child: allNotes.isEmpty
                  ? _EmptyAllState(isSearching: isFiltering)
                   : ListView.builder(
                       padding: const EdgeInsets.only(bottom: 80),
                       itemCount: allNotes.length,
                       itemBuilder: (context, index) {
                         final note = allNotes[index];
                         return StaggeredEntrance(
                           key: ValueKey<String>(note.id),
                           index: index,
                           child: NoteCard(
                             note: note,
                             showDueBadge: false,
                             isCalendarMode: isCalendarMode,
                             onTap: () => _viewNote(context, note),
                           ),
                         );
                       },
                     ),
            ),
          ),
        ],
      ),
    );
  }

  void _viewNote(BuildContext context, Note note) {
    Navigator.pushNamed(context, '/detail', arguments: note);
  }
}

class _BottomItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _BottomItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive
        ? AppTheme.primaryColor
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 72,
          height: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyAllState extends StatelessWidget {
  final bool isSearching;

  const _EmptyAllState({this.isSearching = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmptyStateIllustration(
            kind: isSearching ? EmptyStateArt.search : EmptyStateArt.notes,
          ),
          const SizedBox(height: DesignTokens.spaceMd),
          Text(
            isSearching ? '未找到匹配的笔记' : '还没有笔记',
            style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          if (isSearching) ...[
            const SizedBox(height: DesignTokens.spaceSm),
            Text(
              '尝试更换关键词搜索',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Custom FAB location that positions the button lower than centerDocked
class _CenterDockedWithOffset extends FloatingActionButtonLocation {
  const _CenterDockedWithOffset();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    // Get the centerDocked position first
    final centerDocked = FloatingActionButtonLocation.centerDocked;
    final baseOffset = centerDocked.getOffset(geometry);

    // Offset the FAB further down by 20 pixels
    return baseOffset + const Offset(0, 20);
  }
}
