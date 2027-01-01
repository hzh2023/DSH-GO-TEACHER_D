// Scheme B (暗潮午夜海) native Flutter 60fps cinema backdrop for D 老师:
// 100% original ziwuu 2x clean cutout + silhouette cyan rim-light +
// Satsuei animated underwater caustics + 80-slice spline-skinned fluid cobalt
// whale tail + midnight deep-sea painted background + gliding distant whale +
// rising bubbles & tail-tip trail bubbles + soft foreground bokeh + tap/mood
// spring physics.
//
// Used as the unified live visual layer across 伙伴小屋 (underneath CompanionStage
// and whenever WebView is not active), 伙伴小屋语音通话 (CompanionBackdrop), and
// backdrop previews, so every screen featuring D 老师 moves smoothly and shares
// the exact same cohesive deep-sea fusion.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Expressive animation state for D 老师's native deep-sea stage.
enum DTeacherMood { idle, listening, speaking, thinking }

/// Decoded and pre-graded ui.Image cache shared across all DTeacherMidnightBackdrop instances.
class _DTeacherAssets {
  _DTeacherAssets({
    required this.bg,
    required this.portrait,
    required this.blink,
    required this.speak,
    required this.rim,
    required this.tail,
  });

  final ui.Image? bg;
  final ui.Image? portrait;
  final ui.Image? blink;
  final ui.Image? speak;
  final ui.Image? rim;
  final ui.Image? tail;

  static _DTeacherAssets? _cached;
  static Future<_DTeacherAssets>? _loading;

  static _DTeacherAssets? get cached => _cached;

  static Future<_DTeacherAssets> load() {
    if (_cached != null) return Future.value(_cached);
    return _loading ??= _decodeAll();
  }

  static Future<ui.Image?> _decodeAsset(String path) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  /// Bakes the luminous Scheme B midnight underwater bounce light and lower
  /// suit hem fade into each portrait expression once, eliminating per-frame
  /// offscreen saveLayer() while preserving refined face & hair highlights.
  static ui.Image? _bakePortrait(ui.Image? raw) {
    if (raw == null) return null;
    try {
      final w = raw.width.toDouble();
      final h = raw.height.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
      final full = Rect.fromLTWH(0, 0, w, h);
      canvas.drawImage(raw, Offset.zero, Paint()..filterQuality = FilterQuality.high);
      canvas.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x2214448A),
              Color(0x3A0A224E),
              Color(0x86040F26),
            ],
            stops: [0.0, 0.56, 1.0],
          ).createShader(full),
      );
      final hemRect = Rect.fromLTWH(0, h * 0.78, w, h * 0.22);
      canvas.drawRect(
        hemRect,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00041026), Color(0xD2040E22)],
          ).createShader(hemRect),
      );
      final picture = recorder.endRecording();
      final baked = picture.toImageSync(raw.width, raw.height);
      picture.dispose();
      raw.dispose();
      return baked;
    } catch (_) {
      return raw;
    }
  }

  /// Bakes the midnight underwater tint + caustic sheen onto the whale tail
  /// texture once, eliminating the per-frame tail saveLayer().
  static ui.Image? _bakeTail(ui.Image? raw) {
    if (raw == null) return null;
    try {
      final w = raw.width.toDouble();
      final h = raw.height.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
      final full = Rect.fromLTWH(0, 0, w, h);
      canvas.drawImage(raw, Offset.zero, Paint()..filterQuality = FilterQuality.high);
      canvas.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..color = const Color(0x5A061636),
      );
      canvas.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = const LinearGradient(
            begin: Alignment(-0.7, -0.9),
            end: Alignment(0.9, 0.9),
            colors: [
              Color(0x369CE8FF),
              Color(0x0A7DD3FC),
              Color(0x2693E0FF),
              Color(0x3D081C42),
            ],
            stops: [0.0, 0.45, 0.75, 1.0],
          ).createShader(full),
      );
      final picture = recorder.endRecording();
      final baked = picture.toImageSync(raw.width, raw.height);
      picture.dispose();
      raw.dispose();
      return baked;
    } catch (_) {
      return raw;
    }
  }

  static Future<_DTeacherAssets> _decodeAll() async {
    final results = await Future.wait([
      _decodeAsset('assets/companion/deepsea-midnight-bg.webp'),
      _decodeAsset('assets/companion/d-teacher-portrait-cutout.png'),
      _decodeAsset('assets/companion/d-teacher-blink.webp'),
      _decodeAsset('assets/companion/d-teacher-speak.webp'),
      _decodeAsset('assets/companion/d-teacher-rim.webp'),
      _decodeAsset('assets/companion/d-teacher-tail-fluid.webp'),
    ]);
    final loaded = _DTeacherAssets(
      bg: results[0],
      portrait: _bakePortrait(results[1]),
      blink: _bakePortrait(results[2]),
      speak: _bakePortrait(results[3]),
      rim: results[4],
      tail: _bakeTail(results[5]),
    );
    _cached = loaded;
    return loaded;
  }
}

