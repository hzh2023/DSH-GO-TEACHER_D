// Switching 模式 (lib/state/app_mode_state.dart): the 模式 sheet, its key in
// the drawer, and opening the startup mode on launch.
//
// 工作 is the home. 伙伴 and 酒馆 are full pages pushed over it, one at a
// time: switching pops back to the home first, so back from a mode always
// lands in 工作.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../state/app_mode_state.dart';
import '../common/app_sheet.dart';
import '../common/sheet_title_bar.dart';
import '../companion/companion_page.dart';
import '../companion/d_teacher_midnight_backdrop.dart';
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart';
import '../tavern/tavern_home_page.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// The page of a mode other than 工作.
Widget appModePage(AppMode mode) => switch (mode) {
  AppMode.companion => const CompanionPage(sections: true),
  AppMode.tavern => const TavernHomePage(),
  AppMode.work => throw ArgumentError.value(mode, 'mode', '工作 is the home, not a page'),
};

const _modeRoutePrefix = 'mode:';

/// Shows [mode]: back to the home, then transitions smoothly into the chosen mode.
void openAppMode(BuildContext context, AppMode mode) {
  if (mode == AppMode.companion) {
    unawaited(DTeacherMidnightBackdrop.precacheAssets());
  }
  final navigator = Navigator.of(context);
  navigator.popUntil((route) => route.isFirst);
  if (mode == AppMode.work) return;
  final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations == true;
  unawaited(
    navigator.push(
      PageRouteBuilder<void>(
        settings: RouteSettings(name: '$_modeRoutePrefix${mode.name}'),
        transitionDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
        reverseTransitionDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => appModePage(mode),
        transitionsBuilder: (_, animation, _, child) {
          if (reduceMotion) return child;
          final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero).animate(curved),
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

String appModeLabel(L10n l10n, AppMode mode) => switch (mode) {
  AppMode.work => l10n.modeWork,
  AppMode.companion => l10n.companionTitle,
  AppMode.tavern => l10n.tavernTitle,
};

IconData appModeIcon(AppMode mode) => switch (mode) {
  AppMode.work => AppIcons.chat,
  AppMode.companion => AppIcons.pet,
  AppMode.tavern => AppIcons.tavern,
};

/// 模式: the three modes, [current] marked, and which one a launch opens in.
Future<void> showModeSheet(BuildContext context, {required AppMode current}) {
  unawaited(DTeacherMidnightBackdrop.precacheAssets());
  return showAppSheet<void>(
    context,
    isScrollControlled: true,
    builder: (_) => ModeSheet(current: current, onOpen: (mode) => openAppMode(context, mode)),
  );
}

class ModeSheet extends ConsumerWidget {
  const ModeSheet({super.key, required this.current, required this.onOpen});

  final AppMode current;
  final ValueChanged<AppMode> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final startup = ref.watch(appModeProvider.select((s) => s.startup));
    String subtitle(AppMode mode) => switch (mode) {
      AppMode.work => l10n.modeWorkSubtitle,
      AppMode.companion => l10n.companionEntrySubtitle,
      AppMode.tavern => l10n.modeTavernSubtitle,
    };
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitleBar(l10n.modeSheetTitle),
          SheetGroup(
            margin: const EdgeInsets.fromLTRB(SheetTitleBar.inset, 0, SheetTitleBar.inset, 12),
            children: [
              for (final mode in AppMode.values)
                Semantics(
                  key: ValueKey('mode-row-${mode.name}'),
                  selected: mode == current,
                  inMutuallyExclusiveGroup: true,
                  child: SettingsTile(
                    icon: appModeIcon(mode),
                    tinted: false,
                    title: appModeLabel(l10n, mode),
                    subtitle: subtitle(mode),
                    onTap: () => mode == current ? Navigator.of(context).pop() : onOpen(mode),
                    trailing: mode == current
                        ? Icon(AppIcons.selected, size: 20, color: scheme.primary)
                        : const SizedBox(width: 20),
                  ),
                ),
            ],
          ),
          SheetGroup(
            margin: const EdgeInsets.fromLTRB(SheetTitleBar.inset, 0, SheetTitleBar.inset, 12),
            children: [
              SettingsSegmentTile<AppMode>(
                key: const ValueKey('mode-startup'),
                title: l10n.modeStartup,
                tinted: false,
                segments: [for (final mode in AppMode.values) PillSegment(mode, appModeShortLabel(l10n, mode))],
                selected: startup,
                onChanged: (mode) => unawaited(ref.read(appModeProvider.notifier).setStartup(mode)),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// One word per mode, for the startup switch.
String appModeShortLabel(L10n l10n, AppMode mode) => switch (mode) {
  AppMode.work => l10n.modeWorkShort,
  AppMode.companion => l10n.modeCompanionShort,
  AppMode.tavern => l10n.tavernTitle,
};

/// The drawer's key to 模式, beside 网页模式.
class ModeKey extends StatelessWidget {
  const ModeKey({
    super.key,
    this.current = AppMode.work,
    this.size = 36,
    this.tier = GlassTier.pill,
    this.showLabel = false,
  });

  final AppMode current;
  final double size;
  final GlassTier tier;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    if (!showLabel) {
      return GlassIconButton(
        key: const ValueKey('mode-key'),
        icon: AppIcons.modes,
        tooltip: context.l10n.modeKeyTooltip,
        size: size,
        tier: tier,
        onPressed: () => unawaited(showModeSheet(context, current: current)),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final label = context.l10n.modeSheetTitle;
    return Semantics(
      button: true,
      label: context.l10n.modeKeyTooltip,
      child: Material(
        key: const ValueKey('mode-key'),
        color: scheme.primary.withValues(alpha: scheme.brightness == Brightness.dark ? 0.18 : 0.10),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(showModeSheet(context, current: current)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.modes, size: 15, color: scheme.primary),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                    height: 1.1,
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

/// Opens the startup mode once per launch, before the home shows: until then
/// it draws the backdrop, so a launch into 酒馆 doesn't flash 工作 first.
class ModeLaunch extends ConsumerStatefulWidget {
  const ModeLaunch({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ModeLaunch> createState() => _ModeLaunchState();
}

/// Set once the startup mode has been opened this launch.
final modeLaunchedProvider = NotifierProvider<_Launched, bool>(_Launched.new);

class _Launched extends Notifier<bool> {
  @override
  bool build() => false;

  void mark() => state = true;
}

class _ModeLaunchState extends ConsumerState<ModeLaunch> {
  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appModeProvider);
    final launched = ref.watch(modeLaunchedProvider);
    if (launched) return widget.child;
    if (!mode.loaded) return const AppBackdrop(child: SizedBox.expand());
    if (mode.startup == AppMode.work) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(modeLaunchedProvider.notifier).mark());
      return widget.child;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(modeLaunchedProvider)) return;
      unawaited(
        Navigator.of(context).push(
          _InstantRoute<void>(
            settings: RouteSettings(name: '$_modeRoutePrefix${mode.startup.name}'),
            builder: (_) => appModePage(mode.startup),
          ),
        ),
      );
      ref.read(modeLaunchedProvider.notifier).mark();
    });
    return const AppBackdrop(child: SizedBox.expand());
  }
}

/// Appears at once (the launch), leaves like any page.
class _InstantRoute<T> extends MaterialPageRoute<T> {
  _InstantRoute({required super.builder, super.settings});

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => AppMotion.page;
}
