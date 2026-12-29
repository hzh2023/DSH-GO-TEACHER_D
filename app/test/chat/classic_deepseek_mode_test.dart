import 'package:dsh_app/state/app_mode_state.dart';
import 'package:dsh_app/state/workspaces_state.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/widgets/deepseek_whale_logo.dart';
import 'package:dsh_app/ui/modes/mode_switch.dart';
import 'package:dsh_app/ui/shell/home_shell.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

class _EmptyWorkspaces extends WorkspacesController {
  @override
  WorkspacesState build() => const WorkspacesState();
}

void main() {
  testWidgets('Classic mode matches official DeepSeek App UI strictly without exposing DSH', (tester) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;

    final harness = ChatHarness(connected: true);
    await tester.pumpWidget(
      testApp(
        ChatScreen(onOpenDrawer: () {}),
        brightness: Brightness.light,
        overrides: harness.overrides,
      ),
    );
    await pumpFrames(tester, 8);

    expect(find.byKey(const ValueKey('classic-deepseek-whale')), findsOneWidget);
    expect(find.text('新对话'), findsOneWidget);
    expect(find.text('嗨！我是 DeepSeek'), findsOneWidget);
    expect(find.text('我可以帮你写代码、读文件、写作各种创意内容，请把你的任务交给我吧~'), findsOneWidget);
    expect(find.text('深度思考 (R1)'), findsOneWidget);
    expect(find.text('联网搜索'), findsOneWidget);
    expect(find.text('内容由 AI 生成，请仔细甄别'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-call')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-new-chat')), findsOneWidget);
    // Must not expose DSH branding or workspace cards.
    expect(find.textContaining('DSH'), findsNothing);
    expect(find.text('看看工作区'), findsNothing);
    expect(find.text('写个小脚本'), findsNothing);
    expect(find.text('下午好'), findsNothing);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintText, '给 DeepSeek 发送消息');

    // Toggle 联网搜索 pill on and verify it reacts cleanly.
    await tester.tap(find.byKey(const ValueKey('classic-search-pill')));
    await pumpFrames(tester, 4);

    // Also verify Dark mode classic screen.
    await tester.pumpWidget(
      testApp(
        ChatScreen(onOpenDrawer: () {}),
        brightness: Brightness.dark,
        overrides: harness.overrides,
      ),
    );
    await pumpFrames(tester, 8);
    expect(find.text('嗨！我是 DeepSeek'), findsOneWidget);
    expect(find.textContaining('DSH'), findsNothing);
  });

  testWidgets('HomeShell classic mode keeps solid white surface and switches modes via drawer ModeKey', (tester) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;

    final harness = ChatHarness(connected: true);
    await tester.pumpWidget(
      testApp(
        const HomeShell(),
        brightness: Brightness.light,
        overrides: [
          ...harness.overrides,
          workspacesProvider.overrideWith(_EmptyWorkspaces.new),
          tavernProvider.overrideWith((ref) => PreviewTavern(tick: const Duration(milliseconds: 1))),
        ],
      ),
    );
    await pumpFrames(tester, 8);

    // Inside HomeShell (backdrop: false), ChatScreen still renders solid classic white surface.
    final chatScaffold = tester.widget<Scaffold>(
      find.descendant(of: find.byType(ChatScreen), matching: find.byType(Scaffold)).first,
    );
    expect(chatScaffold.backgroundColor, Colors.white);
    expect(find.text('嗨！我是 DeepSeek'), findsOneWidget);

    // Tap top-left ☰ menu key to open SessionsDrawer.
    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await pumpFrames(tester, 12);

    // Drawer exposes deepseek wordmark (not DSH), ModeKey, and 伙伴小屋 entry.
    expect(find.text('deepseek'), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-key')), findsOneWidget);
    expect(find.text('伙伴小屋'), findsOneWidget);

    // Tap ModeKey -> opens ModeSheet with 经典模式 / 伙伴小屋 / 酒馆.
    await tester.tap(find.byKey(const ValueKey('mode-key')));
    await pumpFrames(tester, 10);

    expect(find.byKey(const ValueKey('mode-row-work')), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-row-companion')), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-row-tavern')), findsOneWidget);
    expect(find.text('经典模式'), findsOneWidget);
    expect(find.text('原版 DeepSeek 对话体验'), findsOneWidget);
    expect(find.textContaining('DSH'), findsNothing);

    // Switch to 酒馆 via ModeSheet, then pop back to 经典模式.
    await tester.tap(find.byKey(const ValueKey('mode-row-tavern')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 800));
    await pumpFrames(tester, 10);
    expect(find.byType(TavernHomePage), findsOneWidget);

    // Pop back lands directly on Classic Mode (ChatScreen).
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(TavernHomePage), findsNothing);
    expect(find.text('嗨！我是 DeepSeek'), findsOneWidget);
  });

  testWidgets('ModeSheet and drawer lockup use 经典模式 and deepseek without DSH', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Column(
            children: [
              const DeepSeekDrawerLockup(),
              Expanded(child: ModeSheet(current: AppMode.work, onOpen: (_) {})),
            ],
          ),
        ),
      ),
    );
    await pumpFrames(tester, 6);

    expect(find.text('deepseek'), findsOneWidget);
    expect(find.text('经典模式'), findsOneWidget);
    expect(find.text('原版 DeepSeek 对话体验'), findsOneWidget);
    expect(find.text('经典'), findsOneWidget);
    expect(find.textContaining('DSH'), findsNothing);
  });
}
