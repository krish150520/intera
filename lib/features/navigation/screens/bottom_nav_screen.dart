import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/constants/strings.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../create/screens/create_post_screen.dart';
import '../../home/screens/home_feed_screen.dart';
import '../../home/screens/pinterest_feed_screen.dart';
import '../../videos/screens/communities_screen.dart';
import '../../tasks/screens/task_screen.dart';
import '../widgets/floating_glass_nav_bar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/services/reaction_service.dart';
import '../../../core/karma/karma_service.dart';
import '../../../core/services/permission_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../../../core/services/notification_service.dart';


class BottomNavScreen extends StatefulWidget {
  const BottomNavScreen({super.key});

  static const int homeIndex = 0;
  static const int discoverIndex = 1;
  static const int createIndex = 2;
  static const int communitiesIndex = 3;
  static const int tasksIndex = 4;

  static final ValueNotifier<int> indexNotifier = ValueNotifier<int>(homeIndex);

  static void switchToTab(int index) {
    indexNotifier.value = index;
  }

  static void switchToHome() {
    indexNotifier.value = homeIndex;
  }

  @override
  State<BottomNavScreen> createState() => _BottomNavScreenState();
}

class _BottomNavScreenState extends State<BottomNavScreen> {
  int _currentIndex = BottomNavScreen.homeIndex;
  bool _isBarMinimized = false;
  final Set<int> _visitedTabs = {BottomNavScreen.homeIndex};
  final List<GlobalKey<NavigatorState>> _navigatorKeys =
      List.generate(5, (_) => GlobalKey<NavigatorState>());
  final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _notificationsListenerInitialized = false;

  final List<GlassNavItemData> _items = const [
    GlassNavItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: AppStrings.home,
    ),
    GlassNavItemData(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      label: 'Discover',
    ),
    GlassNavItemData(
      icon: Icons.add_rounded,
      activeIcon: Icons.add_rounded,
      label: AppStrings.create,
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

  Widget _buildTabRoot(int index) {
    switch (index) {
      case BottomNavScreen.homeIndex:
        return const HomeFeedScreen();
      case BottomNavScreen.discoverIndex:
        return const PinterestFeedScreen();
      case BottomNavScreen.communitiesIndex:
        return const CommunitiesScreen();
      case BottomNavScreen.tasksIndex:
        return const HelpRequestScreen();
      default:
        return const HomeFeedScreen();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPermissions();
    });
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      ReactionService.syncUserPoints(uid);
      KarmaService.syncKarmaBalance(uid);
      _initLocalNotificationsAndListen(uid);
    }
    _currentIndex = BottomNavScreen.indexNotifier.value;
    BottomNavScreen.indexNotifier.addListener(_handleIndexChange);
  }

  Future<void> _initLocalNotificationsAndListen(String uid) async {
    if (_notificationsListenerInitialized) return;
    _notificationsListenerInitialized = true;

    try {
      // Fetch current FCM token on startup/permission grant and save to Firestore
      try {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null) {
          await NotificationService.saveFcmToken(token);
        }
      } catch (e) {
        debugPrint('FCM Token retrieval failed inside bottom_nav_screen: $e');
      }

      final androidInit = const AndroidInitializationSettings('@mipmap/ic_launcher');
      final iosInit = const DarwinInitializationSettings();
      final initSettings = InitializationSettings(android: androidInit, iOS: iosInit);
      await _localNotificationsPlugin.initialize(
        settings: initSettings,
      );

      final launchTime = Timestamp.now();
      FirebaseFirestore.instance
          .collection('notifications')
          .where('recipientId', isEqualTo: uid)
          .where('createdAt', isGreaterThan: launchTime)
          .snapshots()
          .listen((snap) {
            for (final change in snap.docChanges) {
              if (change.type == DocumentChangeType.added) {
                final data = change.doc.data() ?? {};
                final title = data['title'] ?? 'New Notification';
                final subtitle = data['subtitle'] ?? '';
                _showLocalNotification(title, subtitle);
              }
            }
          });
    } catch (e) {
      debugPrint('Error initializing local notifications: $e');
    }
  }

  void _showLocalNotification(String title, String body) async {
    final androidDetails = const AndroidNotificationDetails(
      'intera_channel_id',
      'INTERA Notifications',
      channelDescription: 'Real-time notifications for INTERA DMs, comments, and activities',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    );
    final iosDetails = const DarwinNotificationDetails();
    final platformDetails = NotificationDetails(android: androidDetails, iOS: iosDetails);
    await _localNotificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: title,
      body: body,
      notificationDetails: platformDetails,
    );
  }

  void _handleIndexChange() {
    if (mounted) {
      final newIndex = BottomNavScreen.indexNotifier.value;
      if (newIndex < 0 || newIndex >= _items.length) return;
      if (newIndex == BottomNavScreen.createIndex) {
        BottomNavScreen.indexNotifier.value = _currentIndex;
        _showCreateBottomSheet();
        return;
      }
      setState(() {
        _visitedTabs.add(newIndex);
        _currentIndex = newIndex;
      });
    }
  }

  @override
  void dispose() {
    BottomNavScreen.indexNotifier.removeListener(_handleIndexChange);
    super.dispose();
  }

  Future<void> _checkPermissions() async {
    try {
      final isGranted = await PermissionService.requestNotificationPermission(context);
      if (isGranted) {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          _initLocalNotificationsAndListen(uid);
        }
      }
    } catch (e) {
      debugPrint('Notification permission check failed: $e');
    }
  }


  void _setBarMinimized(bool minimized) {
    if (_isBarMinimized == minimized || !mounted) return;
    setState(() {
      _isBarMinimized = minimized;
    });
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    // Only respond to vertical scroll gestures so horizontal carousels,
    // TabBarViews, sliders, and swipe-back gestures never conflict.
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification.metrics.pixels <= 0) {
      _setBarMinimized(false);
      return false;
    }

    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse) {
        _setBarMinimized(true);
      } else if (notification.direction == ScrollDirection.forward) {
        _setBarMinimized(false);
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if (delta > 6.0) {
        _setBarMinimized(true);
      } else if (delta < -4.0) {
        _setBarMinimized(false);
      }
    }
    return false;
  }

  void _onTap(int index) {
    if (index == BottomNavScreen.createIndex) {
      HapticFeedback.selectionClick();
      _setBarMinimized(false);
      _showCreateBottomSheet();
      return;
    }
    if (index == _currentIndex) {
      _setBarMinimized(false);
      // Native convention: tapping the active tab pops its nested stack to root.
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    HapticFeedback.selectionClick();
    _setBarMinimized(false);
    BottomNavScreen.indexNotifier.value = index;
  }

  void _showCreateBottomSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return _CreateOptionsSheet(
          onSelectMedia: (file, isVideo) {
            Navigator.of(sheetCtx).pop();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CreatePostScreen(
                  initialMediaFile: file,
                  isVideo: isVideo,
                ),
              ),
            );
          },
          onSelectText: () {
            Navigator.of(sheetCtx).pop();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const CreatePostScreen(),
              ),
            );
          },
        );
      },
    );
  }

  bool get _activeTabCanPop =>
      _navigatorKeys[_currentIndex].currentState?.canPop() ?? false;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      // Allow Android predictive back when on Home tab at the root of its stack.
      canPop: _currentIndex == BottomNavScreen.homeIndex && !_activeTabCanPop,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navState = _navigatorKeys[_currentIndex].currentState;
        if (navState != null && navState.canPop()) {
          await navState.maybePop();
          if (mounted) setState(() {});
          return;
        }
        if (_currentIndex != BottomNavScreen.homeIndex) {
          _setBarMinimized(false);
          BottomNavScreen.switchToHome();
        }
      },
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: IndexedStack(
            index: _currentIndex,
            children: List.generate(_items.length, (i) {
              if (!_visitedTabs.contains(i)) {
                return const SizedBox.shrink();
              }
              return Navigator(
                key: _navigatorKeys[i],
                observers: [
                  _TabNavigatorObserver(
                    onStackChanged: () {
                      if (mounted) setState(() {});
                    },
                  ),
                ],
                onGenerateRoute: (settings) {
                  if (settings.name == null || settings.name == '/') {
                    return MaterialPageRoute(
                      builder: (_) => _buildTabRoot(i),
                      settings: settings,
                    );
                  }
                  final builder = AppRoutes.routes[settings.name];
                  if (builder != null) {
                    return MaterialPageRoute(
                      builder: builder,
                      settings: settings,
                    );
                  }
                  return AppRoutes.onGenerateRoute(settings);
                },
              );
            }),
          ),
        ),
        // Set resizeToAvoidBottomInset to false to prevent navigation bar jumping with keyboard
        resizeToAvoidBottomInset: false,
        // Hide bottom nav on pushed sub-routes (e.g. Story Create, Messages, Post Detail)
        bottomNavigationBar: _activeTabCanPop
            ? null
            : FloatingGlassNavBar(
                items: _items,
                currentIndex: _currentIndex,
                actionIndex: BottomNavScreen.createIndex,
                isMinimized: _isBarMinimized,
                isHiddenForKeyboard: isKeyboardOpen,
                reduceMotion: reduceMotion,
                isDarkMode: context.isDarkMode,
                primaryColor: c.primary,
                surfaceColor: c.surface,
                inactiveColor: c.textDim,
                onTap: _onTap,
                onExpand: () => _setBarMinimized(false),
              ),
      ),
    );
  }
}

