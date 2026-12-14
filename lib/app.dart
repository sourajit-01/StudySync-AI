import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/store.dart';
import 'core/theme.dart';
import 'features/account/account_screen.dart';
import 'features/device/device_lock.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/planner/focus_screen.dart';
import 'features/planner/planner_screen.dart';
import 'features/tools/study_tools_screen.dart';

final workspaceProvider = Provider<StudyStore>(
  (ref) => throw StateError('No open study workspace.'),
);

class StudyApp extends StatefulWidget {
  const StudyApp({
    super.key,
    required this.home,
    this.preferences,
    this.lockController,
  });
  final Widget home;
  final SharedPreferences? preferences;
  final DeviceLockController? lockController;

  @override
  State<StudyApp> createState() => _StudyAppState();
  static void setTheme(BuildContext context, ThemeMode mode) =>
      context.findAncestorStateOfType<_StudyAppState>()?.setTheme(mode);
  static ThemeMode mode(BuildContext context) =>
      context.findAncestorStateOfType<_StudyAppState>()?._mode ??
      ThemeMode.system;
}

class _StudyAppState extends State<StudyApp> {
  late ThemeMode _mode =
      ThemeMode.values
          .where(
            (value) =>
                value.name == widget.preferences?.getString('study_theme'),
          )
          .firstOrNull ??
      ThemeMode.system;
  late final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (context, state) => widget.home)],
  );
  void setTheme(ThemeMode mode) {
    setState(() => _mode = mode);
    widget.preferences?.setString('study_theme', mode.name);
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: router,
    builder: (context, child) {
      final route = child ?? const SizedBox.shrink();
      final gate = widget.lockController;
      return gate == null
          ? route
          : DeviceLockGate(controller: gate, child: route);
    },
    title: 'StudySync AI',
    debugShowCheckedModeBanner: false,
    theme: StudyTheme.build(Brightness.light),
    darkTheme: StudyTheme.build(Brightness.dark),
    themeMode: _mode,
  );
}

class Workspace extends StatelessWidget {
  const Workspace({
    super.key,
    required this.store,
    required this.firebaseReady,
    this.lockController,
    this.onShowSignIn,
    this.initialTab = 0,
  });
  final StudyStore store;
  final bool firebaseReady;
  final DeviceLockController? lockController;
  final int initialTab;
  final VoidCallback? onShowSignIn;
  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [workspaceProvider.overrideWithValue(store)],
    child: _WorkspaceTabs(
      firebaseReady: firebaseReady,
      lockController: lockController,
      initialTab: initialTab,
      onShowSignIn: onShowSignIn,
    ),
  );
}

class _WorkspaceTabs extends ConsumerStatefulWidget {
  const _WorkspaceTabs({
    required this.firebaseReady,
    this.lockController,
    required this.initialTab,
    this.onShowSignIn,
  });
  final bool firebaseReady;
  final DeviceLockController? lockController;
  final int initialTab;
  final VoidCallback? onShowSignIn;
  @override
  ConsumerState<_WorkspaceTabs> createState() => _WorkspaceTabsState();
}

class _WorkspaceTabsState extends ConsumerState<_WorkspaceTabs> {
  late int _selected = widget.initialTab;
  late final Set<int> _visited = {_selected};
  void _select(int n) => setState(() {
    _visited.add(n);
    _selected = n;
  });
  void _open(String target) {
    final store = ref.read(workspaceProvider);
    final Widget screen = switch (target) {
      'focus' => FocusScreen(store: store),
      'analytics' => AnalyticsScreen(store: store),
      _ => StudyToolsScreen(store: store),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(workspaceProvider);
    final lock = widget.lockController;
    final screens = <Widget>[
      HomeScreen(store: store, onOpen: _open, onTab: _select),
      PlannerScreen(store: store),
      AssistantScreen(store: store),
      LibraryScreen(store: store),
      AccountScreen(
        store: store,
        firebaseReady: widget.firebaseReady,
        onThemeChanged: (mode) {
          StudyApp.setTheme(context, mode);
          setState(() {});
        },
        themeMode: StudyApp.mode(context),
        deviceSettings: Column(
          children: [
            if (widget.onShowSignIn != null)
              ListTile(
                leading: const Icon(Icons.login_rounded),
                title: const Text('Sign in to sync'),
                onTap: widget.onShowSignIn,
              ),
            if (lock != null) DevicePreferencesTile(controller: lock),
            if (widget.firebaseReady)
              ListenableBuilder(
                listenable: store,
                builder: (context, _) => ListTile(
                  leading: Icon(
                    store.syncError != null
                        ? Icons.sync_problem_outlined
                        : Icons.sync_outlined,
                  ),
                  title: Text(
                    store.syncError != null
                        ? 'Sync paused'
                        : store.pendingSync > 0
                        ? 'Changes waiting to sync'
                        : 'Sync status',
                  ),
                  subtitle: Text(
                    store.syncError ??
                        (store.cloudEnabled
                            ? 'Cloud sync configured.'
                            : 'Sign in to enable cloud sync.'),
                  ),
                  trailing: store.cloudEnabled
                      ? IconButton(
                          tooltip: 'Retry sync',
                          icon: const Icon(Icons.refresh_rounded),
                          onPressed: store.sync,
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: IndexedStack(
            index: _selected,
            children: [
              for (var i = 0; i < screens.length; i++)
                if (_visited.contains(i))
                  TickerMode(enabled: i == _selected, child: screens[i])
                else
                  const SizedBox.shrink(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _ChapterDock(selected: _selected, onSelect: _select),
    );
  }
}

class _ChapterDock extends StatelessWidget {
  const _ChapterDock({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  static const destinations = [
    ('Home', 'Today', Icons.wb_sunny_outlined),
    ('Planner', 'Plan', Icons.edit_calendar_outlined),
    ('AI Assistant', 'Ask', Icons.auto_awesome_outlined),
    ('Library', 'Shelf', Icons.auto_stories_outlined),
    ('Profile', 'You', Icons.person_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        border: Border(top: BorderSide(color: c.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 4, 7, 2),
              child: Row(
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: selected == i,
                        button: true,
                        label: destinations[i].$1,
                        excludeSemantics: true,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => onSelect(i),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 60),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 38,
                                    height: 29,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: selected == i
                                          ? c.primaryContainer
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(
                                      destinations[i].$3,
                                      size: 18,
                                      color: selected == i
                                          ? c.onPrimaryContainer
                                          : c.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    destinations[i].$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: selected == i
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: selected == i
                                          ? c.primary
                                          : c.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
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
