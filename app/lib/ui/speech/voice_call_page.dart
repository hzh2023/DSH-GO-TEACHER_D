// 语音通话: one page over the conversation, lit like Siri but quieter: a
// sphere of clear glass with soft colour drifting inside, the same colour
// running faintly round the screen's edge, all of it made from the theme's
// colour and following its light or dark (call/call_visuals.dart). Behind it a dark field, the person's own picture,
// or 伙伴小屋's character mouthing the reply (call/call_backdrop.dart). What was
// heard and what she says arrive underneath; mute, hang up and loudspeaker sit
// at the bottom; an approval or question the conversation waits on comes up
// above them and is answered right here.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../companion/companion_call.dart';
import '../../companion/companion_state.dart' show companionSessionsProvider;
import '../../companion/companion_voice.dart';
import '../../companion/companion_voice_source.dart';
import '../../l10n/l10n.dart';
import '../../performance/performance_state.dart';
import '../../state/android_features.dart' show operatingSystemProvider;
import '../../speech/call/chat_call.dart';
import '../../speech/call/thinking_cue.dart';
import '../../speech/call/voice_call.dart';
import '../../speech/deepseek_speech.dart';
import '../../speech/read_aloud.dart';
import '../../speech/speech_audio.dart';
import '../../speech/speech_out.dart';
import '../../speech/speech_settings.dart';
import '../../speech/voice_cloud.dart';
import '../../state/account_state.dart';
import '../../state/app_notes.dart';
import '../../state/notify_state.dart';
import '../../state/voice_settings.dart';
import '../../state/voice_state.dart';
import '../chat/voice/voice_bridge.dart';
import '../companion/companion_ask.dart';
import '../companion/companion_stage.dart';
import '../companion/d_teacher_midnight_backdrop.dart' show DTeacherMood;
import '../fx/voice_ring/voice_ring.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import '../../state/streaming_asr_state.dart';
import '../../state/streaming_pcm_state.dart';
import '../../usage/usage_stats.dart';
import '../../voice/live_words.dart';
import '../../voice/live_words_model.dart';
import '../../voice/streaming_pcm.dart';
import 'call/call_backdrop.dart';
import 'call/call_parts.dart';
import 'call/call_transcript.dart';
import 'call/call_visuals.dart';
import 'speech_ui.dart';

/// Opens a call with the main chat's conversation. [session] gives its id,
/// creating it for a new chat; [title] heads the page.
Future<void> openChatCall(
  BuildContext context, {
  required String title,
  required Future<String?> Function() session,
  bool classicDeepSeek = true,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await openVoiceCall(
    context,
    title: title,
    conversation: ChatCallConversation(container, session),
    classicDeepSeek: classicDeepSeek,
  );
}

/// Opens a call with [conversation]; [backdrop], when given, is the picture
/// behind it whatever the call settings say (her room's call shows her).
Future<void> openVoiceCall(
  BuildContext context, {
  required String title,
  required CallConversation conversation,
  CallBackdrop? backdrop,
  bool classicDeepSeek = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  container.read(readAloudProvider.notifier).stop();
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      fullscreenDialog: true,
      transitionDuration: AppMotion.of(context, const Duration(milliseconds: 520)),
      reverseTransitionDuration: AppMotion.of(context, AppMotion.collapse),
      pageBuilder: (_, _, _) => VoiceCallPage(
        title: title,
        conversation: conversation,
        backdrop: backdrop,
        classicDeepSeek: classicDeepSeek,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curve = CurvedAnimation(parent: animation, curve: AppMotion.enter, reverseCurve: AppMotion.exit);
        // Opening: the page rises out of the dark.
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(curve), child: child),
        );
      },
    ),
  );
  // Off the call: its conversation is no longer the one being heard (ChatCallConversation set it).
  container.read(callChatProvider.notifier).set(null);
}

class VoiceCallPage extends ConsumerStatefulWidget {
  const VoiceCallPage({
    super.key,
    required this.title,
    required this.conversation,
    this.backdrop,
    this.classicDeepSeek = false,
  });

  final String title;
  final CallConversation conversation;

  /// The picture behind the call instead of the one in the call settings.
  final CallBackdrop? backdrop;

  /// Renders the official DeepSeek white pearl-orb voice call screen (ds原始页面 screenshot 2).
  final bool classicDeepSeek;

