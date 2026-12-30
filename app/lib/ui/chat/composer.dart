// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.
// Local changes: chrome-tier glass with a 28 radius; a solid primary send
// key; model picking lives in the header chip; one send action, since DSH
// queues prompts sent mid-turn.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../common/expand_reveal.dart';
import '../common/smooth_size.dart';
import '../fx/voice_glow/voice_beam.dart';
import '../pets/pet_perch.dart';
import '../settings/voice_settings_page.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'voice/voice_controller.dart';
import 'voice/voice_widgets.dart';
import 'widgets/deepseek_whale_logo.dart';
import 'widgets/quote_chip.dart' show ClosingTrayChild;

/// The editor's line height, as a multiple of its font size.
const _lineHeight = 1.45;

/// 输入条:chrome 玻璃 + 28 圆角,1–6 行自动增高,右下角发送 / 停止。
///
/// 两颗 36 圆键是胶囊的"端盖":四周都留 [_keyGap],单行时胶囊高 48、
/// 圆角 28 = 键半径 20 + 8,圆键与胶囊两端同心;文字在 40 高里居中。
/// 多行时键贴底,底边和侧边仍是 8。
///
/// 语音([voice]):草稿为空时发送键是麦克风(和 ＋ 键同样的淡底圆);
/// 听写时 ＋ 换成 ✕(取消)、发送键换成主色的停止键,中间文字处显示
/// 识别结果,停止键左边是音量条。四颗键始终同一位置、同一尺寸。
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    this.footer,
    this.keyboardInset = 0,
    required this.controller,
    required this.connected,
    required this.running,
    required this.onSend,
    required this.onStop,
    this.focusNode,
    this.groupId = EditableText,
    this.busy = false,
    this.stopping = false,
    this.sessionReady = true,
    this.accessory,
    this.leading,
    this.tray,
    this.hasAttachments = false,
    this.onSendOptions,
    this.voice,
    this.onKeyEvent,
    this.placeholder,
    this.waiting = false,
    this.waitHint,
    this.modeLabel,
    this.onContentInserted,
    this.maxLines = 6,
    this.hardwareEnterSends = false,
    this.sendWhenEmpty = false,
    this.emptySendLabel,
    this.classicDeepSeek = false,
    this.deepThinkEnabled = true,
    this.onToggleDeepThink,
    this.webSearchEnabled = false,
    this.onToggleWebSearch,
    this.onClassicAttach,
    this.classicAttachOpen = false,
    this.classicShowDisclaimer = true,
    this.onClassicPickCamera,
    this.onClassicPickGallery,
    this.onClassicPickFiles,
    this.onClassicSelectRecentPhoto,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;

  /// The text field and its attached controls share this tap region.
  final Object groupId;

  /// 已连上 DSH。没连上时可以先打字,但发不出去。
  final bool connected;

  /// 本轮正在生成:输入为空时发送键变成停止键。
  final bool running;

  /// 正在建会话 / 提交中:挡住连点。
  final bool busy;

  /// Stop was asked for: the stop key turns busy until the turn ends.
  final bool stopping;

  /// Ordinary send/stop controls require an applied session snapshot.
  final bool sessionReady;
  final VoidCallback onSend;
  final VoidCallback onStop;

  /// 发送键左边的小件(上下文环),40dp 高,底对齐。
  final Widget? accessory;

  /// 输入框左边的 40dp 件(＋ 附件)。
  final Widget? leading;

  /// 输入框上方的一条(引文、待发送的附件):出现时展开,拿掉时收起。
  final Widget? tray;

  /// 有附件时,没有文字也能发送。
  final bool hasAttachments;

  /// 长按发送键:生成中可选插话 / 停下先处理 / 排队。
  final VoidCallback? onSendOptions;

  /// 语音输入;null 或不可用时没有麦克风。
  final VoiceInputController? voice;

  /// Hardware keys in the text field first go here (the `@` picker's
  /// arrows / Enter / Esc).
  final FocusOnKeyEventCallback? onKeyEvent;

  /// The idle hint (「给 Chief 发消息…」 in a Bot chat); 「发消息或按住说话」
  /// in Classic Mode.
  final String? placeholder;

  /// An approval or a question is waiting: the stop key steps back (the
  /// card's button is the one primary key) and the hint stops saying the
  /// turn is generating.
  final bool waiting;

  /// What the placeholder says while [waiting] (「等你回答」); null keeps the
  /// plain one.
  final String? waitHint;

  /// Persistent send intent, separate from the placeholder that typing hides.
  final String? modeLabel;

  /// Images from the keyboard (screenshots, stickers); null takes none.
  final ValueChanged<KeyboardInsertedContent>? onContentInserted;

  /// Visible editor lines. Multiline text remains scrollable when limited.
  final int maxLines;

  /// Opt-in physical Enter-to-send; never changes the software IME action.
  final bool hardwareEnterSends;

  /// An empty box sends too (the tavern: the character speaks next). The key
  /// is drawn quietly then, and labelled [emptySendLabel]; the mic, when
  /// there is one, still comes first.
  final bool sendWhenEmpty;
  final String? emptySendLabel;

  /// Strict classic official DeepSeek mobile App composer card matching
  /// ds原始页面 screenshots 1, 3, 4, 5.
  final bool classicDeepSeek;
  final bool deepThinkEnabled;
  final VoidCallback? onToggleDeepThink;
  final bool webSearchEnabled;
  final VoidCallback? onToggleWebSearch;
  final VoidCallback? onClassicAttach;
  final bool classicAttachOpen;
  final bool classicShowDisclaimer;
  final VoidCallback? onClassicPickCamera;
  final VoidCallback? onClassicPickGallery;
  final VoidCallback? onClassicPickFiles;
  final ValueChanged<int>? onClassicSelectRecentPhoto;

  /// Shown beside the keys while the field is being typed in: the capsule opens into a
  /// rounded rectangle, the text on a line of its own and the keys and this in a row
  /// below. It closes again when the keyboard goes. Null: the capsule stays as it is.
  final Widget? footer;

  /// The keyboard's height, from a page that still knows it: how [footer] tells the
  /// keyboard going down from the field losing focus.
  final double keyboardInset;

  /// Editor lines for a page whose [pageContext] still carries the keyboard
  /// inset: six, or as many as fit in two fifths of the height above the
  /// keyboard at the current text size, never under two (two keep newlines
  /// and the field's own scrolling). A phone on its side with the keyboard
  /// up, or very large text, would otherwise push the chat to nothing; an
  /// upright phone under a tall keyboard keeps six up to about 1.2× text.
  static int linesFor(BuildContext pageContext) {
    final available = MediaQuery.sizeOf(pageContext).height - MediaQuery.viewInsetsOf(pageContext).bottom;
    final line = MediaQuery.textScalerOf(pageContext).scale(_fontSize) * _lineHeight;
    if (line <= 0 || available <= 0) return 2;
    return (available * 0.4 / line).floor().clamp(2, 6);
  }

  @override
  State<Composer> createState() => _ComposerState();
}

