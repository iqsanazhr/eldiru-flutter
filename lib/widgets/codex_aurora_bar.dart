import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Full-width cosmic aurora shimmer loading bar (Codex style) for Live AI Status Card.
class CodexAuroraLoadingBar extends StatefulWidget {
  final double height;
  const CodexAuroraLoadingBar({super.key, this.height = 8});

  @override
  State<CodexAuroraLoadingBar> createState() => _CodexAuroraLoadingBarState();
}

class _CodexAuroraLoadingBarState extends State<CodexAuroraLoadingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              painter: _CodexAuroraPainter(
                progress: _ctrl.value,
                effortLevel: 'high',
                fillRatio: 1.0,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Interactive Codex-style animated Reasoning Effort pill slider.
class CodexReasoningEffortSlider extends StatefulWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const CodexReasoningEffortSlider({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  State<CodexReasoningEffortSlider> createState() => _CodexReasoningEffortSliderState();
}

class _CodexReasoningEffortSliderState extends State<CodexReasoningEffortSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxIdx = math.max(1, widget.labels.length - 1);
    final idx = widget.selectedIndex.clamp(0, widget.labels.length - 1);
    final ratio = widget.labels.length > 1 ? idx / maxIdx : 1.0;
    final activeLabel = widget.labels.isNotEmpty ? widget.labels[idx] : 'Medium';

    return SizedBox(
      height: 28,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalW = constraints.maxWidth;
          const thumbSize = 24.0;
          final fillWidth = thumbSize + (totalW - thumbSize) * ratio;

          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Track background
              Container(
                height: 22,
                width: totalW,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              // Animated cosmic aurora fill
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 22,
                width: fillWidth.clamp(thumbSize, totalW),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.effortViolet.withOpacity(ratio > 0.6 ? 0.45 : 0.28),
                      blurRadius: ratio > 0.6 ? 14 : 9,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: AnimatedBuilder(
                    animation: _ctrl,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _CodexAuroraPainter(
                          progress: _ctrl.value,
                          effortLevel: activeLabel.toLowerCase(),
                          fillRatio: 1.0,
                        ),
                      );
                    },
                  ),
                ),
              ),
              // Subtle stop dots
              IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      widget.labels.length,
                      (_) => Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.72),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Native Slider overlay for smooth touch & accessibility
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 22,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  overlayColor: AppColors.effortIndigo.withOpacity(0.14),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  thumbColor: Colors.white,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 12,
                    elevation: 3,
                  ),
                ),
                child: Slider(
                  value: idx.toDouble(),
                  min: 0,
                  max: maxIdx.toDouble(),
                  divisions: maxIdx,
                  onChanged: (v) => widget.onChanged(v.round()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CodexAuroraPainter extends CustomPainter {
  final double progress;
  final String effortLevel;
  final double fillRatio;

  const _CodexAuroraPainter({
    required this.progress,
    required this.effortLevel,
    required this.fillRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width * fillRatio, size.height);
    final isXHigh = effortLevel == 'xhigh' || effortLevel == 'max';
    final shift = (progress * 2.0) - 1.0;

    final grad = LinearGradient(
      begin: Alignment(-1.4 + shift, 0),
      end: Alignment(1.4 + shift, 0),
      colors: isXHigh
          ? const [
              Color(0xFF3D3499),
              Color(0xFF6346E8),
              Color(0xFFA855F7),
              Color(0xFFC084FC),
              Color(0xFF6346E8),
            ]
          : const [
              Color(0xFF2A5BC4),
              Color(0xFF4C4FD0),
              Color(0xFF7456F2),
              Color(0xFF9660F8),
              Color(0xFF4C4FD0),
            ],
    );

    canvas.drawRect(rect, Paint()..shader = grad.createShader(rect));

    // Glossy diagonal sheen
    final sheenX = (progress * 1.8 - 0.4) * size.width;
    final sheenRect = Rect.fromLTWH(sheenX - 48, 0, 96, size.height);
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withOpacity(0.0),
          Colors.white.withOpacity(0.28),
          Colors.white.withOpacity(0.0),
        ],
      ).createShader(sheenRect);
    canvas.drawRect(sheenRect, sheenPaint);

    // Drifting micro-starfield
    const seeds = [
      (0.08, 0.30, 1.3),
      (0.22, 0.72, 1.1),
      (0.37, 0.35, 1.5),
      (0.51, 0.68, 1.0),
      (0.66, 0.28, 1.4),
      (0.81, 0.65, 1.1),
      (0.93, 0.40, 1.3),
    ];
    for (var i = 0; i < seeds.length; i += 1) {
      final s = seeds[i];
      final x = ((s.$1 + progress * 0.45) % 1.0) * size.width;
      final y = s.$2 * size.height;
      final twinkle = 0.55 + 0.45 * math.sin((progress * 2 * math.pi) + i * 1.1);
      canvas.drawCircle(
        Offset(x, y),
        s.$3,
        Paint()..color = Colors.white.withOpacity(twinkle.clamp(0.25, 0.95)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CodexAuroraPainter old) =>
      old.progress != progress || old.effortLevel != effortLevel || old.fillRatio != fillRatio;
}