  @override
  ConsumerState<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends ConsumerState<VoiceCallPage> with WidgetsBindingObserver, TickerProviderStateMixin {
  late final VoiceCallController _call;
  final _scene = CallScene();
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  Timer? _leave;
  DateTime? _since;
  CallPhase _shown = CallPhase.starting;
  void Function(UsageOutcome, {UsageOperation? actual})? _callConnect;
  void Function(UsageOutcome, {UsageOperation? actual})? _callSession;

  // Her, when she is the backdrop.
  final _stage = CompanionStageController();
  bool _stageReady = false;
  bool _stageFailed = false;
  String? _imageChecked;
  bool _imageExists = false;
  double _mouthAt = 0;
  bool _mouthOpen = false;

  /// A finger on the light: it gives a little.
  bool _pressed = false;

  /// The system asks for less motion (read each build): the light holds still
  /// and the page comes in without its staggered rise.
  bool _still = false;

  /// What [build] shows of the call. Not the audio levels: the light reads those
  /// itself each frame, so they alone (some 25 updates a second) leave the page as it is.
  Object _shows() => (
    _call.phase,
    _call.ended,
    _call.muted,
    _call.speaker,
    _call.heard,
    _call.caption,
    _call.error,
    _call.turns.isEmpty,
    _call.ended == CallEnd.noRecognizer && ref.read(accountProvider).signedIn,
    switch (widget.conversation) {
      final ChatCallConversation chat => chat.sessionId,
      final CompanionCallConversation room => room.sessionId,
      _ => null,
    },
  );

  /// [_shows] as of the last build.
  Object? _built;

  // HarmonyOS keeps its call playback independent of the room-only player.
  bool get _usesRoomVoice =>
      widget.conversation is CompanionCallConversation && ref.read(operatingSystemProvider) != 'ohos';

  ProviderListenable<CompanionVoiceSettings?> get _voiceSettings =>
      _usesRoomVoice ? companionEffectiveVoiceProvider : speechVoiceSettingsProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final callSettings = ref.read(callSettingsProvider.notifier);
    final voices = ref.read(speechVoiceSettingsProvider.notifier);
    // The chosen voice, as soon as the settings have been read (the first reply comes later).
    _voice = ref.read(_voiceSettings) ?? voices.defaults;
    final speaker = ref.read(speechSpeakerProvider);
    final audio = ref.read(speechAudioProvider);
    final deepseek = ref.read(deepSeekSpeechProvider);
    final bridge = ref.read(voiceBridgeProvider);
    _call = VoiceCallController(
      audio: audio,
      conversation: widget.conversation,
      verbatimInput: switch (widget.conversation) {
        final CompanionCallConversation room => room.fullMode,
        _ => null,
      },
      recognizer: () async {
        // The phone's own voice warms up while the call starts, not when changed mid-reply.
        await _settleVoice(warm: _call.phase == CallPhase.starting);
        if (!mounted) return null;
        return ref.read(callRecognizerProvider)();
      },
      voice: () => speechOutFor(
        _voice,
        deepseek: deepseek,
        audio: audio,
        speaker: speaker,
        call: true,
        levels: true,
        gap: ref.read(deepSeekSpeechGapProvider),
      ),
      // The saved ones, not the defaults shown while they load (a first call after launch).
      choices: () async {
        final saved = await callSettings.ready();
        return (
          bargeIn: saved.bargeIn,
          speaker: saved.speaker,
          spokenHint: saved.spoken ? appNote(appL10n.speechCallHint) : null,
          pause: saved.pause,
        );
      },
      permission: () async => await bridge.requestPermission() == VoicePermission.granted,
      cutNote: (heard) => appNote(heard.isEmpty ? appL10n.speechCallCutEarly : appL10n.speechCallCutNote(heard)),
      thinkingCue: () async {
        // Asked again after the settings: her voice may have begun meanwhile.
        if ((await callSettings.ready()).cue && _call.cueStill) await playThinkingCue(audio);
      },
    )..addListener(_changed);
    // Changed in 通话设置 (or anywhere) during the call: from the next sentence on.
    ref.listenManual(_voiceSettings, (_, _) => unawaited(_settleVoice()));
    ref.listenManual(deepSeekSpeechCredentialsProvider, (_, _) => unawaited(_settleVoice()));
    ref.listenManual(voiceSettingsProvider, (_, _) => unawaited(_call.refreshRecognizer()));
    ref.listenManual(cloudAsrProvider, (_, _) => unawaited(_call.refreshRecognizer()));
    ref.listenManual(callSettingsProvider.select((s) => s.pause), (_, pause) => _call.setPause(pause));
    HapticFeedback.mediumImpact();
    _enter.forward();
    unawaited(_start());
  }

  /// Live captions, once the call listens, when the streaming model is on the phone.
  LiveWords? _live;

  /// Her voice for the next reply.
  late CompanionVoiceSettings _voice;

  /// [_voice] from the settings: DeepSeek's with nobody to pay for it here
  /// becomes the phone's own; the phone's own warms up.
  Future<void> _settleVoice({bool warm = false}) async {
    final mine = ++_settling;
    final shared = await ref.read(speechVoiceSettingsProvider.notifier).ready();
    if (!mounted) return;
    if (_usesRoomVoice) await ref.read(companionVoiceSettingsProvider.notifier).ready();
    if (!mounted || mine != _settling) return;
    var next = _usesRoomVoice ? ref.read(companionEffectiveVoiceProvider) ?? shared : shared;
    if (next.source == CompanionVoiceSource.deepseek) {
      final speech = await ref.read(deepSeekSpeechProvider)();
      if (speech == null) {
        next = next.copyWith(source: CompanionVoiceSource.system);
      } else {
        speech.close();
      }
    }
    // A later choice has the last word, whichever answer comes back first.
    if (!mounted || mine != _settling) return;
    // Setting the speaker up would cut a reply it is reading: that only as the
    // call starts; a change later only starts the phone's engine, and takes
    // effect with the next reply.
    if (next.source != CompanionVoiceSource.deepseek) {
      final speaker = ref.read(speechSpeakerProvider);
      unawaited(warm ? speaker.ready(next) : speaker.warmPhone());
    }
    _voice = next;
  }