const double _keySize = 36;
const double _keyGap = 6;

/// The composer's own text, a step under body text.
const double _fontSize = 15.0;

class _ComposerState extends State<Composer> with SingleTickerProviderStateMixin {
  Duration? _lastEscape;
  // Keep the editor and its input connection when the footer changes the layout.
  final _fieldKey = GlobalKey();
  late final _draftEmpty = ValueNotifier(widget.controller.text.trim().isEmpty);

  void _draftChanged() {
    _draftEmpty.value = widget.controller.text.trimLeft().isEmpty;
  }

  // One value for everything that moves when the composer opens: the corners, the text's
  // width, the height, the keys and the footer's fade. One motion, not several in step.
  late final AnimationController _openController = AnimationController(vsync: this, duration: AppMotion.collapse);
  late final Animation<double> _open = CurvedAnimation(parent: _openController, curve: AppMotion.collapseCurve);

  /// The keyboard went down with the field still focused.
  bool _keyboardDown = false;
  double _keyboardPeak = 0;

  void _syncOpen() {
    if (!mounted || widget.footer == null) return;
    // A page or sheet over it (the model sheet) takes the focus and the keyboard for a
    // moment: they come back with it, and the composer waits as it is.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final open = (widget.focusNode?.hasFocus ?? false) && !_keyboardDown;
    _openController.duration = AppMotion.of(context, AppMotion.collapse);
    if (open && _openController.status != AnimationStatus.forward && !_openController.isCompleted) {
      unawaited(_openController.forward());
    } else if (!open && _openController.status != AnimationStatus.reverse && !_openController.isDismissed) {
      unawaited(_openController.reverse());
    }
  }

  void _focusChanged() {
    if (widget.focusNode?.hasFocus ?? false) _keyboardDown = false;
    _syncOpen();
  }

  void _keyboardMoved(double before) {
    final inset = widget.keyboardInset;
    if (inset == before || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (inset > before) {
      _keyboardDown = false;
      if (inset > _keyboardPeak) _keyboardPeak = inset;
    } else if (inset < _keyboardPeak * 0.5) {
      // Most of the way down, so not the keyboard just changing height.
      _keyboardDown = true;
      _keyboardPeak = 0;
    }
    _syncOpen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOpen());
  }

  void _send() {
    if (!widget.connected || !widget.sessionReady || widget.busy) return;
    HapticFeedback.lightImpact();
    widget.onSend();
  }

  void _stop() {
    if (!widget.connected || !widget.sessionReady || widget.busy || widget.stopping) return;
    HapticFeedback.mediumImpact();
    widget.onStop();
  }

