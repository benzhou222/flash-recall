import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/note.dart';
import 'providers/notes_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/export_provider.dart';
import 'screens/home_screen.dart';
import 'screens/create_note_screen.dart';
import 'screens/review_screen.dart';
import 'screens/note_detail_screen.dart';
import 'services/storage_service.dart';
import 'services/export_import_service.dart';
import 'utils/theme.dart';
import 'utils/constants.dart';
import 'utils/navigation_observer.dart';
import 'routes/sliding_route.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize storage service
  final storage = StorageService();
  await storage.init();

  // Initialize export/import service
  final exportImportService = ExportImportService(storage: storage);

  runApp(
    ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(storage),
        exportImportServiceProvider.overrideWithValue(exportImportService),
      ],
      child: FlashRecallApp(
        initialStorage: storage,
        initialExportImportService: exportImportService,
      ),
    ),
  );
}

class FlashRecallApp extends ConsumerStatefulWidget {
  final StorageService initialStorage;
  final ExportImportService initialExportImportService;

  const FlashRecallApp({
    super.key,
    required this.initialStorage,
    required this.initialExportImportService,
  });

  @override
  ConsumerState<FlashRecallApp> createState() => _FlashRecallAppState();
}

class _FlashRecallAppState extends ConsumerState<FlashRecallApp> {
  @override
  void initState() {
    super.initState();
    // Defer provider initialization to after the first frame to avoid
    // modifying provider state during widget build lifecycle.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(notesProvider.notifier).setStorage(widget.initialStorage);
        ref
            .read(exportProvider.notifier)
            .setService(widget.initialExportImportService);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ref.watch(themeModeProvider);
    // Watch accent color provider and update AppTheme primary color.
    // Avoid side effects inside select callback - compute color separately.
    final accentColorIndex = ref.watch(accentColorProvider);
    AppTheme.primaryColor =
        accentColors[accentColorIndex % accentColors.length];

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      navigatorObservers: [globalNavigatorObserver],
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/create': (context) => const CreateNoteScreen(),
      },
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/review':
            final note = settings.arguments;
            if (note is! Note) return null;
            return SlidingRoute(
              builder: (context) => ReviewScreen(note: note),
              forwardDuration: const Duration(milliseconds: 300),
              reverseDuration: const Duration(milliseconds: 250),
              settings: settings,
            );
          case '/detail':
            final note = settings.arguments;
            if (note is! Note) return null;
            return SlidingRoute(
              builder: (context) => NoteDetailScreen(note: note),
              forwardDuration: const Duration(milliseconds: 300),
              reverseDuration: const Duration(milliseconds: 250),
              settings: settings,
            );
          default:
            return null;
        }
      },
      onUnknownRoute: (settings) => MaterialPageRoute(
        builder: (_) => const HomeScreen(),
        settings: settings,
      ),
    );
  }
}
