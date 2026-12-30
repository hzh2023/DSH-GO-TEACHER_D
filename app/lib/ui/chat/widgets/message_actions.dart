// Message actions after DSH Web's `MessageIconActions` (copy, branch).
// The menu every message opens (long-press, or ⋯ in a reply's row) is in
// `message_menu.dart`.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/l10n.dart';
import '../../../speech/read_aloud.dart';
import '../../../state/classic_reply_versions.dart';
import '../../common/bleed.dart';
import '../../common/fluid_bits.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'message_menu.dart';
import '../../common/brief_notice.dart';

export 'message_menu.dart';

/// Copies [text]; [toast] confirms it when nothing else on screen does.
Future<void> copyMessage(BuildContext context, String text, {bool toast = true}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  HapticFeedback.lightImpact();
  await Clipboard.setData(ClipboardData(text: text));
  if (toast) {
    messenger?.showBriefNotice(l10n.commonCopied);
  }
}

/// Quiet icons under the last reply of a turn: copy, share ([onShare], the
/// share panel), 「朗读」 ([onReadAloud]), branch ([onBranch]), 「重新回答」 ([onRegenerate], the
/// conversation's last reply only) and ⋯ ([onMore]), which opens the same
/// menu as a long-press (select, quote…). [trailing] (the turn footnote)
/// sits at the row's right end.
///
/// Inside [ClassicDeepSeekScope], matches ds原始页面 screenshots 3 & 5:
/// Copy · ThumbsUp · ThumbsDown · ReadAloud · Share · Memory/Branch on the left,
/// Regenerate (`↻`) aligned to the far right, and `< 2 / 2 >` version switcher
/// underneath when multiple regenerated versions exist.
class ReplyActionRow extends StatefulWidget {
  const ReplyActionRow({
    super.key,
    required this.text,
    this.onShare,
    this.onReadAloud,
    this.reading = ReadAloudPhase.idle,
    this.onBranch,
    this.branching = false,
    this.onRegenerate,
    this.regenerating = false,
    this.onMore,
    this.trailing,
    this.versionIndex,
    this.versionCount,
    this.onPrevVersion,
    this.onNextVersion,
  });

  /// What 「复制」 copies, worked out when it is tapped.
  final String Function() text;

  /// 「分享」: the share panel for this reply.
  final VoidCallback? onShare;

  /// 「朗读」: reads this reply aloud, or stops it while [reading].
  final VoidCallback? onReadAloud;

  /// Where reading this reply aloud is: asking for the voice (转圈), or playing (停止键).
  final ReadAloudPhase reading;
  final VoidCallback? onBranch;

  /// 正在分叉:分叉键转圈,不能再点。
  final bool branching;

  /// 「重新回答」; null leaves the key out.
  final VoidCallback? onRegenerate;

  /// 正在准备重新回答(读原图、分叉):重答键转圈,不能再点。
  final bool regenerating;

  /// ⋯: the message menu.
  final VoidCallback? onMore;
  final Widget? trailing;

  /// 0-based active version index and total version count when regenerated in Classic Mode.
  final int? versionIndex;
  final int? versionCount;
  final VoidCallback? onPrevVersion;
  final VoidCallback? onNextVersion;

  @override
  State<ReplyActionRow> createState() => _ReplyActionRowState();
}

enum _FeedbackVote { none, up, down }

class _ReplyActionRowState extends State<ReplyActionRow> {
  bool _copied = false;
  _FeedbackVote _vote = _FeedbackVote.none;

