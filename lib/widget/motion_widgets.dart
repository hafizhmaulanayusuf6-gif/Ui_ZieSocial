import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ziesocial/core/app_theme.dart';

/// Efek shimmer kilau lembut (compositor-friendly) adaptif Light/Dark Mode.
class AppShimmer extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const AppShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1300),
  });

  @override
  State<AppShimmer> createState() => _AppShimmerState();
}

class _AppShimmerState extends State<AppShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.of(context).isDark;
    final baseColor = isDark
        ? const Color(0xFF1F2630)
        : const Color(0xFFE8ECF2);
    final highlightColor = isDark
        ? const Color(0xFF2B3340)
        : const Color(0xFFF5F7FA);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final slide = _controller.value * 2.0 - 0.5;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: const Alignment(-1.0, -0.25),
                end: const Alignment(1.0, 0.25),
                colors: [baseColor, highlightColor, baseColor],
                stops: const [0.15, 0.5, 0.85],
                transform: _SlidingGradientTransform(slidePercent: slide),
              ).createShader(bounds);
            },
            child: child,
          );
        },
      ),
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;

  const _SlidingGradientTransform({required this.slidePercent});

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * slidePercent, 0.0, 0.0);
  }
}

/// Placeholder kotak atau lingkaran untuk skeleton loading.
class ShimmerBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final bool isCircle;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 8,
    this.isCircle = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.of(context).isDark;
    final fillColor = isDark
        ? const Color(0xFF1F2630)
        : const Color(0xFFE8ECF2);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fillColor,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Wrapper sentuhan taktil yang mengecil halus saat ditekan dengan opsi haptic.
class ScaleTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool enableHaptic;
  final bool mediumHaptic;

  const ScaleTap({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.94,
    this.enableHaptic = true,
    this.mediumHaptic = false,
  });

  @override
  State<ScaleTap> createState() => _ScaleTapState();
}

class _ScaleTapState extends State<ScaleTap> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed != value && mounted) {
      setState(() => _isPressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.enableHaptic) {
                if (widget.mediumHaptic) {
                  HapticFeedback.mediumImpact();
                } else {
                  HapticFeedback.lightImpact();
                }
              }
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Menganimasikan skala ikon dengan pantulan elastis saat berubah aktif -> true.
class SpringBounceIcon extends StatefulWidget {
  final bool isActive;
  final Widget child;

  const SpringBounceIcon({
    super.key,
    required this.isActive,
    required this.child,
  });

  @override
  State<SpringBounceIcon> createState() => _SpringBounceIconState();
}

class _SpringBounceIconState extends State<SpringBounceIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.28,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.28,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 58,
      ),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(covariant SpringBounceIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// 3 titik indikator mengetik yang memantul bergantian secara halus.
class AnimatedTypingDots extends StatefulWidget {
  final Color color;
  final double dotSize;
  final double spacing;

  const AnimatedTypingDots({
    super.key,
    required this.color,
    this.dotSize = 4.5,
    this.spacing = 3.0,
  });

  @override
  State<AnimatedTypingDots> createState() => _AnimatedTypingDotsState();
}

class _AnimatedTypingDotsState extends State<AnimatedTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              final phase = (_controller.value - index * 0.2) % 1.0;
              final wave = phase < 0.5
                  ? math.sin((phase / 0.5) * math.pi)
                  : 0.0;
              return Padding(
                padding: EdgeInsets.only(right: index < 2 ? widget.spacing : 0),
                child: Transform.translate(
                  offset: Offset(0, -3.0 * wave),
                  child: Opacity(
                    opacity: 0.45 + 0.55 * wave,
                    child: Container(
                      width: widget.dotSize,
                      height: widget.dotSize,
                      decoration: BoxDecoration(
                        color: widget.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// Cincin gelombang lembut di belakang avatar panggilan masuk dan aktif.
class PulseRippleAvatar extends StatefulWidget {
  final double radius;
  final Color color;
  final int ringCount;
  final bool active;
  final Widget child;

  const PulseRippleAvatar({
    super.key,
    required this.radius,
    required this.color,
    this.ringCount = 3,
    this.active = true,
    required this.child,
  });

  @override
  State<PulseRippleAvatar> createState() => _PulseRippleAvatarState();
}

class _PulseRippleAvatarState extends State<PulseRippleAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    );
    if (widget.active) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PulseRippleAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;

    final boxSize = (widget.radius + 32) * 2;
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PulseRipplePainter(
                  animation: _controller,
                  color: widget.color,
                  ringCount: widget.ringCount,
                  baseRadius: widget.radius + 4,
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _PulseRipplePainter extends CustomPainter {
  final Animation<double> animation;
  final Color color;
  final int ringCount;
  final double baseRadius;

  _PulseRipplePainter({
    required this.animation,
    required this.color,
    required this.ringCount,
    required this.baseRadius,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.min(size.width, size.height) / 2;
    final spread = math.max(8.0, maxRadius - baseRadius);

    for (var i = 0; i < ringCount; i++) {
      final t = (animation.value + i / ringCount) % 1.0;
      final r = baseRadius + spread * Curves.easeOut.transform(t);
      final alpha = (1.0 - t) * 0.42;
      final paint = Paint()
        ..color = color.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PulseRipplePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.ringCount != ringCount ||
        oldDelegate.baseRadius != baseRadius;
  }
}

/// Indikator titik merah berdenyut + gelombang mini saat merekam Voice Note.
class VoiceRecordPulseBar extends StatefulWidget {
  final Color color;

  const VoiceRecordPulseBar({super.key, this.color = const Color(0xFFEF4444)});

  @override
  State<VoiceRecordPulseBar> createState() => _VoiceRecordPulseBarState();
}

class _VoiceRecordPulseBarState extends State<VoiceRecordPulseBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final pulse = 0.5 + 0.5 * math.sin(_controller.value * 2 * math.pi);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 0.85 + 0.3 * pulse,
                child: Opacity(
                  opacity: 0.65 + 0.35 * pulse,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ...List.generate(4, (i) {
                final wave =
                    0.35 +
                    0.65 *
                        (0.5 +
                            0.5 *
                                math.sin(
                                  (_controller.value * 2 * math.pi) + i * 1.1,
                                ));
                return Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 2.5 : 0),
                  child: Transform.scale(
                    scaleY: wave,
                    child: Container(
                      width: 2.5,
                      height: 14,
                      decoration: BoxDecoration(
                        color: widget.color.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}

/// Animasi masuk lembut (fade + slide) satu kali untuk pesan chat baru.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 180),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _fade = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(curved);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      ),
    );
  }
}

/// Fade-in halus 180ms saat gambar jaringan selesai decode tanpa berkedip dari cache.
Widget smoothImageFrameBuilder(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded) return child;
  return AnimatedOpacity(
    opacity: frame != null ? 1.0 : 0.0,
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOut,
    child: child,
  );
}

/// Animasi pop lembut saat badge notifikasi atau pesan belum dibaca muncul/berubah.
class AnimatedBadgePop extends StatelessWidget {
  final int count;
  final Widget child;

  const AnimatedBadgePop({super.key, required this.count, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (animatedChild, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(scale: animation, child: animatedChild),
        );
      },
      child: count > 0
          ? KeyedSubtree(key: ValueKey<int>(count), child: child)
          : const SizedBox.shrink(key: ValueKey<int>(0)),
    );
  }
}