  /// Hardware keyboards: Ctrl/⌘+Enter sends; optionally plain Enter does too.
  /// Shift+Enter remains a new line. IME composition never sends.
  /// Two consecutive Esc presses within 500 ms stop the turn. The pair is
  /// local to the focused, eligible editor; a single Esc never leaves it.
  KeyEventResult _hardwareKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final composing = widget.controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      _lastEscape = null;
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.escape) _lastEscape = null;
    final sendEnter =
        keys.isControlPressed ||
        keys.isMetaPressed ||
        (widget.hardwareEnterSends && !keys.isShiftPressed && !keys.isAltPressed);
    if (sendEnter && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter)) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      final draft = widget.controller.text.trim().isNotEmpty || widget.hasAttachments || widget.sendWhenEmpty;
      final dictating = widget.voice?.active ?? false;
      if (draft && widget.connected && !widget.busy && !dictating) _send();
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.ignored;
    if (key != LogicalKeyboardKey.escape || !widget.running) {
      _lastEscape = null;
      return KeyEventResult.ignored;
    }
    if (!widget.sessionReady || !widget.connected || widget.busy || widget.stopping) {
      _lastEscape = null;
      return KeyEventResult.handled;
    }
    final last = _lastEscape;
    _lastEscape = event.timeStamp;
    if (last != null && event.timeStamp - last <= const Duration(milliseconds: 500)) {
      _lastEscape = null;
      _stop();
    }
    return KeyEventResult.handled;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_draftChanged);
    widget.voice?.onMessage = _voiceMessage;
    widget.focusNode?.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_draftChanged);
      widget.controller.addListener(_draftChanged);
      _draftChanged();
    }
    if (oldWidget.sessionReady != widget.sessionReady ||
        oldWidget.connected != widget.connected ||
        oldWidget.running != widget.running ||
        oldWidget.controller != widget.controller ||
        oldWidget.focusNode != widget.focusNode ||
        oldWidget.busy != widget.busy ||
        oldWidget.stopping != widget.stopping) {
      _lastEscape = null;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_focusChanged);
      widget.focusNode?.addListener(_focusChanged);
    }
    if (oldWidget.keyboardInset != widget.keyboardInset) _keyboardMoved(oldWidget.keyboardInset);
    if ((oldWidget.footer == null) != (widget.footer == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncOpen());
    }
    if (oldWidget.voice != widget.voice) {
      if (oldWidget.voice?.onMessage == _voiceMessage) {
        oldWidget.voice?.onMessage = null;
      }
      widget.voice?.onMessage = _voiceMessage;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_draftChanged);
    _draftEmpty.dispose();
    widget.focusNode?.removeListener(_focusChanged);
    _openController.dispose();
    if (widget.voice?.onMessage == _voiceMessage) {
      widget.voice?.onMessage = null;
    }
    super.dispose();
  }

  void _voiceMessage(VoiceMessage message) {
    if (!mounted) return;
    final voice = widget.voice;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message.text),
          persist: false,
          action: message.openSettings && voice != null
              ? SnackBarAction(label: appL10n.chatGoToSettings, onPressed: () => voice.bridge.openSettings())
              : message.change
              ? SnackBarAction(
                  label: appL10n.nearbyChange,
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VoiceSettingsPage())),
                )
              : null,
        ),
      );
  }

  void _startVoice() {
    final voice = widget.voice;
    if (voice == null) return;
    // Dictation shows the text in the field; the keyboard only covers it.
    (widget.focusNode ?? FocusManager.instance.primaryFocus)?.unfocus();
    voice.start();
  }

  Widget _buildClassicComposer(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cardFill = dark ? const Color(0xFF2B2D33) : Colors.white;
    final cardBorder = dark ? const Color(0xFF3E414B) : const Color(0xFFEBECEF);
    final fg = dark ? const Color(0xFFF3F4F6) : const Color(0xFF111827);
    final hintColor = dark ? const Color(0xFF8B909C) : const Color(0xFFB4B7BE);
    final disclaimerColor = dark ? const Color(0xFF6B7280) : const Color(0xFFD1D5DB);
    final textStyle = theme.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.45, color: fg);
    final voice = widget.voice;
    voice?.ensureFresh();
    final isEn = AppLocale.isEnglish;
    final deepThinkLabel = isEn ? 'DeepThink' : '深度思考';
    final smartSearchLabel = isEn ? 'Search' : '智能搜索';
    final defaultClassicHint = isEn ? 'Message or hold to speak' : '发消息或按住说话';
    final disclaimerText = isEn ? 'AI-generated, for reference only' : '回答由 AI 生成，仅供参考';

    return ListenableBuilder(
      listenable: Listenable.merge([_draftEmpty, ?voice]),
      builder: (context, _) {
        final phase = voice?.phase ?? VoicePhase.idle;
        final dictating = phase == VoicePhase.listening || phase == VoicePhase.transcribing;
        final empty = _draftEmpty.value && !widget.hasAttachments;
        final showStop = widget.running && empty && !dictating;
        final showVoiceWave = !dictating && !showStop && empty && !widget.busy;
        final enabled =
            !widget.busy && widget.connected && widget.sessionReady && (showStop || !empty || widget.sendWhenEmpty);
        final waiting = widget.waiting || widget.waitHint != null;
        final hint = switch (phase) {
          VoicePhase.listening => l10n.chatListeningEllipsis,
          VoicePhase.transcribing => l10n.chatTranscribingEllipsis,
          _ =>
            !widget.connected
                ? l10n.chatConnectToSend
                : !widget.sessionReady
                ? l10n.stateChatSynchronizing
                : widget.waitHint ??
                      (widget.running && !waiting
                          ? l10n.chatGeneratingSteerHint
                          : widget.placeholder ?? defaultClassicHint),
        };

        final _KeyMode mode;
        if (dictating) {
          mode = _KeyMode.stopVoice;
        } else if (showStop) {
          mode = _KeyMode.stopRun;
        } else if (showVoiceWave) {
          mode = _KeyMode.mic;
        } else {
          mode = _KeyMode.send;
        }
        final keyBusy =
            widget.busy ||
            (showStop && widget.stopping) ||
            phase == VoicePhase.transcribing ||
            phase == VoicePhase.starting;

        final sendEnabled = switch (mode) {
          _KeyMode.mic => voice?.available ?? false,
          _KeyMode.stopVoice => phase == VoicePhase.listening,
          _ => enabled,
        };

        final field = Focus(
          key: _fieldKey,
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _hardwareKey,
          onFocusChange: (hasFocus) {
            if (!hasFocus) _lastEscape = null;
          },
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: widget.onKeyEvent,
            child: TextField(
              groupId: widget.groupId,
              controller: widget.controller,
              focusNode: widget.focusNode,
              contentInsertionConfiguration: switch (widget.onContentInserted) {
                final onInserted? => ContentInsertionConfiguration(
                  onContentInserted: onInserted,
                  allowedMimeTypes: const ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
                ),
                null => null,
              },
              readOnly: dictating || phase == VoicePhase.starting,
              minLines: 1,
              maxLines: widget.maxLines,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              style: textStyle,
              cursorColor: deepSeekBrandBlue,
              decoration: InputDecoration(
                hintText: hint,
                hintMaxLines: 1,
                hintStyle: TextStyle(fontSize: 16, color: hintColor, height: 1.45),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.fromLTRB(18, 15, 18, 10),
              ),
            ),
          ),
        );

        final rightActionButton = mode == _KeyMode.mic
            ? Semantics(
                button: true,
                label: l10n.chatVoiceInput,
                child: InkWell(
                  key: const ValueKey('classic-voice-button'),
                  onTap: sendEnabled ? _startVoice : null,
                  customBorder: const CircleBorder(),
                  child: SizedBox.square(
                    dimension: 34,
                    child: Center(
                      child: _ClassicVoiceWaveCircleIcon(color: fg),
                    ),
                  ),
                ),
              )
            : Semantics(
                button: true,
                enabled: sendEnabled,
                label: keyBusy && mode == _KeyMode.stopRun
                    ? l10n.commonStopping
                    : mode == _KeyMode.send
                    ? (widget.emptySendLabel ?? l10n.commonSend)
                    : l10n.chatStopGenerating,
                child: GestureDetector(
                  key: const ValueKey('classic-send-button'),
                  onTap: sendEnabled
                      ? () {
                          switch (mode) {
                            case _KeyMode.stopRun:
                              _stop();
                            case _KeyMode.send:
                              _send();
                            case _KeyMode.mic:
                              _startVoice();
                            case _KeyMode.stopVoice:
                              voice?.stop();
                          }
                        }
                      : null,
                  onLongPress: mode != _KeyMode.send || !enabled ? null : widget.onSendOptions,
                  child: AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.quick),
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: sendEnabled ? deepSeekBrandBlue : const Color(0xFFC3D0FE),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: keyBusy
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Icon(
                              mode == _KeyMode.send ? Icons.arrow_upward_rounded : Icons.stop_rounded,
                              size: mode == _KeyMode.send ? 19 : 17,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ),
              );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              key: const ValueKey('classic-deepseek-composer'),
              decoration: BoxDecoration(
                color: cardFill,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: cardBorder, width: 1),
                boxShadow: dark
                    ? null
                    : const [
                        BoxShadow(
                          color: Color(0x100F172A),
                          blurRadius: 20,
                          offset: Offset(0, 4),
                        ),
                      ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.modeLabel case final label?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                      child: Text(
                        label,
                        style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ExpandReveal(
                    open: widget.tray != null,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: ClosingTrayChild(widget.tray),
                    ),
                  ),
                  field,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (dictating) ...[
                                  VoiceCancelKey(key: const ValueKey('voice-cancel'), onPressed: voice!.cancel),
                                  const SizedBox(width: 8),
                                  VoiceWaveform(level: voice.level, active: phase == VoicePhase.listening),
                                ] else ...[
                                  _ClassicModePill(
                                    key: const ValueKey('classic-deepthink-pill'),
                                    active: widget.deepThinkEnabled,
                                    label: deepThinkLabel,
                                    leading: _DeepThinkAtomIcon(
                                      color: widget.deepThinkEnabled
                                          ? const Color(0xFF2B62F6)
                                          : (dark ? const Color(0xFFD1D5DB) : const Color(0xFF374151)),
                                    ),
                                    onTap: widget.onToggleDeepThink,
                                  ),
                                  const SizedBox(width: 8),
                                  _ClassicModePill(
                                    key: const ValueKey('classic-search-pill'),
                                    active: widget.webSearchEnabled,
                                    label: smartSearchLabel,
                                    leading: Icon(
                                      Icons.language_rounded,
                                      size: 16,
                                      color: widget.webSearchEnabled
                                          ? const Color(0xFF2B62F6)
                                          : (dark ? const Color(0xFFD1D5DB) : const Color(0xFF374151)),
                                    ),
                                    onTap: widget.onToggleWebSearch,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (!dictating && widget.onClassicAttach != null)
                          Semantics(
                            button: true,
                            label: widget.classicAttachOpen ? l10n.commonClose : l10n.chatAddAttachment,
                            child: InkWell(
                              key: const ValueKey('classic-attach-button'),
                              onTap: widget.connected ? widget.onClassicAttach : null,
                              customBorder: const CircleBorder(),
                              child: SizedBox.square(
                                dimension: 34,
                                child: Center(
                                  child: _ClassicCircleSymbolIcon(
                                    isClose: widget.classicAttachOpen,
                                    color: widget.connected ? fg : hintColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        rightActionButton,
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ExpandReveal(
              open: widget.classicAttachOpen,
              child: _ClassicInlineAttachTray(
                onCamera: widget.onClassicPickCamera,
                onGallery: widget.onClassicPickGallery,
                onFiles: widget.onClassicPickFiles,
                onSelectRecent: widget.onClassicSelectRecentPhoto,
              ),
            ),
            if (widget.classicShowDisclaimer && !widget.classicAttachOpen)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  disclaimerText,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, height: 1.2, color: disclaimerColor),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.classicDeepSeek) return _buildClassicComposer(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final textStyle = theme.textTheme.bodyLarge?.copyWith(fontSize: _fontSize, height: _lineHeight);
    // One line centred in the keys' 40: the padding that makes it so, at
    // the current text size (very large text just grows the row).
    final line = MediaQuery.textScalerOf(context).scale(_fontSize) * _lineHeight;
    final textPad = math.max(4.0, (_keySize - line) / 2);
    final voice = widget.voice;
    voice?.ensureFresh();
    final themeStyle = DshThemeStyle.of(context);
    final themeHint = themeStyle.localized(themeStyle.components.composerHint);

    // The chat page's pet stands on the composer's top edge (outside a pet
    // stage this is a plain pass-through).
    return PetPerch(
      kind: PerchKind.composer,
      child: _ComposerGlass(
        open: widget.footer == null ? null : _open,
        child: ListenableBuilder(
          // The editor listens to text, selection and composing changes itself.
          // Its surrounding controls only need the draft's empty/nonempty edge.
          listenable: Listenable.merge([_draftEmpty, ?voice]),
          builder: (context, _) {
            final phase = voice?.phase ?? VoicePhase.idle;
            final dictating = phase == VoicePhase.listening || phase == VoicePhase.transcribing;
            final empty = _draftEmpty.value && !widget.hasAttachments;
            final showStop = widget.running && empty && !dictating;
            final showMic = !dictating && !showStop && empty && !widget.busy && (voice?.available ?? false);
            final enabled =
                !widget.busy && widget.connected && widget.sessionReady && (showStop || !empty || widget.sendWhenEmpty);
            final emptySend = empty && widget.sendWhenEmpty && !showStop && !showMic && !dictating;
            final waiting = widget.waiting || widget.waitHint != null;
            final hint = switch (phase) {
              VoicePhase.listening => l10n.chatListeningEllipsis,
              VoicePhase.transcribing => l10n.chatTranscribingEllipsis,
              _ =>
                !widget.connected
                    ? l10n.chatConnectToSend
                    : !widget.sessionReady
                    ? l10n.stateChatSynchronizing
                    : widget.waitHint ??
                          (widget.running && !waiting
                              ? l10n.chatGeneratingSteerHint
                              : widget.placeholder ?? themeHint ?? l10n.chatComposerHint),
            };
            final leading = dictating
                ? VoiceCancelKey(key: const ValueKey('voice-cancel'), onPressed: voice!.cancel)
                : widget.leading;
            final accessory = dictating
                ? VoiceWaveform(level: voice!.level, active: phase == VoicePhase.listening)
                : widget.accessory;

            final _KeyMode mode;
            if (dictating) {
              mode = _KeyMode.stopVoice;
            } else if (showStop) {
              mode = _KeyMode.stopRun;
            } else if (showMic) {
              mode = _KeyMode.mic;
            } else {
              mode = _KeyMode.send;
            }
            final keyBusy =
                widget.busy ||
                (showStop && widget.stopping) ||
                phase == VoicePhase.transcribing ||
                phase == VoicePhase.starting;

            final leadingKey = leading == null
                ? null
                : AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.quick),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(scale: anim, child: child),
                    ),
                    child: KeyedSubtree(key: ValueKey(dictating), child: leading),
                  );
            final field = Focus(
              key: _fieldKey,
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _hardwareKey,
              onFocusChange: (hasFocus) {
                if (!hasFocus) _lastEscape = null;
              },
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: widget.onKeyEvent,
                child: TextField(
                  groupId: widget.groupId,
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  contentInsertionConfiguration: switch (widget.onContentInserted) {
                    final onInserted? => ContentInsertionConfiguration(
                      onContentInserted: onInserted,
                      allowedMimeTypes: const ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
                    ),
                    null => null,
                  },
                  readOnly: dictating || phase == VoicePhase.starting,
                  minLines: 1,
                  maxLines: widget.maxLines,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  style: textStyle,
                  cursorColor: theme.colorScheme.primary,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintMaxLines: 1,
                    hintStyle: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: _fontSize,
                      color: dsh.textTertiary,
                      height: 1.45,
                    ),
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: textPad),
                  ),
                ),
              ),
            );
            final sendKey = _SendButton(
              mode: mode,
              busy: keyBusy,
              quiet: (showStop && waiting && !widget.stopping) || emptySend,
              sendLabel: emptySend ? widget.emptySendLabel : null,
              enabled: switch (mode) {
                _KeyMode.mic => true,
                _KeyMode.stopVoice => phase == VoicePhase.listening,
                _ => enabled,
              },
              onLongPress: mode != _KeyMode.send || !enabled ? null : widget.onSendOptions,
              onTap: () {
                switch (mode) {
                  case _KeyMode.stopRun:
                    _stop();
                  case _KeyMode.send:
                    _send();
                  case _KeyMode.mic:
                    _startVoice();
                  case _KeyMode.stopVoice:
                    voice?.stop();
                }
              },
            );
            final footer = widget.footer;
            final row = footer == null
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (leadingKey != null) ...[leadingKey, const SizedBox(width: 8)],
                      Expanded(child: field),
                      const SizedBox(width: 8),
                      if (accessory != null) ...[accessory, const SizedBox(width: 2)],
                      sendKey,
                    ],
                  )
                : _ComposerRows(
                    open: _open,
                    // A new line grows the glass here: opening is its own motion, with no
                    // second one chasing it.
                    text: SmoothSize(
                      duration: AppMotion.of(context, AppMotion.quick),
                      curve: AppMotion.std,
                      alignment: Alignment.bottomCenter,
                      child: field,
                    ),
                    leading: leadingKey ?? const SizedBox.shrink(),
                    footer: FadeTransition(opacity: _open, child: footer),
                    // Exactly a key tall, whatever sits beside the key: the row's height is
                    // what keeps the gaps around it even.
                    trailing: SizedBox(
                      height: _keySize,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (accessory != null) ...[accessory, const SizedBox(width: _keyGap)],
                          sendKey,
                        ],
                      ),
                    ),
                  );
            // The tray unfolds above the text and folds away again: the
            // glass grows and shrinks, the text row never jumps.
            final content = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.modeLabel case final label?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(_keyGap, 2, _keyGap, _keyGap),
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ExpandReveal(
                  open: widget.tray != null,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(_keyGap, 2, _keyGap, _keyGap),
                    child: ClosingTrayChild(widget.tray),
                  ),
                ),
                // A new line grows the glass instead of popping it: anchored
                // at the bottom, where the caret and the keys stay put.
                if (footer != null)
                  row
                else
                  SmoothSize(
                    duration: AppMotion.of(context, AppMotion.quick),
                    curve: AppMotion.std,
                    alignment: Alignment.bottomCenter,
                    child: row,
                  ),
              ],
            );
            final padded = Padding(
              padding: EdgeInsets.fromLTRB(leading == null ? 18 : _keyGap, _keyGap, _keyGap, _keyGap),
              child: content,
            );
            // Dictating: the pet steps away from the voice controls, and a soft light
            // (Libraries.dev Voice) rises from the glass's bottom edge with the voice,
            // under the text and keys.
            return PetCover(
              active: dictating,
              child: voice == null
                  ? padded
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: VoiceBeam(
                              active: dictating,
                              level: voice.level,
                              levelScale: voice.engine == VoiceEngine.system
                                  ? VoiceLevelScale.linear
                                  : VoiceLevelScale.playback,
                              borderRadius: widget.footer != null && _open.value > 0.5 ? AppShape.lg : AppShape.xl,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        padded,
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

/// The composer's glass. With [open], its corners tighten as the composer opens, from
/// the capsule into a rounded rectangle.
class _ComposerGlass extends StatelessWidget {
  const _ComposerGlass({required this.open, required this.child});

  final Animation<double>? open;
  final Widget child;

  static const _opened = BorderRadius.all(Radius.circular(AppShape.lg));

  @override
  Widget build(BuildContext context) {
    final open = this.open;
    final themeStyle = DshThemeStyle.of(context);
    final closedRadius = themeStyle.pack == null
        ? AppShape.radiusXl
        : BorderRadius.all(Radius.circular(themeStyle.composerRadius));
    final openedRadius = themeStyle.pack == null
        ? _opened
        : themeStyle.scaledBorderRadius(AppShape.lg);
    final scheme = Theme.of(context).colorScheme;
    final GlassStyle? variantStyle = switch (themeStyle.components.composerStyle) {
      ThemeComposerStyle.floatingGlass => null,
      ThemeComposerStyle.solidPaper => GlassStyle(
        fill: scheme.surfaceContainerLowest,
        fallbackFill: scheme.surfaceContainerLowest,
        hairline: scheme.outlineVariant,
        hairlineWidth: themeStyle.borderWidth.clamp(0.5, 2.5),
        rim: Colors.transparent,
      ),
      ThemeComposerStyle.outlined => GlassStyle(
        fill: scheme.surface.withValues(alpha: 0.92),
        fallbackFill: scheme.surface,
        hairline: scheme.outline,
        hairlineWidth: themeStyle.borderWidth.clamp(1.0, 2.5),
        rim: Colors.transparent,
      ),
    };
    final fill = themeStyle.composerFill;
    final border = themeStyle.composerBorder;
    final overrideStyle = fill == null && border == null
        ? variantStyle
        : (variantStyle ?? DshSurfaces.of(context).chrome).copyWith(
            fill: fill,
            // Without blur the fill has to be opaque: flattened onto the page.
            fallbackFill: fill == null ? null : Color.alphaBlend(fill, scheme.surface),
            hairline: border,
          );
    if (open == null) {
      return GlassSurface(
        tier: GlassTier.chrome,
        style: overrideStyle,
        borderRadius: closedRadius,
        child: child,
      );
    }
    return AnimatedBuilder(
      animation: open,
      builder: (context, child) => GlassSurface(
        tier: GlassTier.chrome,
        style: overrideStyle,
        borderRadius: BorderRadius.lerp(closedRadius, openedRadius, open.value),
        child: child,
      ),
      child: child,
    );
  }
}

/// A phone's composer, between one row and two, as [open] goes from 0 to 1:
///
/// ```
/// (+) text…          (key)      →      text…
///                                      (+) (footer)      (key)
/// ```
///
/// It lays out rather than rebuilds on every step, and the keys travel with the bottom
/// edge, so they slide down as the text takes the width.
class _ComposerRows extends MultiChildRenderObjectWidget {
  _ComposerRows({
    required this.open,
    required Widget text,
    required Widget leading,
    required Widget footer,
    required Widget trailing,
  }) : super(children: [text, leading, footer, trailing]);

  final Animation<double> open;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderComposerRows(open);

  @override
  void updateRenderObject(BuildContext context, _RenderComposerRows renderObject) => renderObject.open = open;
}

class _ComposerRowsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderComposerRows extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ComposerRowsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ComposerRowsParentData> {
  _RenderComposerRows(this._open);

  /// Beside the text, on one row.
  static const _gap = 8.0;

  /// Between the pieces of the second row: what the glass leaves around them.
  static const _rowGap = _keyGap;

  /// The text's own inset once it has the line to itself.
  static const _inset = 8.0;

  /// Between the text and the row under it.
  static const _rows = 2.0;

  Animation<double> _open;
  set open(Animation<double> value) {
    if (identical(value, _open)) return;
    if (attached) _open.removeListener(markNeedsLayout);
    _open = value;
    if (attached) _open.addListener(markNeedsLayout);
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _open.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _open.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ComposerRowsParentData) child.parentData = _ComposerRowsParentData();
  }

  /// The footer answers and is read out once it is mostly there.
  bool get _footerLive => _open.value > 0.5;

  double _textWidth(double width, double leading, double trailing) {
    final rest = width - (leading > 0 ? leading + _gap : 0) - _gap - trailing;
    return math.max(0.0, ui.lerpDouble(rest, width - 2 * _inset, _open.value)!);
  }

  Size _measure(BoxConstraints constraints, ChildLayouter layoutChild) {
    final [text, leading, footer, trailing] = getChildrenAsList();
    final width = constraints.maxWidth;
    final loose = BoxConstraints(maxWidth: width);
    final lead = layoutChild(leading, loose);
    final trail = layoutChild(trailing, loose);
    final foot = layoutChild(
      footer,
      BoxConstraints(maxWidth: math.max(0.0, width - lead.width - trail.width - 2 * _rowGap)),
    );
    final field = layoutChild(text, BoxConstraints.tightFor(width: _textWidth(width, lead.width, trail.width)));
    final keys = math.max(math.max(lead.height, trail.height), foot.height);
    final height = ui.lerpDouble(math.max(field.height, keys), field.height + _rows + keys, _open.value)!;
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _measure(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() {
    size = _measure(constraints, ChildLayoutHelper.layoutChild);
    final [text, leading, footer, trailing] = getChildrenAsList();
    final t = _open.value;
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _ComposerRowsParentData).offset = Offset(x, y);
    final restX = leading.size.width > 0 ? leading.size.width + _gap : 0.0;
    final keys = math.max(math.max(leading.size.height, trailing.size.height), footer.size.height);
    final restTop = math.max(0.0, math.max(text.size.height, keys) - text.size.height);
    place(text, ui.lerpDouble(restX, _inset, t)!, ui.lerpDouble(restTop, 0, t)!);
    // On one centre line, whatever their heights.
    double centred(RenderBox child) => size.height - keys + (keys - child.size.height) / 2;
    place(leading, 0, centred(leading));
    place(footer, leading.size.width + _rowGap, centred(footer));
    place(trailing, size.width - trailing.size.width, centred(trailing));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in getChildrenAsList()) {
      if (child == childAfter(childAfter(firstChild!)!) && _open.value == 0) continue;
      context.paintChild(child, (child.parentData! as _ComposerRowsParentData).offset + offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final footer = childAfter(childAfter(firstChild!)!);
    for (final child in getChildrenAsList().reversed) {
      if (child == footer && !_footerLive) continue;
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as _ComposerRowsParentData).offset,
        position: position,
        hitTest: (result, transformed) => child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final footer = childAfter(childAfter(firstChild!)!);
    for (final child in getChildrenAsList()) {
      if (child != footer || _footerLive) visitor(child);
    }
  }
}

/// What the right-hand key does.
enum _KeyMode {
  /// ↑ send.
  send,

  /// ■ stop the running turn.
  stopRun,

  /// 🎙 start dictating (draft empty).
  mic,

  /// ■ stop dictating and keep the text.
  stopVoice,
}

/// 40 圆键:↑ 发送 / ■ 停止(实心主色);🎙 麦克风是 ＋ 键那样的淡底圆。
/// 禁用时是 onSurface 12% 的底。
class _SendButton extends StatefulWidget {
  const _SendButton({
    required this.mode,
    required this.busy,
    required this.enabled,
    required this.onTap,
    this.onLongPress,
    this.quiet = false,
    this.sendLabel,
  });

  final _KeyMode mode;

  /// In place of 发送, for what sending does just now.
  final String? sendLabel;

  /// Drawn like the mic key (something else on screen is primary).
  final bool quiet;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final fluid = AppMotion.fluid(context);
    final enabled = widget.enabled && !widget.busy;
    final mode = widget.mode;
    final themeStyle = DshThemeStyle.of(context);
    final sendStyle = themeStyle.components.sendButtonStyle;
    final inkMic = mode == _KeyMode.mic && sendStyle == ThemeSendButtonStyle.ink;
    final tonalKey = sendStyle == ThemeSendButtonStyle.tonal;
    final outlinedKey = sendStyle == ThemeSendButtonStyle.outlined;
    final mic = mode == _KeyMode.mic || widget.quiet;
    final active = enabled || widget.busy;
    final bg = inkMic
        ? colors.onSurface
        : mic
        ? colors.onSurface.withValues(alpha: 0.06)
        : active
        ? (themeStyle.sendButton ??
              (outlinedKey
                  ? Colors.transparent
                  : tonalKey
                  ? colors.primaryContainer
                  : colors.primary))
        : colors.onSurface.withValues(alpha: 0.12);
    final fg = inkMic
        ? colors.surface
        : mic
        ? colors.onSurface
        : active
        ? (themeStyle.onSendButton ??
              (outlinedKey
                  ? colors.primary
                  : tonalKey
                  ? colors.onPrimaryContainer
                  : colors.onPrimary))
        : colors.onSurface.withValues(alpha: 0.38);
    // The outline belongs to the filled state: the mic and the disabled key keep their own look.
    final outline = outlinedKey && !inkMic && !mic && active
        ? BorderSide(color: colors.primary, width: 1.5)
        : BorderSide.none;
    final keyShape = themeStyle.keyShape;
    final (icon, size, label) = switch (mode) {
      _KeyMode.send => (AppIcons.send, 20.0, widget.sendLabel ?? l10n.commonSend),
      _KeyMode.stopRun => (AppIcons.stopGenerating, 18.0, l10n.chatStopGenerating),
      _KeyMode.mic => (AppIcons.voice, 20.0, l10n.chatVoiceInput),
      _KeyMode.stopVoice => (AppIcons.stopGenerating, 18.0, l10n.chatStopVoiceInput),
    };
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.busy && mode == _KeyMode.stopRun ? l10n.commonStopping : label,
      child: GestureDetector(
        onTap: enabled ? widget.onTap : null,
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                setState(() => _pressed = false);
                HapticFeedback.mediumImpact();
                widget.onLongPress!();
              },
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.9 : 1,
          duration: fluid && !_pressed ? AppMotion.thumbCurve.duration : AppMotion.of(context, AppMotion.press),
          curve: fluid && !_pressed ? AppMotion.thumbCurve : AppMotion.std,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            width: _keySize,
            height: _keySize,
            decoration: keyShape != null
                ? ShapeDecoration(
                    color: bg,
                    shape: keyShape.copyWith(side: outline),
                  )
                : outlinedKey
                ? BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.fromBorderSide(outline))
                : BoxDecoration(color: bg, shape: BoxShape.circle),
            child: AnimatedSwitcher(
              duration: fluid ? AppMotion.standard : AppMotion.of(context, AppMotion.quick),
              switchInCurve: fluid ? Curves.linear : AppMotion.enter,
              switchOutCurve: Curves.linear,
              transitionBuilder: (child, anim) =>
                  fluid ? _FluidKeySwap(animation: anim, child: child) : ScaleTransition(scale: anim, child: child),
              child: widget.busy
                  ? Padding(
                      key: const ValueKey('busy'),
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                    )
                  : Icon(icon, key: ValueKey(mode), size: size, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// The fluid send key's icon swap: the plane that was sent flies off up and to the
/// right, and what comes next pops in on a spring.
class _FluidKeySwap extends StatelessWidget {
  const _FluidKeySwap({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  static const _flight = 16.0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final v = animation.value.clamp(0.0, 1.0);
      final leaving = animation.status == AnimationStatus.reverse;
      final flies = leaving && this.child.key == const ValueKey(_KeyMode.send);
      final away = flies ? _flight * Curves.easeIn.transform(1 - v) : 0.0;
      final scale = flies
          ? 1.0
          : leaving
          ? 0.4 + 0.6 * v
          : 0.4 + 0.6 * AppMotion.thumbCurve.transform(v);
      return Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(away, -away),
          child: Transform.scale(scale: scale, child: child),
        ),
      );
    },
  );
}

class _ClassicModePill extends StatelessWidget {
  const _ClassicModePill({
    super.key,
    required this.active,
    required this.label,
    required this.leading,
    this.onTap,
  });

  final bool active;
  final String label;
  final Widget leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = active
        ? (dark ? const Color(0xFF2B62F6).withValues(alpha: 0.22) : const Color(0xFFEEF4FF))
        : (dark ? const Color(0xFF3A3D45) : const Color(0xFFF5F6F8));
    final border = active
        ? (dark ? const Color(0xFF3B82F6).withValues(alpha: 0.55) : const Color(0xFFDCE7FE))
        : (dark ? const Color(0xFF4C505B) : const Color(0xFFE5E7EB));
    final textColor = active
        ? (dark ? const Color(0xFF93B4FF) : const Color(0xFF2B62F6))
        : (dark ? const Color(0xFFE5E7EB) : const Color(0xFF374151));

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: border, width: 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading,
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    color: textColor,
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

/// Crisp 3-orbit atom icon matching the classic official DeepSeek "深度思考" pill.
class _DeepThinkAtomIcon extends StatelessWidget {
  const _DeepThinkAtomIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 16,
    child: CustomPaint(painter: _AtomPainter(color)),
  );
}

class _AtomPainter extends CustomPainter {
  const _AtomPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..isAntiAlias = true;
    final rx = size.width * 0.44;
    final ry = size.height * 0.19;
    final rect = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
    for (final angle in const [0.0, math.pi / 3, -math.pi / 3]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawOval(rect, stroke);
      canvas.restore();
    }
    canvas.drawCircle(c, 1.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_AtomPainter oldDelegate) => oldDelegate.color != color;
}

/// Crisp black circle with `+` or `×` matching ds原始页面 screenshots 1, 3, 4, 5.
class _ClassicCircleSymbolIcon extends StatelessWidget {
  const _ClassicCircleSymbolIcon({required this.isClose, required this.color});

  final bool isClose;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 28,
    child: CustomPaint(painter: _CircleSymbolPainter(isClose: isClose, color: color)),
  );
}

class _CircleSymbolPainter extends CustomPainter {
  const _CircleSymbolPainter({required this.isClose, required this.color});

  final bool isClose;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.46;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawCircle(c, r, p);
    final arm = r * 0.44;
    if (isClose) {
      final d = arm * 0.78;
      canvas.drawLine(Offset(c.dx - d, c.dy - d), Offset(c.dx + d, c.dy + d), p);
      canvas.drawLine(Offset(c.dx + d, c.dy - d), Offset(c.dx - d, c.dy + d), p);
    } else {
      canvas.drawLine(Offset(c.dx - arm, c.dy), Offset(c.dx + arm, c.dy), p);
      canvas.drawLine(Offset(c.dx, c.dy - arm), Offset(c.dx, c.dy + arm), p);
    }
  }

  @override
  bool shouldRepaint(_CircleSymbolPainter old) => old.isClose != isClose || old.color != color;
}

/// Crisp black circle with `•))` voice-wave icon matching ds原始页面 screenshots 1, 3, 4, 5.
class _ClassicVoiceWaveCircleIcon extends StatelessWidget {
  const _ClassicVoiceWaveCircleIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 28,
    child: CustomPaint(painter: _VoiceWaveCirclePainter(color)),
  );
}