  int _settling = 0;

  Future<void> _start() async {
    final pcm = ref.read(streamingPcmCaptureProvider);
    final asr = ref.read(streamingAsrProvider);
    final found = liveWordsModel(ref);
    _callConnect = ref.read(usageStatsProvider.notifier).beginOperation(UsageOperation.callConnect);
    await _call.start();
    try {
      final chosen = await found;
      if (chosen == null || !mounted || _call.phase == CallPhase.ended) return;
      final live = _live = LiveWords(
        pcm,
        asr,
        chosen.model,
        StreamingPcmSource.call,
        _call.live,
        trial: chosen.trial,
        // Captions that stop mid-call leave the call itself going.
        onFailure: (_) => _live = null,
      );
      await live.start();
    } on Object {
      // Without live captions the call goes on as before.
      _live = null;
    }
  }

  void _changed() {
    if (!mounted) return;
    final phase = _call.phase;
    // Listening only proves the microphone opened. A received assistant
    // reply proves the call's conversation path actually worked.
    if (_callConnect != null && phase == CallPhase.speaking) {
      _callConnect?.call(UsageOutcome.ready);
      _callConnect = null;
      _callSession = ref.read(usageStatsProvider.notifier).beginOperation(UsageOperation.callSession);
    }
    if (phase == CallPhase.ended) {
      final why = _call.ended;
      _callConnect?.call(switch (why) {
        CallEnd.permission || CallEnd.microphone || CallEnd.noRecognizer || CallEnd.failed => UsageOutcome.failed,
        _ => UsageOutcome.unknown,
      });
      _callConnect = null;
      _callSession?.call(why == CallEnd.failed ? UsageOutcome.failed : UsageOutcome.ready);
      _callSession = null;
      // The captions' recognizer (its models) goes with the call, not with the
      // page: in the background the page only leaves once the app is back.
      final live = _live;
      _live = null;
      unawaited(live?.stop());
    }
    if (phase != _shown) {
      _arrived(phase);
      _shown = phase;
    }
    if (phase == CallPhase.ended && _leave == null) {
      // Hung up: the light sinks away first. Ended for a reason: the reason stays a moment.
      _leave = Timer(
        _call.ended == CallEnd.hungUp ? const Duration(milliseconds: 380) : const Duration(milliseconds: 2600),
        () {
          if (!mounted) return;
          // The call page itself, not a sheet open over it (字幕, 背景).
          final route = ModalRoute.of(context);
          // Already left (Back just before this): nothing of anyone else's is closed.
          if (route == null || !route.isActive) return;
          final navigator = Navigator.of(context);
          if (!route.isCurrent) navigator.popUntil((r) => r == route);
          unawaited(navigator.maybePop());
        },
      );
    }
    if (_shows() != _built) setState(() {});
  }

  /// A new phase: a touch under the finger, and her mood when she is there.
  void _arrived(CallPhase phase) {
    switch (phase) {
      case CallPhase.listening when _since == null:
        _since = DateTime.now();
        HapticFeedback.lightImpact();
        // Anonymous usage statistics: a call got through (the microphone is on).
        ref.read(usageStatsProvider.notifier).count(UsageCount.call);
      case CallPhase.hearing:
        HapticFeedback.selectionClick();
      case CallPhase.speaking:
        HapticFeedback.lightImpact();
      case CallPhase.ended:
        HapticFeedback.mediumImpact();
      default:
        break;
    }
    if (_stageReady) {
      _stage.command('mood', {
        'mood': switch (phase) {
          CallPhase.thinking || CallPhase.starting => 'thinking',
          CallPhase.speaking => 'speaking',
          CallPhase.ended => 'idle',
          _ => 'listening',
        },
      });
      if (phase != CallPhase.speaking) _stage.command('quiet');
    }
  }