class _TrailBubble {
  _TrailBubble({
    required this.x,
    required this.y,
    required this.r,
    required this.vy,
    required this.vx,
    required this.life,
    required this.phase,
  });

  double x;
  double y;
  final double r;
  final double vy;
  final double vx;
  double life;
  final double phase;
}

class DTeacherMidnightBackdrop extends StatefulWidget {
  const DTeacherMidnightBackdrop({
    super.key,
    this.bottomInset = 56,
    this.compact = false,
    this.animate = true,
    this.mood = DTeacherMood.idle,
    this.tapPulse = 0,
  });

  /// Vertical lift above the bottom dock (composer or voice-call controls).
  final double bottomInset;

  /// True for small preview thumbnails (disables ticker & heavy bokeh).
  final bool compact;

  /// Set false to freeze on a calm still frame (e.g. reduced motion).
  final bool animate;

  /// Current conversational state driving tail rhythm, speaking bob & bubbles.
  final DTeacherMood mood;

  /// Increment to trigger a lively tap reaction (nod + tail flick + `!` cue + bubbles).
  final int tapPulse;

  /// Pre-decodes the 4 Scheme B textures so the first painted frame is live.
  static Future<void> precacheAssets() => _DTeacherAssets.load();

  @override
  State<DTeacherMidnightBackdrop> createState() => _DTeacherMidnightBackdropState();
}