class _TabNavigatorObserver extends NavigatorObserver {
  final VoidCallback onStackChanged;

  _TabNavigatorObserver({required this.onStackChanged});

  void _notify() {
    WidgetsBinding.instance.addPostFrameCallback((_) => onStackChanged());
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _notify();
}

class _CreateOptionsSheet extends StatelessWidget {
  final void Function(File file, bool isVideo) onSelectMedia;
  final VoidCallback onSelectText;

  const _CreateOptionsSheet({
    required this.onSelectMedia,
    required this.onSelectText,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final picker = ImagePicker();

    Future<void> pick(ImageSource source, bool isVideo) async {
      final file = isVideo
          ? await picker.pickVideo(source: source)
          : await picker.pickImage(source: source);
      if (file != null) {
        onSelectMedia(File(file.path), isVideo);
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      padding: EdgeInsets.only(
        top: 10,
        left: 24,
        right: 24,
        bottom: MediaQuery.paddingOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: c.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(Icons.close_rounded, color: c.textMuted),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Text(
                'Start creating now',
                style: TextStyle(
                  color: c.textHi,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _CreateOptionTile(
                icon: Icons.photo_library_outlined,
                label: 'Photo',
                onTap: () => pick(ImageSource.gallery, false),
              ),
              _CreateOptionTile(
                icon: Icons.video_library_outlined,
                label: 'Video',
                onTap: () => pick(ImageSource.gallery, true),
              ),
              _CreateOptionTile(
                icon: Icons.camera_alt_outlined,
                label: 'Camera',
                onTap: () => pick(ImageSource.camera, false),
              ),
              _CreateOptionTile(
                icon: Icons.article_outlined,
                label: 'Text Post',
                onTap: onSelectText,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreateOptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CreateOptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: c.primary, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: c.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
