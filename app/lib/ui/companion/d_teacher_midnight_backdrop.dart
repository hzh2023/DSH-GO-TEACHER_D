// Scheme B (暗潮午夜海) native Flutter backdrop for D 老师:
// 100% original ziwuu 2x clean cutout + silhouette cyan rim-light +
// midnight deep-sea painted background + animated underwater light shafts +
// gentle fluid cobalt whale tail + rising micro-bubbles & soft foreground bokeh.
//
// Used as the unified visual layer across 伙伴小屋 (underneath CompanionStage and
// during startup), 伙伴小屋语音通话 (CompanionBackdrop), and backdrop previews, so
// every screen featuring D 老师 shares the exact same cohesive deep-sea fusion.

import 'dart:math' as math;

import 'package:flutter/material.dart';

class DTeacherMidnightBackdrop extends StatefulWidget {
  const DTeacherMidnightBackdrop({
    super.key,
    this.bottomInset = 56,
    this.compact = false,
    this.animate = true,
  });

  /// Vertical lift above the bottom dock (composer or voice-call controls).
  final double bottomInset;

  /// True for small preview thumbnails (disables ticker & heavy bokeh).
  final bool compact;

  /// Set false to freeze on a calm still frame (e.g. reduced motion).
  final bool animate;

  @override
  State<DTeacherMidnightBackdrop> createState() => _DTeacherMidnightBackdropState();
}