  void _tick(double seconds) {
    _scene.tick(
      seconds,
      phase: _call.phase,
      mic: _call.micLevel,
      voice: _call.voiceLevel,
      isMuted: _call.muted,
      still: _still,
    );
    // Her mouth follows the voice, twenty times a second at most.
    if (_stageReady && seconds - _mouthAt > 0.05) {
      final speaking = _call.phase == CallPhase.speaking;
      final open = speaking ? (_scene.level * 1.3).clamp(0.0, 1.0) : 0.0;
      if (speaking || _mouthOpen) {
        _stage.command('mouth', {'value': open});
        _mouthOpen = open > 0;
        _mouthAt = seconds;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _call.backgrounded();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_live?.stop());
    _leave?.cancel();
    _enter.dispose();
    _callConnect?.call(UsageOutcome.unknown);
    _callSession?.call(UsageOutcome.unknown);
    _call
      ..removeListener(_changed)
      ..dispose();
    _scene.dispose();
    super.dispose();
  }

  void _hangUp() {
    HapticFeedback.heavyImpact();
    _call.hangUp();
  }

  (String, bool) _status(L10n l10n) {
    if (_call.phase == CallPhase.ended) {
      return (
        switch (_call.ended) {
          CallEnd.permission => l10n.speechCallEndPermission,
          CallEnd.microphone => l10n.speechCallEndMicrophone,
          CallEnd.noRecognizer =>
            wordsForIos
                ? (ref.read(accountProvider).signedIn
                      ? l10n.iosSpeechCallEndNoRecognizerSignedIn
                      : l10n.iosSpeechCallEndNoRecognizer)
                : (ref.read(accountProvider).signedIn
                      ? l10n.speechCallEndNoRecognizerSignedIn
                      : l10n.speechCallEndNoRecognizer),
          CallEnd.background => l10n.speechCallEndBackground,
          CallEnd.failed => l10n.speechCallEndFailed,
          CallEnd.hungUp || null => l10n.speechCallEnded,
        },
        false,
      );
    }
    if (_call.muted && _call.phase != CallPhase.speaking && _call.phase != CallPhase.thinking) {
      return (l10n.speechCallMuted, false);
    }
    return switch (_call.phase) {
      CallPhase.starting => (l10n.speechCallStarting, true),
      CallPhase.listening => (l10n.speechCallListening, true),
      CallPhase.hearing => (l10n.speechCallHearing, false),
      CallPhase.thinking => (l10n.speechCallThinking, true),
      CallPhase.speaking => (l10n.speechCallSpeaking, false),
      CallPhase.ended => (l10n.speechCallEnded, false),
    };
  }

  /// The light in the middle: Libraries.dev's voice ring (its ribbon or its single line),
  /// listening to the person, speaking with her voice, turning while it thinks; or the glass orb.
  Widget _light(CallVisual visual, CallPalette palette, bool dark, double size) {
    if (visual == CallVisual.glass) {
      return CallLight(key: const ValueKey('glass'), scene: _scene, palette: palette, size: size);
    }
    final phase = _call.phase;
    return VoiceRing(
      key: ValueKey(visual),
      type: visual == CallVisual.mono ? VoiceRingType.mono : VoiceRingType.ring,
      state: switch (phase) {
        CallPhase.starting || CallPhase.thinking => VoiceRingState.processing,
        CallPhase.listening || CallPhase.hearing => VoiceRingState.listening,
        CallPhase.speaking => VoiceRingState.speaking,
        CallPhase.ended => VoiceRingState.idle,
      },
      size: size * 0.82,
      theme: dark ? VoiceRingTheme.dark : VoiceRingTheme.light,
      paused: phase == CallPhase.ended,
      level: () => switch (_call.phase) {
        CallPhase.hearing when !_call.muted => VoiceRingLevel.mic(_call.micLevel),
        CallPhase.speaking => VoiceRingLevel.playback(_call.voiceLevel),
        _ => 0,
      },
    );
  }

  /// [child] coming in with the page: a fade and a short rise, starting at [from] (0–1).
  Widget _rise(double from, Widget child, {double distance = 18}) {
    if (_still) return child;
    final curve = _enter.drive(CurveTween(curve: Interval(from, math.min(1, from + 0.5), curve: Curves.easeOutCubic)));
    return AnimatedBuilder(
      animation: curve,
      builder: (context, child) => Opacity(
        opacity: curve.value,
        child: Transform.translate(offset: Offset(0, (1 - curve.value) * distance), child: child),
      ),
      child: child,
    );
  }

  /// The light, which gives a little under the finger; tapped while she speaks, she skips ahead.
  Widget _lightKey(L10n l10n, String status, CallVisual visual, CallPalette palette, bool dark, double size) {
    return Semantics(
      button: _call.phase == CallPhase.speaking,
      label: status,
      hint: _call.phase == CallPhase.speaking ? l10n.speechCallSkipHint : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _call.phase == CallPhase.speaking
            ? () {
                HapticFeedback.lightImpact();
                _call.skip();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? 0.93 : 1,
          duration: AppMotion.of(context, _pressed ? AppMotion.press : const Duration(milliseconds: 420)),
          curve: _pressed ? Curves.easeOut : Curves.elasticOut,
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.slow),
            child: _light(visual, palette, dark, size),
          ),
        ),
      ),
    );
  }

  /// [child] growing and shrinking smoothly as its words come and go (at once with less motion).
  Widget _grow(Widget child) => _still
      ? child
      : AnimatedSize(
          duration: AppMotion.of(context, AppMotion.emphasized),
          curve: AppMotion.std,
          alignment: Alignment.bottomCenter,
          child: child,
        );

  /// Shows inline text captions in Classic DeepSeek call mode when `文` is tapped.
  bool _classicCaptionsVisible = false;

  void _openTranscript() {
    HapticFeedback.selectionClick();
    unawaited(showCallTranscript(context, _call));
  }

  DTeacherMood get _teacherMood => switch (_call.phase) {
    CallPhase.speaking => DTeacherMood.speaking,
    CallPhase.thinking || CallPhase.starting => DTeacherMood.thinking,
    CallPhase.ended => DTeacherMood.idle,
    _ => DTeacherMood.listening,
  };

  (String, bool) _classicStatus(L10n l10n) {
    if (_call.phase == CallPhase.ended) return _status(l10n);
    if (_call.muted && _call.phase != CallPhase.speaking && _call.phase != CallPhase.thinking) {
      return ('已静音', false);
    }
    return switch (_call.phase) {
      CallPhase.starting => ('正在连接', true),
      CallPhase.listening => ('正在聆听', true),
      CallPhase.hearing => ('正在聆听', true),
      CallPhase.thinking => ('正在思考', true),
      CallPhase.speaking => ('正在回答', false),
      CallPhase.ended => (l10n.speechCallEnded, false),
    };
  }

  Widget _buildClassicCallPage(
    BuildContext context, {
    required L10n l10n,
    required ThemeData theme,
    required bool ended,
    required String heard,
    required String reply,
    required Object? failing,
    required String? sessionId,
    required CallPalette palette,
  }) {
    final dark = theme.brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF16181D) : const Color(0xFFFAFAFB);
    final fg = dark ? const Color(0xFFF3F4F6) : const Color(0xFF111827);
    final muted = dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final disclaimerColor = dark ? const Color(0xFF6B7280) : const Color(0xFFD1D5DB);
    final (statusText, showDots) = _classicStatus(l10n);
    final width = MediaQuery.sizeOf(context).width;
    final orbSize = math.min(280.0, width * 0.72);
    final showCaptions = _classicCaptionsVisible || heard.isNotEmpty || reply.isNotEmpty || failing != null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: CallInk(
        dark: dark,
        child: Scaffold(
          backgroundColor: bg,
          body: CallClock(
            onTick: _tick,
            child: SafeArea(
              child: Column(
                children: [
                  // Top Bar: Left title + 通话中 mm:ss, Right tune settings icon
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 16, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                key: const ValueKey('call-title'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 3),
                              _ClassicCallSubtitleTimer(
                                since: _since,
                                live: !ended && _since != null,
                                color: muted,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('call-backdrop'),
                          tooltip: l10n.speechCallSettings,
                          onPressed: ended
                              ? null
                              : () => unawaited(
                                  showCallBackdropSheet(
                                    context,
                                    inCall: true,
                                    roomVoice: _usesRoomVoice,
                                    beforeVoice: _call.skip,
                                  ),
                                ),
                          icon: Icon(Icons.tune_rounded, size: 24, color: fg.withValues(alpha: ended ? 0.35 : 0.85)),
                        ),
                      ],
                    ),
                  ),

                  // Center translucent pearl frosted glass orb
                  Expanded(
                    child: Center(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) => setState(() => _pressed = true),
                        onTapUp: (_) => setState(() => _pressed = false),
                        onTapCancel: () => setState(() => _pressed = false),
                        onTap: _call.phase == CallPhase.speaking
                            ? () {
                                HapticFeedback.lightImpact();
                                _call.skip();
                              }
                            : null,
                        child: AnimatedScale(
                          scale: _pressed ? 0.94 : 1.0,
                          duration: AppMotion.of(context, _pressed ? AppMotion.press : const Duration(milliseconds: 420)),
                          curve: _pressed ? Curves.easeOut : Curves.elasticOut,
                          child: CallLight(
                            key: const ValueKey('classic-pearl-orb'),
                            scene: _scene,
                            palette: palette,
                            size: orbSize,
                            classicPearl: true,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Status indicator: `• • •  正在聆听`
                  _ClassicCallStatusRow(
                    text: statusText,
                    dots: showDots,
                    color: ended && _call.ended != CallEnd.hungUp ? const Color(0xFFEF4444) : muted,
                  ),

                  const SizedBox(height: 16),

                  // Live captions (always accessible via `文` button or tapping)
                  if (showCaptions)
                    GestureDetector(
                      key: const ValueKey('call-captions'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _call.turns.isEmpty ? null : _openTranscript,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (heard.isNotEmpty) HeardLine(text: heard, speaking: _call.phase == CallPhase.hearing),
                              if (heard.isNotEmpty && (reply.isNotEmpty || failing != null)) const SizedBox(height: 10),
                              if (failing != null)
                                Text(
                                  speechErrorText(l10n, failing, listening: true),
                                  key: const ValueKey('call-error'),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: const Color(0xFFEF4444)),
                                )
                              else if (reply.isNotEmpty)
                                RevealText(
                                  key: const ValueKey('call-reply'),
                                  text: reply,
                                  done: _call.phase != CallPhase.speaking,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: fg.withValues(alpha: 0.90),
                                    height: 1.55,
                                    fontSize: 16.5,
                                  ),
                                )
                              else if (_classicCaptionsVisible)
                                Text(
                                  '文字字幕已开启，说话后将实时显示',
                                  key: const ValueKey('call-caption-placeholder'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13.5, color: muted.withValues(alpha: 0.78)),
                                ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 44),

                  if (sessionId != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: CompanionAsk(sessionId: sessionId),
                    ),

                  const SizedBox(height: 36),

                  // Bottom 3 floating white circular cards: Mic | Red Hangup | 文
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _ClassicCallCircleButton(
                          key: const ValueKey('call-mute'),
                          label: _call.muted ? l10n.speechCallUnmute : l10n.speechCallMute,
                          active: _call.muted,
                          onTap: ended ? null : () => _call.setMuted(!_call.muted),
                          child: Icon(
                            _call.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                            size: 27,
                            color: _call.muted ? const Color(0xFFEF4444) : fg.withValues(alpha: 0.85),
                          ),
                        ),
                        _ClassicCallCircleButton(
                          key: const ValueKey('call-hang-up'),
                          label: l10n.speechCallHangUp,
                          onTap: ended ? null : _hangUp,
                          child: const Icon(
                            Icons.call_end_rounded,
                            size: 29,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                        _ClassicCallCircleButton(
                          key: const ValueKey('call-transcript'),
                          label: l10n.speechCallTranscriptHint,
                          active: _classicCaptionsVisible,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (_call.turns.isNotEmpty && _classicCaptionsVisible) {
                              _openTranscript();
                            } else {
                              setState(() => _classicCaptionsVisible = !_classicCaptionsVisible);
                            }
                          },
                          child: Text(
                            '文',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: _classicCaptionsVisible
                                  ? const Color(0xFF2B62F6)
                                  : fg.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),
                  Text(
                    '回答由 AI 生成，仅供参考',
                    style: TextStyle(fontSize: 11.5, color: disclaimerColor),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _built = _shows();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    _still = AppMotion.reduced(context);
    final settings = ref.watch(callSettingsProvider);
    final performance = ref.watch(performanceDefaultsProvider);
    final blur = performance.blur;
    // The keys sit over a field that moves every frame, so their frosting is redone every
    // frame too: more than HarmonyOS's renderer, or the light mode, can spare.
    final keyBlur = blur && !performance.lightweight && ref.watch(operatingSystemProvider) != 'ohos';
    final ended = _call.phase == CallPhase.ended;
    // Looked up once per picture, not on each of the 25 level updates a second.
    if (settings.image != _imageChecked) {
      _imageChecked = settings.image;
      _imageExists = settings.image.isNotEmpty && File(settings.image).existsSync();
    }
    final backdrop = widget.backdrop ?? settings.backdrop;
    final image = backdrop == CallBackdrop.image && _imageExists ? settings.image : null;
    final her = backdrop == CallBackdrop.companion && !_stageFailed;
    final (status, dots) = _status(l10n);
    final error = _call.error;
    if (widget.conversation is CompanionCallConversation) ref.watch(companionSessionsProvider);
    final sessionId = switch (widget.conversation) {
      final ChatCallConversation chat => chat.sessionId,
      final CompanionCallConversation room => room.sessionId,
      _ => null,
    };
    final width = MediaQuery.sizeOf(context).width;
    final lightSize = math.min(340.0, width * 0.86);
    final hearing = _call.phase == CallPhase.hearing;
    final heard = ended ? '' : _call.heard;
    // While the person speaks, her last words step aside for theirs.
    final reply = hearing ? '' : speakable(_call.caption).replaceAll('\n', ' ');
    final failing = ended ? null : error;
    // Light or dark as the theme is; a picture or her behind always reads as dark.
    final dark = theme.brightness == Brightness.dark || image != null || her;
    final palette = CallPalette.of(theme.colorScheme, light: !dark);

    if (widget.classicDeepSeek && !her && image == null) {
      return _buildClassicCallPage(
        context,
        l10n: l10n,
        theme: theme,
        ended: ended,
        heard: heard,
        reply: reply,
        failing: failing,
        sessionId: sessionId,
        palette: palette,
      );
    }

    final ink = CallInk(dark: dark, child: const SizedBox());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: CallInk(
        dark: dark,
        child: Scaffold(
          backgroundColor: palette.field,
          body: CallClock(
            onTick: _tick,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CallField(scene: _scene, palette: palette, center: her ? 0.66 : 0.4),
                // A new backdrop fades in over the old one.
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.slow),
                  switchInCurve: AppMotion.enter,
                  switchOutCurve: AppMotion.exit,
                  child: switch ((image, her)) {
                    (final path?, _) => ImageBackdrop(key: ValueKey(path), path: path, blur: blur),
                    (_, true) => CompanionBackdrop(
                      key: const ValueKey('her'),
                      controller: _stage,
                      mood: _teacherMood,
                      onReady: () {
                        if (!mounted) return;
                        setState(() => _stageReady = true);
                        _arrived(_call.phase);
                      },
                      onFailed: () {
                        if (mounted) {
                          setState(() {
                            _stageFailed = true;
                            _stageReady = false;
                          });
                        }
                      },
                    ),
                    _ => const SizedBox.expand(key: ValueKey('sea')),
                  },
                ),
                // The screen's edge glows only with the glass orb; the ring is light enough on its own.
                if (settings.visual == CallVisual.glass) CallEdgeGlow(scene: _scene, palette: palette),
                if (her)
                  // Her feet fade into the water so the words below stay readable.
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00030712), Color(0x00030712), Color(0xD9030712), Color(0xF2030712)],
                          stops: [0, 0.46, 0.7, 1],
                        ),
                      ),
                    ),
                  ),
                SafeArea(
                  child: Column(
                    children: [
                      _rise(
                        0.05,
                        _TopBar(
                          title: widget.title,
                          since: _since,
                          live: !ended && _since != null,
                          blur: keyBlur,
                          onTranscript: _openTranscript,
                          onBackdrop: ended
                              ? null
                              // Trying voices out plays on her speaker: she stops this reply first.
                              : () => unawaited(
                                showCallBackdropSheet(
                                  context,
                                  inCall: true,
                                  roomVoice: _usesRoomVoice,
                                  beforeVoice: _call.skip,
                                ),
                              ),
                        ),
                        distance: -14,
                      ),
                      Expanded(
                        child: her
                            ? const SizedBox.expand()
                            : LayoutBuilder(
                                // The words below take the room they need; the light gives way (to 56 % at least).
                                builder: (context, box) => Center(
                                  child: Transform.scale(
                                    scale: (box.maxHeight / (lightSize * 1.04)).clamp(0.56, 1.0),
                                    child: OverflowBox(
                                      maxWidth: lightSize,
                                      maxHeight: lightSize,
                                      child: _lightKey(l10n, status, settings.visual, palette, dark, lightSize),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      _rise(
                        0.3,
                        CallStatus(
                          text: status,
                          dots: dots,
                          color: ended && _call.ended != CallEnd.hungUp ? ink.warn : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      // What is being said, as much of it as fits; a tap opens all of it.
                      Semantics(
                        button: _call.turns.isNotEmpty,
                        hint: _call.turns.isNotEmpty ? l10n.speechCallTranscriptHint : null,
                        child: GestureDetector(
                          key: const ValueKey('call-captions'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _call.turns.isEmpty ? null : _openTranscript,
                          child: _grow(
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 560),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    HeardLine(text: heard, speaking: hearing),
                                    if (heard.isNotEmpty && (reply.isNotEmpty || failing != null))
                                      const SizedBox(height: 12),
                                    if (failing != null)
                                      Text(
                                        speechErrorText(l10n, failing, listening: true),
                                        key: const ValueKey('call-error'),
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodyMedium?.copyWith(color: ink.warn),
                                      )
                                    else
                                      RevealText(
                                        key: const ValueKey('call-reply'),
                                        text: reply,
                                        done: _call.phase != CallPhase.speaking,
                                        style: theme.textTheme.bodyLarge?.copyWith(
                                          color: ink.fg.withValues(alpha: 0.94),
                                          height: 1.6,
                                          fontSize: 18,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (sessionId != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: CompanionAsk(sessionId: sessionId),
                        ),
                      const SizedBox(height: 26),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _rise(
                            0.4,
                            CallKey(
                              key: const ValueKey('call-mute'),
                              icon: _call.muted ? AppIcons.micMuted : AppIcons.voice,
                              label: _call.muted ? l10n.speechCallUnmute : l10n.speechCallMute,
                              on: _call.muted,
                              blur: keyBlur,
                              onTap: ended ? null : () => _call.setMuted(!_call.muted),
                            ),
                            distance: 28,
                          ),
                          _rise(
                            0.48,
                            HangUpKey(
                              key: const ValueKey('call-hang-up'),
                              icon: AppIcons.hangUp,
                              label: l10n.speechCallHangUp,
                              onTap: ended ? null : _hangUp,
                            ),
                            distance: 34,
                          ),
                          _rise(
                            0.56,
                            CallKey(
                              key: const ValueKey('call-speaker'),
                              icon: _call.speaker ? AppIcons.readAloud : AppIcons.earpiece,
                              label: _call.speaker ? l10n.speechCallSpeakerOn : l10n.speechCallEarpiece,
                              on: _call.speaker,
                              blur: keyBlur,
                              onTap: ended ? null : () => unawaited(_call.setSpeaker(!_call.speaker)),
                            ),
                            distance: 28,
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The top bar: the clock and the conversation's name in one frosted capsule,
/// between two frosted round keys, 字幕 and 背景, all three the same height.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.since,
    required this.live,
    required this.blur,
    required this.onTranscript,
    required this.onBackdrop,
  });

  final String title;
  final DateTime? since;
  final bool live;
  final bool blur;
  final VoidCallback onTranscript;
  final VoidCallback? onBackdrop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final ink = CallInk.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Row(
        children: [
          _RoundKey(
            key: const ValueKey('call-transcript'),
            icon: AppIcons.callTranscript,
            label: l10n.speechCallTranscriptHint,
            blur: blur,
            onTap: onTranscript,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Center(
              child: _Frosted(
                blur: blur,
                shape: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CallTimer(since: since, live: live),
                      Container(
                        width: 1,
                        height: 14,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        color: ink.glassBorder,
                      ),
                      Flexible(
                        child: Text(
                          title,
                          key: const ValueKey('call-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: ink.fg,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _RoundKey(
            key: const ValueKey('call-backdrop'),
            icon: AppIcons.settings,
            label: l10n.speechCallSettings,
            blur: blur,
            onTap: onBackdrop,
          ),
        ],
      ),
    );
  }
}

/// Frosted glass 40 high in [shape]: the call's glass tint and hairline over a
/// blur of what is behind ([blur], as the performance setting allows).
class _Frosted extends StatelessWidget {
  const _Frosted({required this.shape, required this.blur, required this.child, this.width});

  final OutlinedBorder shape;
  final bool blur;
  final double? width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = CallInk.of(context);
    final glass = Container(
      width: width,
      height: 40,
      decoration: ShapeDecoration(
        color: ink.glass,
        shape: shape.copyWith(side: BorderSide(color: ink.glassBorder)),
      ),
      child: child,
    );
    if (!blur) return glass;
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: glass),
    );
  }
}

/// A small round glass key in the top bar; gives a little under the finger.
class _RoundKey extends StatefulWidget {
  const _RoundKey({super.key, required this.icon, required this.label, required this.blur, required this.onTap});

  final IconData icon;
  final String label;
  final bool blur;
  final VoidCallback? onTap;

  @override
  State<_RoundKey> createState() => _RoundKeyState();
}

class _RoundKeyState extends State<_RoundKey> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ink = CallInk.of(context);
    final onTap = widget.onTap;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: onTap == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        child: AnimatedScale(
          scale: _down ? 0.9 : 1,
          duration: AppMotion.of(context, _down ? AppMotion.press : AppMotion.standard),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: _Frosted(
            width: 40,
            shape: const CircleBorder(),
            blur: widget.blur,
            child: Icon(widget.icon, size: 18, color: ink.fg.withValues(alpha: onTap == null ? 0.35 : 0.8)),
          ),
        ),
      ),
    );
  }
}

/// Live `通话中 00:06` subtitle under the call title (ds原始页面 screenshot 2).
class _ClassicCallSubtitleTimer extends StatefulWidget {
  const _ClassicCallSubtitleTimer({required this.since, required this.live, required this.color});

  final DateTime? since;
  final bool live;
  final Color color;

  @override
  State<_ClassicCallSubtitleTimer> createState() => _ClassicCallSubtitleTimerState();
}

class _ClassicCallSubtitleTimerState extends State<_ClassicCallSubtitleTimer> {
  Timer? _tick;
  Duration _frozen = Duration.zero;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _tick?.cancel();
    _tick = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      if (widget.live) setState(() {});
      _schedule();
    });
  }

  @override
  void didUpdateWidget(_ClassicCallSubtitleTimer old) {
    super.didUpdateWidget(old);
    if (old.live && !widget.live) _frozen = _elapsed();
  }

  Duration _elapsed() => widget.since == null ? Duration.zero : DateTime.now().difference(widget.since!);

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.live ? _elapsed() : _frozen;
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return Text(
      '通话中 $mm:$ss',
      style: TextStyle(
        fontSize: 12.5,
        color: widget.color,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.2,
      ),
    );
  }
}

/// Three animated dots on the left followed by status text (`•••  正在聆听`).
class _ClassicCallStatusRow extends StatefulWidget {
  const _ClassicCallStatusRow({required this.text, required this.dots, required this.color});

  final String text;
  final bool dots;
  final Color color;

  @override
  State<_ClassicCallStatusRow> createState() => _ClassicCallStatusRowState();
}

class _ClassicCallStatusRowState extends State<_ClassicCallStatusRow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) _c.stop();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.dots) ...[
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Opacity(
                      opacity: (0.28 + 0.72 * (0.5 + 0.5 * math.sin((_c.value - i * 0.18) * math.pi * 2))).clamp(0.0, 1.0),
                      child: Container(
                        width: 5.5,
                        height: 5.5,
                        decoration: BoxDecoration(
                          color: widget.color.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          widget.text,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
            color: widget.color,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

/// Floating pure-white circular call control card matching ds原始页面 screenshot 2.
class _ClassicCallCircleButton extends StatefulWidget {
  const _ClassicCallCircleButton({
    super.key,
    required this.label,
    required this.child,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final bool active;

  @override
  State<_ClassicCallCircleButton> createState() => _ClassicCallCircleButtonState();
}

class _ClassicCallCircleButtonState extends State<_ClassicCallCircleButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? const Color(0xFF262932) : Colors.white;
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      child: GestureDetector(
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.90 : 1.0,
          duration: AppMotion.of(context, _down ? AppMotion.press : AppMotion.standard),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: widget.active
                  ? Border.all(color: const Color(0xFF2B62F6).withValues(alpha: 0.35), width: 1.5)
                  : null,
              boxShadow: dark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x140F172A),
                        blurRadius: 22,
                        offset: Offset(0, 6),
                      ),
                    ],
            ),
            child: Center(child: widget.child),
          ),
        ),
      ),
    );
  }
}