class _VoiceWaveCirclePainter extends CustomPainter {
  const _VoiceWaveCirclePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.46;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawCircle(c, r, stroke);

    // Dot + two curved sound waves radiating right (`•))`)
    final origin = Offset(c.dx - r * 0.34, c.dy);
    canvas.drawCircle(origin, 1.5, Paint()..color = color);
    canvas.drawArc(
      Rect.fromCircle(center: origin, radius: r * 0.44),
      -0.66,
      1.32,
      false,
      stroke..strokeWidth = 1.65,
    );
    canvas.drawArc(
      Rect.fromCircle(center: origin, radius: r * 0.78),
      -0.70,
      1.40,
      false,
      stroke..strokeWidth = 1.65,
    );
  }

  @override
  bool shouldRepaint(_VoiceWaveCirclePainter old) => old.color != color;
}

/// Inline official DeepSeek `+` attachment tray matching ds原始页面 screenshot 4:
/// horizontal strip of recent photos with circular selection badges + 3 cards
/// (拍照 / 相册 / 文件).
class _ClassicInlineAttachTray extends StatefulWidget {
  const _ClassicInlineAttachTray({
    this.onCamera,
    this.onGallery,
    this.onFiles,
    this.onSelectRecent,
  });

  final VoidCallback? onCamera;
  final VoidCallback? onGallery;
  final VoidCallback? onFiles;
  final ValueChanged<int>? onSelectRecent;

