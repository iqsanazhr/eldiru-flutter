import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class EldiruSplitNavTab {
  final String id;
  final String tooltip;
  final IconData selectedIcon;
  final IconData unselectedIcon;

  const EldiruSplitNavTab({
    required this.id,
    required this.tooltip,
    required this.selectedIcon,
    required this.unselectedIcon,
  });
}

const List<EldiruSplitNavTab> eldiruSplitTabs = [
  EldiruSplitNavTab(
    id: 'home',
    tooltip: 'Beranda',
    selectedIcon: Icons.home_rounded,
    unselectedIcon: Icons.home_outlined,
  ),
  EldiruSplitNavTab(
    id: 'ai',
    tooltip: 'Gemini',
    selectedIcon: Icons.auto_awesome_rounded,
    unselectedIcon: Icons.auto_awesome_outlined,
  ),
  EldiruSplitNavTab(
    id: 'web',
    tooltip: 'Web Eldiru',
    selectedIcon: Icons.public_rounded,
    unselectedIcon: Icons.public_outlined,
  ),
  EldiruSplitNavTab(
    id: 'settings',
    tooltip: 'AI & Konteks',
    selectedIcon: Icons.tune_rounded,
    unselectedIcon: Icons.tune_outlined,
  ),
];

/// KasKu Flutter-style Split Floating Bottom Navigation Bar:
/// Left: Frosted Glass Pill Dock (4 crisp icon tabs + active cobalt indicator bar).
/// Right: Detached 60x60 Royal Cobalt Circular Action Orb (Tap = Mode Simple 1-Klik, Long-press = Fullscreen Eldiru).
class EldiruSplitNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onPrimaryActionTap;
  final VoidCallback onFullscreenToggle;
  final IconData primaryIcon;
  final String primaryTooltip;
  final bool isBusy;

  const EldiruSplitNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onPrimaryActionTap,
    required this.onFullscreenToggle,
    this.primaryIcon = Icons.bolt_rounded,
    this.primaryTooltip = 'Mode Simple 1-Klik (Tahan untuk Fullscreen Eldiru)',
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            // LEFT: Compact Frosted Glass Pill Dock (4 crisp icon tabs)
            Expanded(
              child: Container(
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: AppColors.copilotCardShadow,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: AppColors.ink.withOpacity(0.08),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: List.generate(eldiruSplitTabs.length, (index) {
                          final tab = eldiruSplitTabs[index];
                          final isSelected = index == currentIndex;
                          final color = isSelected
                              ? AppColors.bluePrimary
                              : AppColors.inkMuted;

                          return Expanded(
                            child: Tooltip(
                              message: tab.tooltip,
                              child: _TactileScale(
                                pressedScale: 0.92,
                                onTap: () => onTabSelected(index),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  height: double.infinity,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.blueSoft
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(26),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isSelected
                                            ? tab.selectedIcon
                                            : tab.unselectedIcon,
                                        color: color,
                                        size: 22,
                                      ),
                                      const SizedBox(height: 2),
                                      AnimatedContainer(
                                        duration: const Duration(milliseconds: 160),
                                        curve: Curves.easeOut,
                                        width: isSelected ? 14 : 0,
                                        height: 2.5,
                                        decoration: BoxDecoration(
                                          color: AppColors.bluePrimary,
                                          borderRadius: BorderRadius.circular(100),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // RIGHT: Detached Royal Cobalt Action Orb
            Tooltip(
              message: primaryTooltip,
              child: GestureDetector(
                onLongPress: onFullscreenToggle,
                child: _TactileScale(
                  pressedScale: 0.93,
                  onTap: isBusy ? null : onPrimaryActionTap,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.primaryButtonGradient,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x38437CEF),
                          blurRadius: 18,
                          offset: Offset(0, 6),
                        ),
                        BoxShadow(
                          color: Color(0x1F2A5BC4),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: isBusy
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Icon(
                              primaryIcon,
                              color: Colors.white,
                              size: 28,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TactileScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  const _TactileScale({
    required this.child,
    this.onTap,
    this.pressedScale = 0.94,
  });

  @override
  State<_TactileScale> createState() => _TactileScaleState();
}

class _TactileScaleState extends State<_TactileScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