class _DTeacherMidnightBackdropState extends State<DTeacherMidnightBackdrop>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);
  _DTeacherAssets? _assets = _DTeacherAssets.cached;

  Duration _lastElapsed = Duration.zero;
  double _simTime = 0.0;
  double _flickEnergy = 0.0;
  double _flickVel = 0.0;
  double _nodEnergy = 0.0;
  double _nodVel = 0.0;
  double _cueAt = -10.0;
  double _bubbleAcc = 0.0;
  double _nextBlinkAt = 2.8;
  double _blinkEndAt = -1.0;
  double _speakPhase = 0.0;
  Offset _lastFlukeTip = const Offset(290, 520);
  final List<_TrailBubble> _trailBubbles = [];
  final math.Random _rng = math.Random(42);
  final Float64List _tailXs = Float64List(_DTeacherCinemaPainter._tailSlices + 1);
  final Float64List _tailYs = Float64List(_DTeacherCinemaPainter._tailSlices + 1);

  bool get _shouldRun => widget.animate && !widget.compact;
  bool get _isBlinking => _simTime < _blinkEndAt;
  bool get _isMouthOpen => widget.mood == DTeacherMood.speaking && math.sin(_speakPhase) > 0.15;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    if (_assets == null) {
      unawaited(
        _DTeacherAssets.load().then((loaded) {
          if (!mounted) return;
          setState(() => _assets = loaded);
          _repaint.value++;
        }),
      );
    }
    if (_shouldRun) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(DTeacherMidnightBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tapPulse != oldWidget.tapPulse) {
      _triggerTapReaction();
    }
    if (widget.mood != oldWidget.mood && widget.mood == DTeacherMood.speaking) {
      _flickVel += 2.2;
      _spawnTrailBubble(_lastFlukeTip, burst: 4);
    }
    if (_shouldRun && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    } else if (!_shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _triggerTapReaction() {
    _nodVel += 4.2;
    _flickVel += 3.9;
    _cueAt = _simTime;
    _spawnTrailBubble(_lastFlukeTip, burst: 7);
    _repaint.value++;
  }

  void _spawnTrailBubble(Offset origin, {int burst = 1}) {
    for (var i = 0; i < burst; i++) {
      if (_trailBubbles.length > 36) _trailBubbles.removeAt(0);
      _trailBubbles.add(
        _TrailBubble(
          x: origin.dx + (_rng.nextDouble() - 0.5) * 24,
          y: origin.dy + (_rng.nextDouble() - 0.5) * 18,
          r: 1.5 + _rng.nextDouble() * 2.8,
          vy: 20 + _rng.nextDouble() * 24,
          vx: (_rng.nextDouble() - 0.5) * 12,
          life: 1.0,
          phase: _rng.nextDouble() * math.pi * 2,
        ),
      );
    }
  }

  void _onTick(Duration elapsed) {
    final dtRaw = _lastElapsed == Duration.zero
        ? 1 / 60
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final dt = dtRaw.clamp(0.0, 0.05);
    _simTime += dt;

    // Organic spring physics matching Scheme B comic.js
    _flickVel += (-14.5 * _flickEnergy - 3.9 * _flickVel) * dt;
    _flickEnergy += _flickVel * dt;

    _nodVel += (-26.0 * _nodEnergy - 6.2 * _nodVel) * dt;
    _nodEnergy += _nodVel * dt;

    // Natural automatic blink every ~3.0–5.4s (140ms closed eyes)
    if (_simTime >= _nextBlinkAt) {
      _blinkEndAt = _simTime + 0.14;
      _nextBlinkAt = _simTime + 3.0 + _rng.nextDouble() * 2.4;
    }

    final speaking = widget.mood == DTeacherMood.speaking;
    if (speaking) {
      _speakPhase += dt * 13.5;
    } else {
      _speakPhase = 0.0;
    }

    _bubbleAcc += dt * (speaking ? 1.85 : 0.78);
    if (_bubbleAcc >= 1.0) {
      _bubbleAcc = 0.0;
      _spawnTrailBubble(_lastFlukeTip, burst: 1);
    }

    for (var i = _trailBubbles.length - 1; i >= 0; i--) {
      final b = _trailBubbles[i];
      b.y -= b.vy * dt;
      b.x += (b.vx + math.sin(_simTime * 4.2 + b.phase) * 11) * dt;
      b.life -= dt * 0.48;
      if (b.life <= 0) {
        _trailBubbles.removeAt(i);
      }
    }

    _repaint.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations == true;
    final active = _shouldRun && !reduceMotion;
    if (!active && _ticker.isActive) {
      _ticker.stop();
    } else if (active && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }

    final assets = _assets;
    if (assets == null || assets.portrait == null) {
      // Immediate first-frame fallback while ui.Image finishes async decode.
      return _StaticFallbackBackdrop(bottomInset: widget.bottomInset, compact: widget.compact);
    }

    return ClipRect(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _DTeacherCinemaPainter(
            repaint: _repaint,
            assets: assets,
            state: this,
            bottomInset: widget.bottomInset,
            compact: widget.compact,
            active: active,
            mood: widget.mood,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _DTeacherCinemaPainter extends CustomPainter {
  _DTeacherCinemaPainter({
    required Listenable repaint,
    required this.assets,
    required this.state,
    required this.bottomInset,
    required this.compact,
    required this.active,
    required this.mood,
  }) : super(repaint: repaint);

  final _DTeacherAssets assets;
  final _DTeacherMidnightBackdropState state;
  final double bottomInset;
  final bool compact;
  final bool active;
  final DTeacherMood mood;

  static const _tailSlices = 36;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final t = active ? state._simTime : 0.0;
    final speaking = mood == DTeacherMood.speaking;
    final thinking = mood == DTeacherMood.thinking;

    // 1. Background + Scheme B midnight ocean grade + light shafts + distant whale
    _paintMidnightBackground(canvas, w, h, t);

    // 2. Mid-depth rising bubbles
    if (!compact) {
      _paintMidBubbles(canvas, w, h, t);
    }

    // Character framing geometry (matches refined 680x886 portrait proportions)
    final bottomLift = compact ? 0.0 : math.max(0.0, bottomInset - 36.0);
    final usableH = math.max(120.0, h - bottomInset - (compact ? 4.0 : 54.0));
    final pBase = assets.portrait!;
    final aspect = pBase.height > 0 ? pBase.width / pBase.height : (680.0 / 886.0);
    final targetW = compact
        ? w * 0.94
        : math.min(w * 0.94, math.min(440.0, usableH * aspect * 0.96));
    final targetH = targetW / aspect;

    final breath = active ? math.sin(t * 1.35) : 0.0;
    final floatX = active ? math.sin(t * 0.80) * 4.4 : 0.0;
    final bobY = active
        ? (-breath * 4.2 + state._nodEnergy * 8.0 + (speaking ? math.sin(t * 6.0) * 2.0 : 0.0))
        : 0.0;
    final pivotX = w * 0.5 - (compact ? 0.0 : w * 0.03) + floatX;
    final baseBottomY = h - bottomLift;

    // 3. 80-Slice Continuous Spline-Skinned Fluid Cobalt Whale Tail
    if (!compact && assets.tail != null) {
      _paintSkinnedFluidTail(
        canvas,
        w,
        h,
        t,
        speaking: speaking,
        thinking: thinking,
        portraitW: targetW,
        portraitH: targetH,
        pivotX: pivotX,
        baseBottomY: baseBottomY,
        driftX: floatX,
        bobY: bobY,
      );
    }

    // 4. 100% Original Ziwuu D 老师 + Satsuei ambient grade + caustics + silhouette rim light
    _paintZiwuuCharacter(
      canvas,
      t,
      targetW: targetW,
      targetH: targetH,
      pivotX: pivotX,
      baseBottomY: baseBottomY,
      breath: breath,
      bobY: bobY,
      floatX: floatX,
    );

    // 5. Tail-tip trail bubbles + foreground soft-focus luminous bokeh + haze
    if (!compact) {
      _paintForegroundLayer(canvas, w, h, t);
    }
  }

  void _paintMidnightBackground(Canvas canvas, double w, double h, double t) {
    final bg = assets.bg;
    if (bg != null) {
      final zoom = compact ? 1.02 : (1.055 + math.sin(t * 0.35) * 0.008);
      final py = compact ? 0.0 : math.sin(t * 0.55) * 2.6;
      final scale = math.max(w / bg.width, h / bg.height) * zoom;
      final bw = bg.width * scale;
      final bh = bg.height * scale;
      final dst = Rect.fromLTWH((w - bw) * 0.5, (h - bh) * 0.5 + py, bw, bh);
      final src = Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble());
      canvas.drawImageRect(bg, src, dst, Paint()..filterQuality = FilterQuality.medium);
    } else {
      canvas.drawRect(
        Offset.zero & Size(w, h),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF102A4F), Color(0xFF07162E), Color(0xFF030B1A)],
          ).createShader(Offset.zero & Size(w, h)),
      );
    }

    // Scheme B midnight ocean grade
    final rect = Offset.zero & Size(w, h);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x88040E22), Color(0xA6051026), Color(0xD6030A18)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    if (compact) return;

    // 4 drifting overhead moonlit volumetric shafts
    const shafts = [
      (0.25, 0.13, 0.24, 0.048, 0.42),
      (0.49, 0.20, 0.16, 0.056, 0.31),
      (0.71, 0.12, 0.06, 0.044, 0.49),
      (0.87, 0.15, -0.04, 0.036, 0.37),
    ];
    for (var i = 0; i < shafts.length; i++) {
      final (u, wf, tilt, alpha, freq) = shafts[i];
      final sway = math.sin(t * freq + i * 1.9) * 0.032;
      final pulse = 0.72 + 0.28 * math.sin(t * (freq * 1.4) + i * 2.3);
      final rw = wf * w;
      final rh = h * 0.78;
      canvas.save();
      canvas.translate(u * w, -h * 0.05);
      canvas.rotate(tilt + sway);
      final r = Rect.fromLTWH(-rw * 0.5, 0, rw, rh);
      canvas.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(175, 240, 255, alpha * pulse),
              Color.fromRGBO(110, 205, 255, alpha * pulse * 0.42),
              const Color(0x006ECDFF),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(r),
      );
      canvas.restore();
    }

    // Distant slow-gliding whale silhouette in the midnight abyss
    final whaleCycle = (t * 0.032) % 1.0;
    final wx = -90.0 + whaleCycle * (w + 180.0);
    final wy = h * 0.22 + math.sin(t * 0.6) * 8.0;
    final wAlpha = math.sin(whaleCycle * math.pi) * 0.18;
    if (wAlpha > 0.01) {
      canvas.save();
      canvas.translate(wx, wy);
      canvas.scale(0.62, 0.62);
      final path = Path()
        ..moveTo(0, 0)
        ..cubicTo(26, -16, 76, -14, 108, 2)
        ..cubicTo(120, 8, 132, 3, 142, -8)
        ..cubicTo(140, 4, 138, 10, 144, 17)
        ..cubicTo(130, 11, 120, 11, 104, 13)
        ..cubicTo(68, 22, 24, 18, 0, 0)
        ..close();
      canvas.drawPath(path, Paint()..color = Color.fromRGBO(30, 75, 133, wAlpha));
      canvas.restore();
    }
  }

  void _paintMidBubbles(Canvas canvas, double w, double h, double t) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final dot = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 24; i++) {
      final u = ((i * 89 + 40) % 720) / 720.0;
      final speed = 0.013 + (i % 5) * 0.005;
      var v = (((i * 137) % 1280) / 1280.0 - t * speed) % 1.0;
      if (v < 0) v += 1.0;
      final bx = u * w + math.sin(t * 1.4 + i * 1.13) * 8.0;
      final by = v * h;
      final r = 1.4 + (i % 4) * 0.85;
      final alpha = (0.18 + (i % 3) * 0.11) * 0.72;
      stroke.color = Color.fromRGBO(203, 239, 255, alpha);
      canvas.drawCircle(Offset(bx, by), r, stroke);
      dot.color = Color.fromRGBO(255, 255, 255, alpha * 0.6);
      canvas.drawCircle(Offset(bx - r * 0.3, by - r * 0.3), r * 0.28, dot);
    }
  }

  void _paintSkinnedFluidTail(
    Canvas canvas,
    double w,
    double h,
    double t, {
    required bool speaking,
    required bool thinking,
    required double portraitW,
    required double portraitH,
    required double pivotX,
    required double baseBottomY,
    required double driftX,
    required double bobY,
  }) {
    final tailImg = assets.tail!;
    final moodAmp = speaking ? 1.32 : thinking ? 0.68 : 1.05;
    final moodSpd = speaking ? 1.28 : thinking ? 0.72 : 1.05;

    const n = _tailSlices;
    final totalLen = portraitW * 0.62;
    final stepLen = totalLen / n;
    final rootX = pivotX + portraitW * 0.01 + driftX * 0.45;
    final rootY = baseBottomY - portraitH * 0.30 + bobY * 0.75;

    final omega = t * moodSpd * 1.58;
    final xs = state._tailXs;
    final ys = state._tailYs;
    var cx = rootX;
    var cy = rootY;
    xs[0] = cx;
    ys[0] = cy;

    for (var i = 1; i <= n; i++) {
      final u = i / n;
      final bendU = u < 0.72 ? u : 0.72 + (u - 0.72) * 0.55;
      final baseCurve = 0.22 - 1.44 * math.pow(bendU, 1.18).toDouble();
      final primaryWave = math.sin(omega - u * 2.95) * (0.055 + 0.32 * math.pow(u, 1.42).toDouble()) * moodAmp;
      final harmonicWave = math.sin(omega * 0.56 - u * 1.75 + 0.9) * 0.08 * u * moodAmp;
      final impulseWave = state._flickEnergy * math.sin(u * 2.3 - 0.25) * 0.28;
      final lift = speaking ? 0.18 : 0.04;
      final ang = baseCurve - lift * (0.12 + 0.24 * u) + primaryWave + harmonicWave + impulseWave;
      cx += math.cos(ang) * stepLen;
      cy += math.sin(ang) * stepLen;
      xs[i] = cx;
      ys[i] = cy;
    }

    final tipIdx = math.max(1, n - 3);
    state._lastFlukeTip = Offset(xs[tipIdx], ys[tipIdx]);

    final srcW = tailImg.width.toDouble();
    final srcH = tailImg.height.toDouble();
    final sliceSrcW = srcW / n;
    final dstH = (portraitW / 674.0) * srcH * 0.50;

    // Tail texture is pre-graded once at load time: draw slices directly with zero saveLayer.
    final slicePaint = Paint()..filterQuality = FilterQuality.medium;
    for (var i = 0; i < n; i++) {
      final mx = (xs[i] + xs[i + 1]) * 0.5;
      final my = (ys[i] + ys[i + 1]) * 0.5;
      final dx = xs[i + 1] - xs[i];
      final dy = ys[i + 1] - ys[i];
      final segAng = math.atan2(dy, dx);
      final segLen = math.sqrt(dx * dx + dy * dy);
      final u = i / n;
      final flukeFlare = u > 0.68 ? 1.0 + math.sin(omega - u * 3.1) * 0.03 * moodAmp : 1.0;

      canvas.save();
      canvas.translate(mx, my);
      canvas.rotate(segAng);
      final srcRect = Rect.fromLTWH(
        i * sliceSrcW,
        0,
        math.min(srcW - i * sliceSrcW, sliceSrcW + 1.2),
        srcH,
      );
      final dstRect = Rect.fromLTWH(
        -segLen * 0.5 - 0.75,
        -dstH * 0.5 * flukeFlare,
        segLen + 1.6,
        dstH * flukeFlare,
      );
      canvas.drawImageRect(tailImg, srcRect, dstRect, slicePaint);
      canvas.restore();
    }
  }

  void _paintZiwuuCharacter(
    Canvas canvas,
    double t, {
    required double targetW,
    required double targetH,
    required double pivotX,
    required double baseBottomY,
    required double breath,
    required double bobY,
    required double floatX,
  }) {
    final ui.Image pImg;
    if (active && state._isBlinking && assets.blink != null) {
      pImg = assets.blink!;
    } else if (active && state._isMouthOpen && assets.speak != null) {
      pImg = assets.speak!;
    } else {
      pImg = assets.portrait!;
    }
    final tiltRad = active ? (math.sin(t * 0.72) * 0.011 + state._nodEnergy * 0.014) : 0.0;
    final scaleX = 1.0 + breath * 0.006;
    final scaleY = 1.0 + breath * 0.0095 - state._nodEnergy * 0.006;

    canvas.save();
    canvas.translate(pivotX, baseBottomY + bobY);
    canvas.rotate(tiltRad);
    canvas.scale(scaleX, scaleY);

    final charRect = Rect.fromLTWH(-targetW * 0.5, -targetH, targetW, targetH);
    final srcRect = Rect.fromLTWH(0, 0, pImg.width.toDouble(), pImg.height.toDouble());

    // Pre-graded ziwuu portrait drawn directly with zero per-frame saveLayer.
    canvas.drawImageRect(pImg, srcRect, charRect, Paint()..filterQuality = FilterQuality.medium);

    // Subtle underwater caustic light dapples drifting gently over hair & suit (no saveLayer).
    if (!compact) {
      for (var k = 0; k < 2; k++) {
        final cx = charRect.left + targetW * (0.32 + k * 0.34) + math.sin(t * (0.65 + k * 0.25) + k * 2.1) * (targetW * 0.06);
        final cy = charRect.top + targetH * (0.18 + k * 0.26) + math.cos(t * 0.5 + k) * (targetH * 0.025);
        final rad = targetW * (0.22 + k * 0.05);
        final cr = Rect.fromCircle(center: Offset(cx, cy), radius: rad);
        canvas.drawCircle(
          Offset(cx, cy),
          rad,
          Paint()
            ..blendMode = BlendMode.screen
            ..shader = const RadialGradient(
              colors: [
                Color(0x16AAF2FF),
                Color(0x0869D0FF),
                Color(0x0069D0FF),
              ],
              stops: [0.0, 0.5, 1.0],
            ).createShader(cr),
        );
      }
    }

    // Exact silhouette-hugging cyan underwater rim light
    final rimImg = assets.rim;
    if (rimImg != null) {
      final rimAlpha = (0.58 * (0.88 + 0.12 * math.sin(t * 1.6))).clamp(0.0, 1.0);
      final rimSrc = Rect.fromLTWH(0, 0, rimImg.width.toDouble(), rimImg.height.toDouble());
      canvas.drawImageRect(
        rimImg,
        rimSrc,
        charRect,
        Paint()
          ..blendMode = BlendMode.screen
          ..color = Color.fromRGBO(255, 255, 255, rimAlpha)
          ..filterQuality = FilterQuality.medium,
      );
    }

    canvas.restore(); // end character transform

    // Crisp vector anime tap reaction "!" cue floating beside head (soft radial halo, zero MaskFilter.blur)
    final cuePhase = (t - state._cueAt) / 0.84;
    if (active && cuePhase >= 0.0 && cuePhase <= 1.0) {
      final alpha = (cuePhase < 0.2
              ? cuePhase / 0.2
              : cuePhase > 0.6
              ? (1.0 - cuePhase) / 0.4
              : 1.0)
          .clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(
        pivotX - targetW * 0.30 + floatX * 0.5,
        baseBottomY - targetH * 0.78 - cuePhase * 16.0,
      );
      canvas.rotate(-0.20);
      final haloRect = Rect.fromCircle(center: const Offset(0, -6), radius: 18);
      canvas.drawCircle(
        const Offset(0, -6),
        18,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF38BDF8).withValues(alpha: alpha * 0.48),
              const Color(0xFF38BDF8).withValues(alpha: 0.0),
            ],
          ).createShader(haloRect),
      );
      final fill = Paint()..color = const Color(0xFFE6F7FF).withValues(alpha: alpha);
      final stem = Path()
        ..moveTo(-3.4, -18)
        ..lineTo(3.4, -18)
        ..lineTo(2.0, -2)
        ..lineTo(-2.0, -2)
        ..close();
      canvas.drawPath(stem, fill);
      canvas.drawCircle(const Offset(0, 5.5), 2.8, fill);
      canvas.restore();
    }
  }

  void _paintForegroundLayer(Canvas canvas, double w, double h, double t) {
    // Trail bubbles drifting upward off the whale tail fluke tip
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fill = Paint()..style = PaintingStyle.fill;
    for (final b in state._trailBubbles) {
      final a = (b.life.clamp(0.0, 1.0)) * 0.72;
      stroke.color = Color.fromRGBO(212, 243, 255, a);
      canvas.drawCircle(Offset(b.x, b.y), b.r, stroke);
      fill.color = Color.fromRGBO(255, 255, 255, a * 0.68);
      canvas.drawCircle(Offset(b.x - b.r * 0.32, b.y - b.r * 0.32), b.r * 0.28, fill);
    }

    // 8 soft-focus luminous foreground bokeh droplets
    for (var i = 0; i < 8; i++) {
      final u = ((i * 131 + 30) % 720) / 720.0;
      final speed = 0.008 + (i % 3) * 0.003;
      var v = (((i * 173 + 80) % 1280) / 1280.0 - t * speed) % 1.0;
      if (v < 0) v += 1.0;
      final px = u * w + math.sin(t * 0.75 + i * 1.7) * 14.0;
      final py = v * h;
      final r = 7.0 + (i % 4) * 4.5;
      final a = 0.068 + (i % 3) * 0.032;
      final rect = Rect.fromCircle(center: Offset(px, py), radius: r);
      canvas.drawCircle(
        Offset(px, py),
        r,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = RadialGradient(
            colors: [
              Color.fromRGBO(215, 248, 255, a * 1.45),
              Color.fromRGBO(128, 218, 255, a * 0.55),
              const Color(0x0080DAFF),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(rect),
      );
    }

    // Subtle diagonal midnight ocean atmospheric haze
    final full = Offset.zero & Size(w, h);
    canvas.drawRect(
      full,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x0E5AAAFF), Color(0x05194EA0), Color(0x00000000)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(full),
    );
  }

  @override
  bool shouldRepaint(_DTeacherCinemaPainter oldDelegate) =>
      oldDelegate.assets != assets ||
      oldDelegate.bottomInset != bottomInset ||
      oldDelegate.compact != compact ||
      oldDelegate.active != active ||
      oldDelegate.mood != mood;
}

class _StaticFallbackBackdrop extends StatelessWidget {
  const _StaticFallbackBackdrop({required this.bottomInset, required this.compact});

  final double bottomInset;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 844.0;
        final bottomLift = compact ? 0.0 : math.max(0.0, bottomInset - 36.0);
        final usableH = math.max(120.0, h - bottomInset - (compact ? 4.0 : 54.0));
        const aspect = 680.0 / 886.0;
        final targetW = compact ? w * 0.94 : math.min(w * 0.94, math.min(440.0, usableH * aspect * 0.96));
        final targetH = targetW / aspect;
        final portraitLeft = (w - targetW) * 0.5 - (compact ? 0.0 : w * 0.03);
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/companion/deepsea-midnight-bg.webp',
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF061529)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x88040E22), Color(0xA6051026), Color(0xD6030A18)],
                    stops: [0.0, 0.55, 1.0],
                  ),
                ),
              ),
              Positioned(
                left: portraitLeft,
                bottom: bottomLift,
                width: targetW,
                height: targetH,
                child: Image.asset(
                  'assets/companion/d-teacher-portrait-cutout.png',
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