class _DTeacherMidnightBackdropState extends State<DTeacherMidnightBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  bool get _running => widget.animate && !widget.compact;

  @override
  void initState() {
    super.initState();
    if (_running) _clock.repeat();
  }

  @override
  void didUpdateWidget(DTeacherMidnightBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_running && !_clock.isAnimating) {
      _clock.repeat();
    } else if (!_running && _clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations == true;
    final active = _running && !reduceMotion;
    if (!active && _clock.isAnimating) {
      _clock.stop();
    } else if (active && !_clock.isAnimating) {
      _clock.repeat();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 844.0;
        final bottomLift = widget.compact ? 0.0 : math.max(0.0, widget.bottomInset - 36.0);
        final usableH = math.max(120.0, h - widget.bottomInset - (widget.compact ? 4 : 54));
        const aspect = 788.0 / 908.0;
        final targetW = widget.compact
            ? w * 0.94
            : math.min(w * 0.92, math.min(440.0, usableH * aspect * 0.92));
        final targetH = targetW / aspect;

        return ClipRect(
          child: AnimatedBuilder(
            animation: _clock,
            builder: (context, _) {
              final t = _clock.value * math.pi * 2 * 2; // smooth continuous phase
              final breath = active ? math.sin(t * 1.35) : 0.0;
              final driftX = active ? math.sin(t * 0.80) * 3.0 : 0.0;
              final bobY = active ? -breath * 3.2 : 0.0;
              final tailWave = active ? math.sin(t * 1.44) : 0.0;
              final rimPulse = active ? (0.56 + 0.08 * math.sin(t * 1.6)) : 0.60;

              final tailW = targetW * 0.58;
              final tailH = tailW;
              final portraitLeft = (w - targetW) * 0.5 - (widget.compact ? 0 : w * 0.03) + driftX;
              final portraitBottom = bottomLift - bobY;

              return Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Painted anime deep-sea background
                  Image.asset(
                    'assets/companion/deepsea-midnight-bg.webp',
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF102A4F), Color(0xFF07162E), Color(0xFF030B1A)],
                        ),
                      ),
                    ),
                  ),

                  // 2. Scheme B midnight ocean cinematic grade
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x8A040E22), Color(0xA8051026), Color(0xD6030A18)],
                        stops: [0.0, 0.55, 1.0],
                      ),
                    ),
                  ),

                  // 3. Soft drifting volumetric underwater light shafts & mid bubbles
                  if (!widget.compact)
                    CustomPaint(
                      painter: _MidnightWaterPainter(phase: t, foreground: false),
                    ),

                  // 4. Gently swaying cobalt whale tail behind D 老师's right waist
                  if (!widget.compact)
                    Positioned(
                      left: portraitLeft + targetW * 0.44,
                      bottom: portraitBottom + targetH * 0.14 + tailWave * 4.5,
                      width: tailW,
                      height: tailH,
                      child: Transform.rotate(
                        angle: -0.58 + tailWave * 0.085,
                        alignment: Alignment.centerLeft,
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.mode(Color(0x52061636), BlendMode.srcATop),
                          child: Image.asset(
                            'assets/companion/d-teacher-tail-fluid.webp',
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),

                  // 5. 100% Original Ziwuu D 老师 with Satsuei midnight ambient grade + silhouette rim light
                  Positioned(
                    left: portraitLeft,
                    bottom: portraitBottom,
                    width: targetW,
                    height: targetH,
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..rotateZ(active ? math.sin(t * 0.72) * 0.008 : 0.0)
                        ..scale(1.0 + breath * 0.0055, 1.0 + breath * 0.0085),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Cool midnight underwater bounce light & smooth bottom depth fade clipped to ziwuu alpha
                          ShaderMask(
                            blendMode: BlendMode.srcATop,
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x3D14448A),
                                Color(0x520A224E),
                                Color(0x9E040F26),
                              ],
                              stops: [0.0, 0.56, 1.0],
                            ).createShader(bounds),
                            child: Image.asset(
                              'assets/companion/d-teacher-portrait-cutout.png',
                              fit: BoxFit.contain,
                              alignment: Alignment.bottomCenter,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                          // Exact silhouette-hugging cyan underwater rim light
                          Opacity(
                            opacity: rimPulse,
                            child: Image.asset(
                              'assets/companion/d-teacher-rim.webp',
                              fit: BoxFit.contain,
                              alignment: Alignment.bottomCenter,
                              colorBlendMode: BlendMode.screen,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 6. Soft-focus luminous foreground bokeh & atmospheric ocean haze
                  if (!widget.compact)
                    CustomPaint(
                      painter: _MidnightWaterPainter(phase: t, foreground: true),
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

class _MidnightWaterPainter extends CustomPainter {
  const _MidnightWaterPainter({required this.phase, required this.foreground});

  final double phase;
  final bool foreground;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (!foreground) {
      // Soft diagonal moonlit water shafts
      const shafts = [
        (0.25, 0.13, 0.24, 0.044, 0.42),
        (0.49, 0.20, 0.16, 0.052, 0.31),
        (0.71, 0.12, 0.06, 0.040, 0.49),
      ];
      for (var i = 0; i < shafts.length; i++) {
        final (u, wf, tilt, alpha, freq) = shafts[i];
        final sway = math.sin(phase * freq + i * 1.9) * 0.03;
        final pulse = 0.75 + 0.25 * math.sin(phase * freq * 1.3 + i * 2.1);
        final rw = wf * w;
        final rh = h * 0.78;
        canvas.save();
        canvas.translate(u * w, -h * 0.05);
        canvas.rotate(tilt + sway);
        final rect = Rect.fromLTWH(-rw * 0.5, 0, rw, rh);
        final paint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(175, 240, 255, alpha * pulse),
              Color.fromRGBO(110, 205, 255, alpha * pulse * 0.4),
              const Color(0x006ECDFF),
            ],
          ).createShader(rect);
        canvas.drawRect(rect, paint);
        canvas.restore();
      }
      // Subtle rising mid-water bubbles
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = const Color(0x38CBEFFF);
      for (var i = 0; i < 16; i++) {
        final u = ((i * 89 + 40) % 720) / 720.0;
        final v = (((i * 137) / 1280.0) - phase * (0.012 + (i % 4) * 0.004)) % 1.0;
        final bx = u * w + math.sin(phase * 1.2 + i) * 6;
        final by = (v < 0 ? v + 1 : v) * h;
        canvas.drawCircle(Offset(bx, by), 1.4 + (i % 3) * 0.85, stroke);
      }
    } else {
      // Soft-focus foreground luminous bokeh droplets
      for (var i = 0; i < 10; i++) {
        final u = ((i * 131 + 30) % 720) / 720.0;
        final v = (((i * 173 + 80) / 1280.0) - phase * (0.008 + (i % 3) * 0.003)) % 1.0;
        final px = u * w + math.sin(phase * 0.75 + i * 1.7) * 12;
        final py = (v < 0 ? v + 1 : v) * h;
        final r = 7.0 + (i % 4) * 4.5;
        final a = 0.065 + (i % 3) * 0.03;
        final rect = Rect.fromCircle(center: Offset(px, py), radius: r);
        final paint = Paint()
          ..shader = RadialGradient(
            colors: [
              Color.fromRGBO(215, 248, 255, a * 1.4),
              Color.fromRGBO(128, 218, 255, a * 0.5),
              const Color(0x0080DAFF),
            ],
          ).createShader(rect);
        canvas.drawCircle(Offset(px, py), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_MidnightWaterPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.foreground != foreground;
}
