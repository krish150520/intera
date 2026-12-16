import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intera/features/navigation/widgets/floating_glass_nav_bar.dart';

class _TestUnifiedShell extends StatefulWidget {
  final bool disableAnimations;
  final bool isDarkMode;

  const _TestUnifiedShell({
    this.disableAnimations = false,
    this.isDarkMode = false,
  });

  @override
  State<_TestUnifiedShell> createState() => _TestUnifiedShellState();
}

class _TestUnifiedShellState extends State<_TestUnifiedShell> {
  static const int _homeIndex = 0;
  static const int _createIndex = 2;
  int _currentIndex = _homeIndex;
  bool _isMinimized = false;
  int _createTapCount = 0;
  final List<GlobalKey<NavigatorState>> _navKeys =
      List.generate(5, (_) => GlobalKey<NavigatorState>());

  static const _items = [
    GlassNavItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    GlassNavItemData(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      label: 'Discover',
    ),
    GlassNavItemData(
      icon: Icons.add_rounded,
      activeIcon: Icons.add_rounded,
      label: 'Create',
    ),
    GlassNavItemData(
      icon: Icons.people_outline_rounded,
      activeIcon: Icons.people_rounded,
      label: 'Communities',
    ),
    GlassNavItemData(
      icon: Icons.assignment_turned_in_outlined,
      activeIcon: Icons.assignment_turned_in_rounded,
      label: 'Tasks',
    ),
  ];

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.metrics.pixels <= 0) {
      if (_isMinimized) setState(() => _isMinimized = false);
      return false;
    }
    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse && !_isMinimized) {
        setState(() => _isMinimized = true);
      } else if (notification.direction == ScrollDirection.forward &&
          _isMinimized) {
        setState(() => _isMinimized = false);
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 6 && !_isMinimized) {
        setState(() => _isMinimized = true);
      } else if (delta < -4 && _isMinimized) {
        setState(() => _isMinimized = false);
      }
    }
    return false;
  }

  bool get _activeTabCanPop =>
      _navKeys[_currentIndex].currentState?.canPop() ?? false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: widget.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: widget.disableAnimations),
        child: PopScope(
          key: const ValueKey('glass_pop_scope'),
          canPop: _currentIndex == _homeIndex && !_activeTabCanPop,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final nav = _navKeys[_currentIndex].currentState;
            if (nav != null && nav.canPop()) {
              await nav.maybePop();
              if (mounted) setState(() {});
              return;
            }
            if (_currentIndex != _homeIndex) {
              setState(() {
                _currentIndex = _homeIndex;
                _isMinimized = false;
              });
            }
          },
          child: Scaffold(
            extendBody: true,
            body: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: IndexedStack(
                index: _currentIndex,
                children: List.generate(_items.length, (i) {
                  return Navigator(
                    key: _navKeys[i],
                    observers: [
                      _TestNavObserver(
                        onChanged: () {
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                    onGenerateRoute: (_) => MaterialPageRoute(
                      builder: (ctx) => ListView(
                        children: [
                          if (i == _homeIndex)
                            SizedBox(
                              height: 160,
                              child: PageView(
                                children: const [
                                  Center(child: Text('Slide 1')),
                                  Center(child: Text('Slide 2')),
                                ],
                              ),
                            ),
                          ElevatedButton(
                            onPressed: () async {
                              await Navigator.of(ctx).push(
                                MaterialPageRoute(
                                  builder: (_) => Scaffold(
                                    body: Center(child: Text('Detail $i')),
                                  ),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                            child: Text('Push $i'),
                          ),
                          for (var k = 0; k < 30; k++)
                            ListTile(title: Text('Tab $i Item $k')),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
            bottomNavigationBar: _activeTabCanPop
                ? null
                : FloatingGlassNavBar(
                    items: _items,
                    currentIndex: _currentIndex,
                    actionIndex: _createIndex,
                    isMinimized: _isMinimized,
                    reduceMotion: widget.disableAnimations,
                    isDarkMode: widget.isDarkMode,
                    primaryColor: widget.isDarkMode
                        ? const Color(0xFF9C8CFF)
                        : Colors.deepPurple,
                    surfaceColor: widget.isDarkMode
                        ? const Color(0xFF1E223D)
                        : Colors.white,
                    inactiveColor:
                        widget.isDarkMode ? Colors.white70 : Colors.grey,
                    onExpand: () => setState(() => _isMinimized = false),
                    onTap: (i) {
                      if (i == _createIndex) {
                        setState(() {
                          _isMinimized = false;
                          _createTapCount++;
                        });
                        return;
                      }
                      setState(() {
                        _isMinimized = false;
                        _currentIndex = i;
                      });
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _TestNavObserver extends NavigatorObserver {
  final VoidCallback onChanged;
  _TestNavObserver({required this.onChanged});

  void _notify() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => onChanged());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();
}

void main() {
  testWidgets('renders 5 unified tabs with + Create and no BackdropFilter',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Communities'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });

  testWidgets('tapping + Create triggers action without switching tab',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    final state =
        tester.state<_TestUnifiedShellState>(find.byType(_TestUnifiedShell));
    expect(state._createTapCount, 1);
    expect(state._currentIndex, 0);
  });

  testWidgets('enforces minimum 48x48 tap targets and semantics labels',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    for (final label in ['Home', 'Discover', 'Create', 'Communities', 'Tasks']) {
      final finder = find.bySemanticsLabel(label);
      expect(finder, findsOneWidget);
      final size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(48.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    }
  });

  testWidgets(
      'minimizes into one single 52x52 circle on scroll down and expands on tap',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 60.0);
    // Single 52x52 circle at the bottom when minimized (inner tap target >= 48x48).
    final circleFinder = find.bySemanticsLabel('Expand navigation (Home)');
    expect(circleFinder, findsOneWidget);
    expect(tester.getSize(circleFinder).width, greaterThanOrEqualTo(48.0));
    expect(tester.getSize(circleFinder).height, greaterThanOrEqualTo(48.0));
    final pillContainer = tester.getSize(
      find
          .descendant(
            of: find.byType(FloatingGlassNavBar),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    expect(pillContainer.width, 52.0);
    expect(pillContainer.height, 52.0);

    // Tapping the single circle expands back to the full 5-tab pill.
    await tester.tap(circleFinder);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);
    expect(find.text('Create'), findsOneWidget);
  });

  testWidgets('horizontal PageView swipe does not minimize bar',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Slide 2'), findsOneWidget);
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);
  });

  testWidgets('preserves tab selection and pops nested -> Home -> exit',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push 1'));
    await tester.pumpAndSettle();
    expect(find.text('Detail 1'), findsOneWidget);
    expect(find.byType(FloatingGlassNavBar), findsNothing);

    // Back 1: pops Detail 1 inside Discover tab and restores bottom nav.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Detail 1'), findsNothing);
    expect(find.byType(FloatingGlassNavBar), findsOneWidget);
    expect(
      tester.widget<PopScope>(find.byKey(const ValueKey('glass_pop_scope'))).canPop,
      isFalse,
    );

    // Back 2: returns to Home tab, where canPop becomes true.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<PopScope>(find.byKey(const ValueKey('glass_pop_scope'))).canPop,
      isTrue,
    );
  });

  testWidgets('hides bottom nav on pushed sub-route and restores on pop',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell());

    expect(find.byType(FloatingGlassNavBar), findsOneWidget);

    await tester.tap(find.text('Push 0'));
    await tester.pumpAndSettle();
    expect(find.text('Detail 0'), findsOneWidget);
    expect(find.byType(FloatingGlassNavBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Detail 0'), findsNothing);
    expect(find.byType(FloatingGlassNavBar), findsOneWidget);
  });

  testWidgets('adapts surface gradient colors to light and dark themes',
      (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell(isDarkMode: false));
    final lightContainer = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: find.byType(FloatingGlassNavBar),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final lightGrad =
        (lightContainer.decoration! as BoxDecoration).gradient! as LinearGradient;

    await tester.pumpWidget(const _TestUnifiedShell(isDarkMode: true));
    await tester.pumpAndSettle();
    final darkContainer = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: find.byType(FloatingGlassNavBar),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final darkGrad =
        (darkContainer.decoration! as BoxDecoration).gradient! as LinearGradient;

    expect(lightGrad.colors.first, isNot(equals(darkGrad.colors.first)));
  });

  testWidgets('respects Reduce Motion by snapping immediately', (tester) async {
    await tester.pumpWidget(const _TestUnifiedShell(disableAnimations: true));

    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pump();
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 60.0);
  });
}
