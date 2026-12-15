import 'package:flutter/material.dart';

/// Descriptor for a single destination in [FloatingGlassNavBar].
class GlassNavItemData {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const GlassNavItemData({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Floating clay-style bottom navigation bar with a split layout:
/// - Left circular clay button (e.g. Discover)
/// - Center stadium-pill clay container (e.g. Home, Communities, Tasks)
/// - Right circular clay button (e.g. Search)
///
/// Uses soft opaque gradients, puffy outer shadows, and subtle inner rim
/// highlights instead of blur-based glassmorphism for crisp, zero-blur 60/120fps
/// rendering.
class FloatingGlassNavBar extends StatelessWidget {
  /// Ordered list of 5 items:
  /// `[0]` = left circular button, `[1..3]` = middle pill, `[4]` = right circular button.
  final List<GlassNavItemData> items;
  final int currentIndex;
  final bool isMinimized;
  final bool isHiddenForKeyboard;
  final bool reduceMotion;
  final bool enableBlur;
  final bool isDarkMode;
  final Color primaryColor;
  final Color surfaceColor;
  final Color inactiveColor;
  final ValueChanged<int> onTap;
  final VoidCallback? onExpand;

  const FloatingGlassNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.onExpand,
    this.isMinimized = false,
    this.isHiddenForKeyboard = false,
    this.reduceMotion = false,
    this.enableBlur = true,
    required this.isDarkMode,
    required this.primaryColor,
    required this.surfaceColor,
    required this.inactiveColor,
  }) : assert(items.length >= 3 && items.length <= 5,
            'FloatingGlassNavBar supports between 3 and 5 tabs.');

  Duration _duration(int ms) =>
      reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);

    final barHeight = isMinimized ? 52.0 : 64.0;
    final circleSize = isMinimized ? 52.0 : 64.0;
    const horizontalEdge = 16.0;
    final bottomEdge = mediaPadding.bottom + (isMinimized ? 8.0 : 10.0);

    final leftItem = (isMinimized &&
            currentIndex >= 0 &&
            currentIndex < items.length - 1)
        ? items[currentIndex]
        : items.first;
    final rightItem = items.last;
    final middleItems = items.sublist(1, items.length - 1);

    final activeColor = isDarkMode ? Colors.white : primaryColor;
    final labelInactiveColor = isDarkMode
        ? Colors.white.withValues(alpha: 0.78)
        : const Color(0xFF2B2F4A);

