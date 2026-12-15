import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intera/features/navigation/widgets/floating_glass_nav_bar.dart';

class _TestGlassShell extends StatefulWidget {
  final bool disableAnimations;

  const _TestGlassShell({this.disableAnimations = false});

  @override
  State<_TestGlassShell> createState() => _TestGlassShellState();
}

class _TestGlassShellState extends State<_TestGlassShell> {
  static const int _homeIndex = 1;
  int _currentIndex = _homeIndex;
  bool _isMinimized = false;
  final List<GlobalKey<NavigatorState>> _navKeys =
      List.generate(5, (_) => GlobalKey<NavigatorState>());

  static const _items = [
    GlassNavItemData(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      label: 'Discover',
    ),
    GlassNavItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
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
    GlassNavItemData(
      icon: Icons.search_rounded,
      activeIcon: Icons.search_rounded,
      label: 'Search',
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
            bottomNavigationBar: FloatingGlassNavBar(
              items: _items,
              currentIndex: _currentIndex,
              isMinimized: _isMinimized,
              reduceMotion: widget.disableAnimations,
              isDarkMode: false,
              primaryColor: Colors.deepPurple,
              surfaceColor: Colors.white,
              inactiveColor: Colors.grey,
              onExpand: () => setState(() => _isMinimized = false),
              onTap: (i) {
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

void main() {
  testWidgets('renders 5 tabs with labels under icons and no BackdropFilter',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell());

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Communities'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
  });

  testWidgets('enforces minimum 48x48 tap targets and semantics labels',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell());

    for (final label in ['Discover', 'Home', 'Communities', 'Tasks', 'Search']) {
      final finder = find.bySemanticsLabel(label);
      expect(finder, findsOneWidget);
      final size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(48.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    }
  });

  testWidgets('shrinks to two corner circles on vertical scroll down and restores on scroll up',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell());

    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 60.0);

    // Middle pill fades out when minimized, leaving only the two corner circles.
    final middleOpacity = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity).at(1),
    );
    expect(middleOpacity.opacity, 0.0);

    // Scrolling up restores the full bar.
    await tester.drag(find.byType(ListView).first, const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);
  });

  testWidgets('horizontal PageView swipe does not shrink glass bar',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell());

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Slide 2'), findsOneWidget);
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 74.0);
  });

  testWidgets('preserves nested tab stack and pops nested -> Home -> exit',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell());

    // Switch to Discover (left circular button) and push a detail route.
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push 0'));
    await tester.pumpAndSettle();
    expect(find.text('Detail 0'), findsOneWidget);

    // Switch to Search (right circular button) and back to Discover: Detail 0 preserved.
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(find.text('Detail 0'), findsOneWidget);

    // Back 1: pops Detail 0 inside Discover tab.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Detail 0'), findsNothing);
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

  testWidgets('disables BackdropFilter blur and animations when Reduce Motion is on',
      (tester) async {
    await tester.pumpWidget(const _TestGlassShell(disableAnimations: true));

    expect(find.byType(BackdropFilter), findsNothing);

    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pump();
    expect(tester.getSize(find.byType(FloatingGlassNavBar)).height, 60.0);
  });
}