  @override
  State<_ClassicInlineAttachTray> createState() => _ClassicInlineAttachTrayState();
}

class _ClassicInlineAttachTrayState extends State<_ClassicInlineAttachTray> {
  final Set<int> _selected = {};

  void _toggleRecent(int index) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
    widget.onSelectRecent?.call(index);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tileBg = dark ? const Color(0xFF2B2D33) : const Color(0xFFF5F6F8);
    final fg = dark ? const Color(0xFFF3F4F6) : const Color(0xFF1F2329);
    final border = dark ? const Color(0xFF3E414B) : const Color(0xFFE8EAEE);
    final isEn = AppLocale.isEnglish;

    Widget recentCard(int index, Widget preview) {
      final picked = _selected.contains(index);
      return GestureDetector(
        key: ValueKey('classic-recent-photo-$index'),
        onTap: () => _toggleRecent(index),
        child: Container(
          width: 86,
          height: 86,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1E2025) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: picked ? deepSeekBrandBlue : border,
              width: picked ? 1.8 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              preview,
              Positioned(
                top: 6,
                right: 6,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: picked ? deepSeekBrandBlue : Colors.black.withValues(alpha: 0.42),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: picked
                      ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                      : null,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget actionCard({
      required Key key,
      required IconData icon,
      required String label,
      required VoidCallback? onTap,
    }) => Expanded(
      child: Material(
        key: key,
        color: tileBg,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 84,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 26, color: fg),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Padding(
      key: const ValueKey('classic-inline-attach-tray'),
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 86,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                recentCard(
                  0,
                  const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DeepSeekWhaleLogo(width: 22, color: deepSeekBrandBlue),
                        SizedBox(height: 5),
                        Text(
                          '早上好，开始聊天吧',
                          style: TextStyle(fontSize: 6.5, fontWeight: FontWeight.w600, color: Color(0xFF1A1A1A)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                recentCard(
                  1,
                  Container(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(-0.25, -0.3),
                        radius: 0.9,
                        colors: [Color(0xFFFFFFFF), Color(0xFFD6E6FA), Color(0xFFA7C2E8)],
                      ),
                    ),
                    child: const Align(
                      alignment: Alignment(0, 0.78),
                      child: Text(
                        '••• 正在聆听',
                        style: TextStyle(fontSize: 7, color: Color(0xFF6B7280)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                recentCard(
                  2,
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF0E2B52), Color(0xFF051329)],
                      ),
                    ),
                    child: const Center(
                      child: Icon(Icons.water_rounded, size: 28, color: Color(0xFF7DD3FC)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                recentCard(
                  3,
                  Container(
                    color: const Color(0xFFF8FAFC),
                    padding: const EdgeInsets.all(8),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('工作优先级清单', style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                        SizedBox(height: 4),
                        Text('1. 复刻原版界面\n2. 实机动态录屏\n3. 归档剪辑工程', style: TextStyle(fontSize: 6.5, height: 1.45, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              actionCard(
                key: const ValueKey('classic-tray-camera'),
                icon: Icons.photo_camera_outlined,
                label: isEn ? 'Camera' : '拍照',
                onTap: widget.onCamera,
              ),
              const SizedBox(width: 10),
              actionCard(
                key: const ValueKey('classic-tray-gallery'),
                icon: Icons.photo_outlined,
                label: isEn ? 'Album' : '相册',
                onTap: widget.onGallery,
              ),
              const SizedBox(width: 10),
              actionCard(
                key: const ValueKey('classic-tray-files'),
                icon: Icons.attach_file_rounded,
                label: isEn ? 'Files' : '文件',
                onTap: widget.onFiles,
              ),
            ],
          ),
        ],
      ),
    );
  }
}


