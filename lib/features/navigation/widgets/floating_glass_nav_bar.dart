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

/// Floating clay-style bottom navigation bar:
/// - Expanded: one unified stadium pill with all tabs (including `+` Create).
/// - Minimized (on scroll down): shrinks smoothly into ONE single circle
///   showing the active tab's icon, and expands back on tap or scroll up.
class FloatingGlassNavBar extends StatelessWidget {
  final List<GlassNavItemData> items;
  final int currentIndex;
  final int? actionIndex;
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
    this.actionIndex,
    this.onExpand,
    this.isMinimized = false,
    this.isHiddenForKeyboard = false,
    this.reduceMotion = false,
    this.enableBlur = true,
    required this.isDarkMode,
    required this.primaryColor,
    required this.surfaceColor,
    required this.inactiveColor,
  }) : assert(items.length >= 2 && items.length <= 5,
            'FloatingGlassNavBar supports between 2 and 5 tabs.');

  Duration _duration(int ms) =>
      reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark || isDarkMode;

    final barHeight = isMinimized ? 52.0 : 64.0;
    const horizontalEdge = 16.0;
    final bottomEdge = mediaPadding.bottom + (isMinimized ? 8.0 : 10.0);

    final resolvedPrimary = primaryColor;
    final resolvedSurface = surfaceColor;
    final activeColor = dark ? colorScheme.onSurface : resolvedPrimary;
    final labelInactiveColor = inactiveColor;

    return AnimatedSlide(
      duration: _duration(200),
      curve: Curves.easeOutCubic,
      offset: isHiddenForKeyboard ? const Offset(0, 1.4) : Offset.zero,
      child: AnimatedOpacity(
        duration: _duration(160),
        opacity: isHiddenForKeyboard ? 0.0 : 1.0,
        child: IgnorePointer(
          ignoring: isHiddenForKeyboard,
          child: AnimatedPadding(
            duration: _duration(220),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(
              left: mediaPadding.left + horizontalEdge,
              right: mediaPadding.right + horizontalEdge,
              bottom: bottomEdge,
            ),
            child: RepaintBoundary(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1.0,
                child: _PillGlassTabGroup(
                  items: items,
                  selectedIndex: currentIndex,
                  actionIndex: actionIndex,
                  height: barHeight,
                  isMinimized: isMinimized,
                  reduceMotion: reduceMotion,
                  isDarkMode: dark,
                  activeColor: activeColor,
                  inactiveColor: labelInactiveColor,
                  primaryColor: resolvedPrimary,
                  surfaceColor: resolvedSurface,
                  onExpand: onExpand,
                  onTap: onTap,
                ),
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
        : Color.lerp(surfaceColor, Colors.white, 0.65)!;
    final bottomColor = isDarkMode
        ? Color.lerp(surfaceColor, Colors.black, 0.14)!
        : Color.lerp(surfaceColor, const Color(0xFFDCE3F5), 0.45)!;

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

class _PillGlassTabGroup extends StatelessWidget {
  final List<GlassNavItemData> items;
  final int selectedIndex;
  final int? actionIndex;
  final double height;
  final bool isMinimized;
  final bool reduceMotion;
  final bool isDarkMode;
  final Color activeColor;
  final Color inactiveColor;
  final Color primaryColor;
  final Color surfaceColor;
  final ValueChanged<int> onTap;
  final VoidCallback? onExpand;

  const _PillGlassTabGroup({
    required this.items,
    required this.selectedIndex,
    required this.actionIndex,
    required this.height,
    required this.isMinimized,
    required this.reduceMotion,
    required this.isDarkMode,
    required this.activeColor,
    required this.inactiveColor,
    required this.primaryColor,
    required this.surfaceColor,
    required this.onTap,
    required this.onExpand,
  });

  Duration _duration(int ms) =>
      reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  @override
  Widget build(BuildContext context) {
    final activeItem = (selectedIndex >= 0 && selectedIndex < items.length)
        ? items[selectedIndex]
        : items.first;

    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = isMinimized ? 52.0 : constraints.maxWidth;

        return _GlassSurface(
          borderRadius: BorderRadius.circular(height / 2),
          width: targetWidth,
          height: height,
          isDarkMode: isDarkMode,
          surfaceColor: surfaceColor,
          duration: _duration(240),
          child: isMinimized
              ? Semantics(
                  label: 'Expand navigation (${activeItem.label})',
                  button: true,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (onExpand != null) {
                          onExpand!();
                        } else {
                          onTap(selectedIndex);
                        }
                      },
                      child: Center(
                        child: Icon(
                          activeItem.activeIcon,
                          size: 22,
                          color: activeColor,
                        ),
                      ),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, innerConstraints) {
                    final slotWidth = innerConstraints.maxWidth / items.length;
                    final showIndicator = selectedIndex >= 0 &&
                        selectedIndex < items.length &&
                        selectedIndex != actionIndex;
                    final indicatorWidth = (slotWidth - 8).clamp(48.0, 96.0);
                    final indicatorHeight = height - 10;
                    final leftOffset = showIndicator
                        ? (slotWidth * selectedIndex) +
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
                                            Color.lerp(surfaceColor,
                                                primaryColor, 0.08)!,
                                            primaryColor.withValues(alpha: 0.16),
                                          ],
                                  ),
                                  borderRadius: BorderRadius.circular(
                                      indicatorHeight / 2),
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
                            if (i == actionIndex) {
                              return Expanded(
                                child: _ClayCreateNavItem(
                                  label: items[i].label,
                                  reduceMotion: reduceMotion,
                                  primaryColor: primaryColor,
                                  inactiveColor: inactiveColor,
                                  isDarkMode: isDarkMode,
                                  onTap: () => onTap(i),
                                ),
                              );
                            }
                            return Expanded(
                              child: _GlassNavItem(
                                item: items[i],
                                selected: selectedIndex == i,
                                isMinimized: false,
                                reduceMotion: reduceMotion,
                                activeColor: activeColor,
                                inactiveColor: inactiveColor,
                                onTap: () => onTap(i),
                              ),
                            );
                          }),
                        ),
                      ],
                    );
                  },
                ),
        );
      },
    );
  }
}

class _ClayCreateNavItem extends StatefulWidget {
  final String label;
  final bool reduceMotion;
  final Color primaryColor;
  final Color inactiveColor;
  final bool isDarkMode;
  final VoidCallback onTap;

  const _ClayCreateNavItem({
    required this.label,
    required this.reduceMotion,
    required this.primaryColor,
    required this.inactiveColor,
    required this.isDarkMode,
    required this.onTap,
  });

  @override
  State<_ClayCreateNavItem> createState() => _ClayCreateNavItemState();
}

class _ClayCreateNavItemState extends State<_ClayCreateNavItem>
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
  void didUpdateWidget(covariant _ClayCreateNavItem oldWidget) {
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
    return Semantics(
      label: widget.label,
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.lerp(widget.primaryColor, Colors.white, 0.18)!,
                            widget.primaryColor,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: widget.primaryColor.withValues(
                              alpha: widget.isDarkMode ? 0.42 : 0.28,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                            color: widget.inactiveColor,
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