  void _copy() {
    copyMessage(context, widget.text(), toast: false);
    setState(() => _copied = true);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _toggleVote(_FeedbackVote next) {
    HapticFeedback.lightImpact();
    setState(() => _vote = _vote == next ? _FeedbackVote.none : next);
  }

  Widget _buildClassicRow(BuildContext context) {
    final l10n = context.l10n;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? const Color(0xFF9CA3AF) : const Color(0xFF7A7F87);
    final activeBlue = const Color(0xFF2B62F6);
    final style = IconButton.styleFrom(
      minimumSize: const Size.square(38),
      maximumSize: const Size.square(38),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: muted,
      iconSize: 20,
    );

    Widget swap(Widget child) => AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.quick),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: Tween(begin: 0.72, end: 1.0).animate(animation), child: child),
      ),
      child: child,
    );

    final reading = widget.reading;
    final onReadAloud = widget.onReadAloud;
    final onShare = widget.onShare;
    final onMore = widget.onMore;
    final onBranch = widget.onBranch;
    final onRegenerate = widget.onRegenerate;
    final count = widget.versionCount ?? 0;
    final index = widget.versionIndex ?? 0;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Bleed(
            horizontal: 8,
            child: Row(
              children: [
                // 1. Copy
                IconButton(
                  key: const ValueKey('reply-copy'),
                  tooltip: _copied ? l10n.commonCopied : l10n.commonCopy,
                  onPressed: _copy,
                  style: style.copyWith(foregroundColor: WidgetStatePropertyAll(_copied ? activeBlue : muted)),
                  icon: swap(
                    _copied
                        ? const Icon(Icons.check_rounded, key: ValueKey('copied-ok'), size: 20)
                        : const Icon(Icons.content_copy_outlined, key: ValueKey('copy-idle'), size: 19),
                  ),
                ),
                const SizedBox(width: 4),
                // 2. Thumbs up
                IconButton(
                  key: const ValueKey('reply-like'),
                  tooltip: '赞同',
                  onPressed: () => _toggleVote(_FeedbackVote.up),
                  style: style.copyWith(
                    foregroundColor: WidgetStatePropertyAll(_vote == _FeedbackVote.up ? activeBlue : muted),
                  ),
                  icon: Icon(
                    _vote == _FeedbackVote.up ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 4),
                // 3. Thumbs down
                IconButton(
                  key: const ValueKey('reply-dislike'),
                  tooltip: '踩一下',
                  onPressed: () => _toggleVote(_FeedbackVote.down),
                  style: style.copyWith(
                    foregroundColor: WidgetStatePropertyAll(_vote == _FeedbackVote.down ? activeBlue : muted),
                  ),
                  icon: Icon(
                    _vote == _FeedbackVote.down ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 4),
                // 4. Read aloud
                if (onReadAloud != null)
                  IconButton(
                    key: const ValueKey('reply-read-aloud'),
                    tooltip: reading == ReadAloudPhase.idle ? l10n.speechReadAloud : l10n.speechReadAloudStop,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onReadAloud();
                    },
                    style: style.copyWith(
                      foregroundColor: WidgetStatePropertyAll(reading == ReadAloudPhase.idle ? muted : activeBlue),
                    ),
                    icon: swap(switch (reading) {
                      ReadAloudPhase.idle => const Icon(Icons.volume_up_outlined, key: ValueKey('read-idle'), size: 21),
                      ReadAloudPhase.loading => SizedBox.square(
                        key: const ValueKey('read-loading'),
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: activeBlue),
                      ),
                      ReadAloudPhase.playing => const Icon(Icons.stop_circle_outlined, key: ValueKey('read-playing'), size: 21),
                    }),
                  ),
                if (onReadAloud != null) const SizedBox(width: 4),
                // 5. Share / forward
                if (onShare != null)
                  IconButton(
                    key: const ValueKey('reply-share'),
                    tooltip: l10n.commonShare,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onShare();
                    },
                    style: style,
                    icon: Transform.flip(flipX: true, child: const Icon(Icons.reply_rounded, size: 21)),
                  ),
                if (onShare != null) const SizedBox(width: 4),
                // 6. Database / Memory / Branch / More (matching stacked discs icon in ds原始页面)
                if (onBranch != null || onMore != null)
                  IconButton(
                    key: const ValueKey('reply-more'),
                    tooltip: onBranch != null ? MessageAction.branch.label : l10n.commonMore,
                    onPressed: widget.branching
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            (onMore ?? onBranch)?.call();
                          },
                    style: style,
                    icon: widget.branching
                        ? SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: muted),
                          )
                        : _DatabaseStackIcon(color: muted),
                  ),
                const Spacer(),
                // 7. Regenerate aligned to the far right edge
                if (onRegenerate != null)
                  IconButton(
                    key: const ValueKey('reply-regenerate'),
                    tooltip: MessageAction.regenerate.label,
                    onPressed: widget.regenerating
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            onRegenerate();
                          },
                    style: style,
                    icon: swap(
                      widget.regenerating
                          ? SizedBox.square(
                              key: const ValueKey('regen-busy'),
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: muted),
                            )
                          : const Icon(Icons.refresh_rounded, key: ValueKey('regen-idle'), size: 21),
                    ),
                  ),
              ],
            ),
          ),
          if (count > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                key: const ValueKey('reply-version-switcher'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    key: const ValueKey('reply-version-prev'),
                    onTap: index > 0 ? widget.onPrevVersion : null,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Icon(
                        Icons.chevron_left_rounded,
                        size: 20,
                        color: index > 0 ? (dark ? const Color(0xFFD1D5DB) : const Color(0xFF4B5563)) : muted.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '${index + 1} / $count',
                      key: const ValueKey('reply-version-label'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: dark ? const Color(0xFFD1D5DB) : const Color(0xFF4B5563),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  InkWell(
                    key: const ValueKey('reply-version-next'),
                    onTap: index < count - 1 ? widget.onNextVersion : null,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: index < count - 1
                            ? (dark ? const Color(0xFFD1D5DB) : const Color(0xFF4B5563))
                            : muted.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (ClassicDeepSeekScope.of(context)) return _buildClassicRow(context);
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final muted = DshColors.of(context).textTertiary;
    // 36 的圆钮、20 的图标:图标四周各 8,和 Bleed 的 8 一起让第一个图标
    // 贴正文左缘、脚注的箭头贴正文右缘。
    final style = IconButton.styleFrom(
      minimumSize: const Size.square(_button),
      maximumSize: const Size.square(_button),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: muted,
      iconSize: 20,
    );
    // 图标原地换(对勾、转圈):淡入并从 0.7 放大。
    Widget swap(Widget child) => AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.quick),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: Tween(begin: 0.7, end: 1.0).animate(animation), child: child),
      ),
      child: child,
    );
    // 进行中:原地转圈,键不能再点。
    Widget busyKey(MessageAction action, VoidCallback onTap, bool busy) => IconButton(
      tooltip: action.label,
      onPressed: busy
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap();
            },
      style: style,
      icon: swap(
        busy
            ? SizedBox.square(
                key: ValueKey('${action.name}-busy'),
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: muted),
              )
            : Icon(action.icon, key: ValueKey(action.name)),
      ),
    );
    final onShare = widget.onShare;
    final onBranch = widget.onBranch;
    final onReadAloud = widget.onReadAloud;
    final reading = widget.reading;
    final onRegenerate = widget.onRegenerate;
    final onMore = widget.onMore;
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const ValueKey('reply-copy'),
          tooltip: _copied ? l10n.commonCopied : l10n.commonCopy,
          onPressed: _copy,
          style: style.copyWith(foregroundColor: WidgetStatePropertyAll(_copied ? colors.primary : muted)),
          icon: swap(
            _copied && AppMotion.fluid(context)
                ? const DrawnCheck(key: ValueKey(true))
                : Icon(_copied ? AppIcons.done : AppIcons.copy, key: ValueKey(_copied)),
          ),
        ),
        if (onRegenerate != null) busyKey(MessageAction.regenerate, onRegenerate, widget.regenerating),
        if (onReadAloud != null)
          IconButton(
            key: const ValueKey('reply-read-aloud'),
            tooltip: reading == ReadAloudPhase.idle ? l10n.speechReadAloud : l10n.speechReadAloudStop,
            onPressed: () {
              HapticFeedback.lightImpact();
              onReadAloud();
            },
            style: style.copyWith(
              foregroundColor: WidgetStatePropertyAll(reading == ReadAloudPhase.idle ? muted : colors.primary),
            ),
            icon: swap(switch (reading) {
              ReadAloudPhase.idle => const Icon(AppIcons.readAloud, key: ValueKey('read-idle')),
              ReadAloudPhase.loading => SizedBox.square(
                key: const ValueKey('read-loading'),
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: colors.primary),
              ),
              ReadAloudPhase.playing => const Icon(AppIcons.stop, key: ValueKey('read-playing')),
            }),
          ),
        if (onShare != null)
          IconButton(
            key: const ValueKey('reply-share'),
            tooltip: l10n.commonShare,
            onPressed: () {
              HapticFeedback.lightImpact();
              onShare();
            },
            style: style,
            icon: const Icon(AppIcons.share),
          ),
        if (onBranch != null) busyKey(MessageAction.branch, onBranch, widget.branching),
        if (onMore != null)
          IconButton(
            key: const ValueKey('reply-more'),
            tooltip: l10n.commonMore,
            onPressed: onMore,
            style: style,
            icon: const Icon(AppIcons.more),
          ),
      ],
    );
    final trailing = widget.trailing;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Bleed(
        horizontal: 8,
        child: Row(
          children: [
            icons,
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: trailing),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static const _button = 36.0;
}

/// Outlined stacked-cylinder database icon matching ds原始页面 screenshots 3 & 5.
class _DatabaseStackIcon extends StatelessWidget {
  const _DatabaseStackIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 19,
    child: CustomPaint(painter: _DatabaseStackPainter(color)),
  );
}

class _DatabaseStackPainter extends CustomPainter {
  const _DatabaseStackPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final left = w * 0.16;
    final right = w * 0.84;
    final topOval = Rect.fromLTRB(left, h * 0.14, right, h * 0.36);
    canvas.drawOval(topOval, p);
    canvas.drawLine(Offset(left, h * 0.25), Offset(left, h * 0.75), p);
    canvas.drawLine(Offset(right, h * 0.25), Offset(right, h * 0.75), p);
    canvas.drawArc(Rect.fromLTRB(left, h * 0.38, right, h * 0.60), 0.1, 2.94, false, p);
    canvas.drawArc(Rect.fromLTRB(left, h * 0.63, right, h * 0.85), 0.1, 2.94, false, p);
  }

  @override
  bool shouldRepaint(_DatabaseStackPainter old) => old.color != color;
}