    return AnimatedSlide(
      duration: _duration(200),
      curve: Curves.easeOutCubic,
      offset: isHiddenForKeyboard ? const Offset(0, 1.4) : Offset.zero,
      child: AnimatedOpacity(
        duration: _duration(160),
        opacity: isHiddenForKeyboard ? 0.0 : 1.0,
        child: IgnorePointer(
          ignoring: isHiddenForKeyboard,
          child: Padding(
            padding: EdgeInsets.only(
              left: mediaPadding.left + horizontalEdge,
              right: mediaPadding.right + horizontalEdge,
              bottom: bottomEdge,
            ),
            child: RepaintBoundary(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Left circular clay button
                  // (shows Discover when expanded, or the active tab icon when minimized)
                  _CircularGlassTabButton(
                    item: leftItem,
                    selected: isMinimized
                        ? currentIndex != items.length - 1
                        : currentIndex == 0,
                    size: circleSize,
                    isMinimized: isMinimized,
                    reduceMotion: reduceMotion,
                    isDarkMode: isDarkMode,
                    activeColor: activeColor,
                    inactiveColor: labelInactiveColor,
                    primaryColor: primaryColor,
                    surfaceColor: surfaceColor,
                    onTap: () {
                      if (isMinimized && onExpand != null) {
                        onExpand!();
                      } else {
                        onTap(0);
                      }
                    },
                  ),
                  const SizedBox(width: 10),
                  // Center clay pill: collapses away when minimized,
                  // leaving only the two corner circles over the content.
                  Expanded(
                    child: IgnorePointer(
                      ignoring: isMinimized,
                      child: AnimatedOpacity(
                        duration: _duration(180),
                        curve: Curves.easeOutCubic,
                        opacity: isMinimized ? 0.0 : 1.0,
                        child: AnimatedScale(
                          duration: _duration(220),
                          curve: Curves.easeOutCubic,
                          scale: isMinimized ? 0.85 : 1.0,
                          child: _PillGlassTabGroup(
                            items: middleItems,
                            selectedMiddleIndex: (currentIndex >= 1 &&
                                    currentIndex <= items.length - 2)
                                ? currentIndex - 1
                                : -1,
                            height: barHeight,
                            isMinimized: isMinimized,
                            reduceMotion: reduceMotion,
                            isDarkMode: isDarkMode,
                            activeColor: activeColor,
                            inactiveColor: labelInactiveColor,
                            primaryColor: primaryColor,
                            surfaceColor: surfaceColor,
                            onTapMiddle: (midIndex) => onTap(midIndex + 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Right circular clay button (Search)
                  _CircularGlassTabButton(
                    item: rightItem,
                    selected: currentIndex == items.length - 1,
                    size: circleSize,
                    isMinimized: isMinimized,
                    reduceMotion: reduceMotion,
                    isDarkMode: isDarkMode,
                    activeColor: activeColor,
                    inactiveColor: labelInactiveColor,
                    primaryColor: primaryColor,
                    surfaceColor: surfaceColor,
                    onTap: () => onTap(items.length - 1),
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

/// Soft, matte claymorphism surface with gentle top-to-bottom lighting gradient,
/// puffy outer shadows, and a subtle sculpted rim border.
class _GlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double width;
  final double height;
  final bool isDarkMode;
  final Color surfaceColor;
  final Duration duration;

  const _GlassSurface({
    required this.child,
    required this.borderRadius,
    required this.width,
    required this.height,
    required this.isDarkMode,
    required this.surfaceColor,
    required this.duration,
  });

  @override
  Widget build(BuildContext context) {
    final topColor = isDarkMode
        ? Color.lerp(surfaceColor, Colors.white, 0.08)!
        : const Color(0xFFFFFFFF);
    final bottomColor = isDarkMode
        ? Color.lerp(surfaceColor, Colors.black, 0.14)!
        : const Color(0xFFEFF2FA);

    final rimColor = isDarkMode
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.95);

    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topColor, bottomColor],
      ),
      borderRadius: borderRadius,
      border: Border.all(color: rimColor, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: isDarkMode
              ? Colors.black.withValues(alpha: 0.42)
              : const Color(0xFF7B87B8).withValues(alpha: 0.22),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: isDarkMode
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.white.withValues(alpha: 0.85),
          blurRadius: 6,
          offset: const Offset(-2, -2),
        ),
      ],
    );

    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      width: width,
      height: height,
      decoration: decoration,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: child,
      ),
    );
  }
}

class _CircularGlassTabButton extends StatelessWidget {
  final GlassNavItemData item;
  final bool selected;
  final double size;
  final bool isMinimized;
  final bool reduceMotion;
  final bool isDarkMode;
  final Color activeColor;
  final Color inactiveColor;
  final Color primaryColor;
  final Color surfaceColor;
  final VoidCallback onTap;

  const _CircularGlassTabButton({
    required this.item,
    required this.selected,
    required this.size,
    required this.isMinimized,
    required this.reduceMotion,
    required this.isDarkMode,
    required this.activeColor,
    required this.inactiveColor,
    required this.primaryColor,
    required this.surfaceColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return _GlassSurface(
      borderRadius: BorderRadius.circular(size / 2),
      width: size,
      height: size,
      isDarkMode: isDarkMode,
      surfaceColor: surfaceColor,
      duration: duration,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (selected)
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDarkMode
                          ? [
                              primaryColor.withValues(alpha: 0.36),
                              primaryColor.withValues(alpha: 0.18),
                            ]
                          : [
                              const Color(0xFFF3F0FF),
                              primaryColor.withValues(alpha: 0.16),
                            ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(
                          alpha: isDarkMode ? 0.25 : 0.14,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          _GlassNavItem(
            item: item,
            selected: selected,
            isMinimized: isMinimized,
            reduceMotion: reduceMotion,
            activeColor: activeColor,
            inactiveColor: inactiveColor,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

class _PillGlassTabGroup extends StatelessWidget {
  final List<GlassNavItemData> items;
  final int selectedMiddleIndex;
  final double height;
  final bool isMinimized;
  final bool reduceMotion;
  final bool isDarkMode;
  final Color activeColor;
  final Color inactiveColor;
  final Color primaryColor;
  final Color surfaceColor;
  final ValueChanged<int> onTapMiddle;

  const _PillGlassTabGroup({
    required this.items,
    required this.selectedMiddleIndex,
    required this.height,
    required this.isMinimized,
    required this.reduceMotion,
    required this.isDarkMode,
    required this.activeColor,
    required this.inactiveColor,
    required this.primaryColor,
    required this.surfaceColor,
    required this.onTapMiddle,
  });

  Duration _duration(int ms) =>
      reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  @override
  Widget build(BuildContext context) {
    return _GlassSurface(
      borderRadius: BorderRadius.circular(height / 2),
      width: double.infinity,
      height: height,
      isDarkMode: isDarkMode,
      surfaceColor: surfaceColor,
      duration: _duration(220),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / items.length;
          final showIndicator = selectedMiddleIndex >= 0;
          final indicatorWidth = (slotWidth - 8).clamp(48.0, 96.0);
          final indicatorHeight = height - 10;
          final leftOffset = showIndicator
              ? (slotWidth * selectedMiddleIndex) +
                  (slotWidth - indicatorWidth) / 2
              : 0.0;

          return Stack(
            children: [
              AnimatedPositioned(
                duration: _duration(260),
                curve: Curves.easeOutCubic,
                left: leftOffset,
                top: 5,
                width: indicatorWidth,
                height: indicatorHeight,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: _duration(150),
                    opacity: showIndicator ? 1.0 : 0.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDarkMode
                              ? [
                                  primaryColor.withValues(alpha: 0.36),
                                  primaryColor.withValues(alpha: 0.18),
                                ]
                              : [
                                  const Color(0xFFF3F0FF),
                                  primaryColor.withValues(alpha: 0.16),
                                ],
                        ),
                        borderRadius:
                            BorderRadius.circular(indicatorHeight / 2),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(
                              alpha: isDarkMode ? 0.25 : 0.14,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: List.generate(items.length, (i) {
                  return Expanded(
                    child: _GlassNavItem(
                      item: items[i],
                      selected: selectedMiddleIndex == i,
                      isMinimized: isMinimized,
                      reduceMotion: reduceMotion,
                      activeColor: activeColor,
                      inactiveColor: inactiveColor,
                      onTap: () => onTapMiddle(i),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GlassNavItem extends StatefulWidget {
  final GlassNavItemData item;
  final bool selected;
  final bool isMinimized;
  final bool reduceMotion;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _GlassNavItem({
    required this.item,
    required this.selected,
    required this.isMinimized,
    required this.reduceMotion,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  @override
  State<_GlassNavItem> createState() => _GlassNavItemState();
}

class _GlassNavItemState extends State<_GlassNavItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _pressScale;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: widget.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 150),
      lowerBound: 0.94,
      upperBound: 1.0,
      value: 1.0,
    );
    _pressScale = _pressController;
  }

  @override
  void didUpdateWidget(covariant _GlassNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reduceMotion != widget.reduceMotion) {
      _pressController.duration = widget.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 150);
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorDuration = widget.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final switchDuration = widget.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final labelDuration = widget.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return Semantics(
      label: widget.item.label,
      selected: widget.selected,
      button: true,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) {
              if (!widget.reduceMotion) {
                _pressController.animateTo(0.94, curve: Curves.easeOutCubic);
              }
            },
            onTapUp: (_) {
              if (!widget.reduceMotion) {
                _pressController.animateTo(1.0, curve: Curves.easeOutCubic);
              }
              widget.onTap();
            },
            onTapCancel: () {
              if (!widget.reduceMotion) {
                _pressController.animateTo(1.0, curve: Curves.easeOutCubic);
              }
            },
            child: Center(
              child: ScaleTransition(
                scale: widget.reduceMotion
                    ? const AlwaysStoppedAnimation(1.0)
                    : _pressScale,
                child: TweenAnimationBuilder<Color?>(
                  duration: colorDuration,
                  tween: ColorTween(
                    end: widget.selected
                        ? widget.activeColor
                        : widget.inactiveColor,
                  ),
                  builder: (context, color, _) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: switchDuration,
                          child: Icon(
                            widget.selected
                                ? widget.item.activeIcon
                                : widget.item.icon,
                            key: ValueKey(widget.selected),
                            size: widget.isMinimized ? 20 : 21,
                            color: color,
                          ),
                        ),
                        AnimatedContainer(
                          duration: labelDuration,
                          curve: Curves.easeOutCubic,
                          height: widget.isMinimized ? 0 : 14,
                          child: AnimatedOpacity(
                            duration: labelDuration,
                            opacity: widget.isMinimized ? 0.0 : 1.0,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.item.label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 10,
                                    height: 1.1,
                                    fontWeight: widget.selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: color,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
