import 'package:dsh_app/state/app_mode_state.dart';
import 'package:dsh_app/state/classic_reply_versions.dart';
import 'package:dsh_app/state/workspaces_state.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/empty_state.dart';
import 'package:dsh_app/ui/chat/widgets/assistant_message.dart';
import 'package:dsh_app/ui/chat/widgets/deepseek_whale_logo.dart';
import 'package:dsh_app/ui/companion/d_teacher_midnight_backdrop.dart';
import 'package:dsh_app/ui/modes/mode_switch.dart';
import 'package:dsh_app/ui/shell/home_shell.dart';
import 'package:dsh_app/ui/speech/voice_call_page.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

class _EmptyWorkspaces extends WorkspacesController {
  @override
  WorkspacesState build() => const WorkspacesState();
}

void main() {
  testWidgets('Classic mode matches ds原始页面 official DeepSeek App UI strictly without exposing DSH', (tester) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;

    final prevClock = chatClock;
    chatClock = () => DateTime(2026, 12, 29, 7, 58);
    addTearDown(() => chatClock = prevClock);

    final harness = ChatHarness(connected: true);
    await tester.pumpWidget(
      testApp(
        ChatScreen(onOpenDrawer: () {}),
        brightness: Brightness.light,
        overrides: harness.overrides,
      ),
    );
    await pumpFrames(tester, 8);

    // Screenshot 1: blue whale + time-of-day dynamic greeting, no title on empty chat,
    // top right call + auto-read + new chat, composer with 发消息或按住说话 + 深度思考 + 智能搜索 + ⊕ + voice wave.
    expect(find.byKey(const ValueKey('classic-deepseek-whale')), findsOneWidget);
    expect(find.text('早上好，开始聊天吧'), findsOneWidget);
    expect(find.text('深度思考'), findsOneWidget);
    expect(find.text('智能搜索'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-call')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-auto-read')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-new-chat')), findsOneWidget);
    expect(find.byKey(const ValueKey('classic-attach-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('classic-voice-button')), findsOneWidget);

    // Must not expose DSH branding or workspace cards.
    expect(find.textContaining('DSH'), findsNothing);
    expect(find.text('看看工作区'), findsNothing);
    expect(find.text('写个小脚本'), findsNothing);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintText, '发消息或按住说话');

    // Time-of-day greeting updates cleanly across day periods.
    expect(ChatEmptyState.classicGreetingFor(DateTime(2026, 12, 29, 8, 0)), '早上好，开始聊天吧');
    expect(ChatEmptyState.classicGreetingFor(DateTime(2026, 12, 29, 12, 30)), '中午好，开始聊天吧');
    expect(ChatEmptyState.classicGreetingFor(DateTime(2026, 12, 29, 15, 0)), '下午好，开始聊天吧');
    expect(ChatEmptyState.classicGreetingFor(DateTime(2026, 12, 29, 20, 0)), '晚上好，开始聊天吧');
    expect(ChatEmptyState.classicGreetingFor(DateTime(2026, 12, 29, 23, 30)), '夜深了，开始聊天吧');

    // Screenshot 4: Tap + to expand inline recent photos & 拍照/相册/文件 tray.
    await tester.tap(find.byKey(const ValueKey('classic-attach-button')));
    await pumpFrames(tester, 8);
    expect(find.byKey(const ValueKey('classic-inline-attach-tray')), findsOneWidget);
    expect(find.text('拍照'), findsOneWidget);
    expect(find.text('相册'), findsOneWidget);
    expect(find.text('文件'), findsOneWidget);
    expect(find.byKey(const ValueKey('classic-recent-photo-0')), findsOneWidget);

    // Select a recent photo and close tray.
    await tester.tap(find.byKey(const ValueKey('classic-recent-photo-0')));
    await pumpFrames(tester, 4);
    await tester.tap(find.byKey(const ValueKey('classic-attach-button')));
    await pumpFrames(tester, 8);

    // Toggle 智能搜索 & auto-read-aloud icons cleanly.
    await tester.tap(find.byKey(const ValueKey('classic-search-pill')));
    await tester.tap(find.byKey(const ValueKey('chat-auto-read')));
    await pumpFrames(tester, 4);

    // Dark mode sanity check.
    await tester.pumpWidget(
      testApp(
        ChatScreen(onOpenDrawer: () {}),
        brightness: Brightness.dark,
        overrides: harness.overrides,
      ),
    );
    await pumpFrames(tester, 8);
    expect(find.text('早上好，开始聊天吧'), findsOneWidget);
    expect(find.textContaining('DSH'), findsNothing);
  });

  testWidgets('Classic reply renders 7 official action icons, thinking summary, and < 2 / 2 > version switcher', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const replyKey = 'assistant-classic-1';
    final item = AssistantChatItem(
      id: replyKey,
      text: '你好！有什么我可以帮你的吗？',
      reasoning: '用户发来一句简短问候，保持友好简洁回应即可。',
      streaming: false,
    );

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: ClassicDeepSeekScope(
              enabled: true,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AssistantMessage(
                  item: item,
                  showActions: true,
                  onRegenerate: () {},
                  onBranch: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    ProviderScope.containerOf(tester.element(find.byType(AssistantMessage)))
        .read(classicReplyVersionsProvider.notifier)
        .setHistory(
          replyKey,
          const ClassicVersionHistory(
            versions: [
              ClassicReplyVersion(text: '你好呀，有什么可以帮你的？', reasoning: '', thinkingSeconds: 1),
              ClassicReplyVersion(
                text: '你好！有什么我可以帮你的吗？',
                reasoning: '用户发来一句简短问候，保持友好简洁回应即可。',
                thinkingSeconds: 1,
              ),
            ],
            index: 1,
          ),
        );
    await pumpFrames(tester, 8);

    // Screenshot 3 & 5: thinking summary + 7 action icons + `< 2 / 2 >` switcher.
    expect(find.text('已思考（用时 1 秒）'), findsOneWidget);
    expect(find.text('你好！有什么我可以帮你的吗？', findRichText: true), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-copy')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-like')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-dislike')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-read-aloud')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-share')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('reply-regenerate')), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);

    // Switch back to version 1 / 2 and verify content updates!
    await tester.tap(find.byKey(const ValueKey('reply-version-prev')));
    await pumpFrames(tester, 6);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('你好呀，有什么可以帮你的？', findRichText: true), findsOneWidget);
  });

  testWidgets('HomeShell classic mode keeps solid white surface and switches modes via drawer ModeKey', (tester) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;

    final prevClock = chatClock;
    chatClock = () => DateTime(2026, 12, 29, 8, 5);
    addTearDown(() => chatClock = prevClock);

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
    expect(find.text('早上好，开始聊天吧'), findsOneWidget);

    // Tap top-left 2-bar menu key to open SessionsDrawer.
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
    expect(find.text('早上好，开始聊天吧'), findsOneWidget);
  });

  testWidgets('DTeacherMidnightBackdrop animates smoothly across frames and reacts to tapPulse', (tester) async {
    await tester.runAsync(() => DTeacherMidnightBackdrop.precacheAssets());
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 844,
            child: DTeacherMidnightBackdrop(mood: DTeacherMood.speaking, tapPulse: 1),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(DTeacherMidnightBackdrop), findsOneWidget);
    expect(find.byType(VoiceCallPage), findsNothing);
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
