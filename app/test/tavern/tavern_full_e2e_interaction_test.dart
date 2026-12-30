import 'dart:async';

import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/ui/tavern/tavern_character_page.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/tavern/tavern_home_page.dart';
import 'package:dsh_app/ui/tavern/tavern_lorebooks_page.dart';
import 'package:dsh_app/ui/tavern/tavern_personas.dart';
import 'package:dsh_app/ui/tavern/tavern_presets_page.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

Future<void> _finishStream(WidgetTester tester) async {
  for (var i = 0; i < 180; i++) {
    await tester.pump(const Duration(milliseconds: 5));
  }
  await tester.pumpAndSettle();
}

Future<void> _tapSection(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-sections')), matching: find.text(label)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Tavern full click & input E2E: shelf filter, character card, chat input/send/regen/slash, history, library & settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final tavern = PreviewTavern(tick: const Duration(milliseconds: 1));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tavernProvider.overrideWith((ref) => tavern)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: withTestFonts(buildLightTheme()),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const TavernHomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Shelf tags filtering clicks
    expect(find.text('林晚'), findsOneWidget);
    expect(find.text('星图'), findsOneWidget);
    await tester.tap(find.text('悬疑'));
    await tester.pumpAndSettle();
    expect(find.text('林晚'), findsOneWidget);
    expect(find.text('星图'), findsNothing);
    await tester.tap(find.text('科幻'));
    await tester.pumpAndSettle();
    expect(find.text('星图'), findsOneWidget);
    expect(find.text('林晚'), findsNothing);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();

    // 2. Open character detail card & switch alternate greeting
    await tester.tap(find.byKey(const ValueKey('tavern-character-sample-innkeeper')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernCharacterPage), findsOneWidget);
    expect(find.text('开场白 1/2'), findsOneWidget);

    // Tap start chat
    unawaited(Scrollable.ensureVisible(tester.element(find.byKey(const ValueKey('tavern-start'))), alignment: 0.5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-start')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernChatPage), findsOneWidget);
    expect(find.textContaining('炉子还热着'), findsOneWidget);

    // 3. Real text input & send -> streamed reply
    await tester.enterText(find.byType(TextField), '外面起风了，地下室刚才好像有动静。');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await _finishStream(tester);
    expect(find.text('外面起风了，地下室刚才好像有动静。'), findsOneWidget);
    expect(find.textContaining('地下室'), findsWidgets);

    // 4. Regenerate alternative reply (2/2) and step back (1/2)
    await tester.tap(find.byKey(const ValueKey('tavern-next')).first);
    await _finishStream(tester);
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tavern-prev')).first);
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsWidgets);

    // 5. Slash command input (/sys narration) & second real turn
    await tester.enterText(find.byType(TextField), '/');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '/sys 窗外的雨点突然敲紧了玻璃。');
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.send));
    await tester.pumpAndSettle();
    expect(find.textContaining('窗外的雨点突然敲紧了玻璃'), findsOneWidget);

    // 6. Navigate back to home -> verify 对话 history tab lists our active chat
    tester.state<NavigatorState>(find.byType(Navigator)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await _tapSection(tester, '对话');
    expect(find.text('林晚'), findsOneWidget);
    expect(find.textContaining('条消息'), findsOneWidget);

    // 7. Explore 资源库 (Presets, Lorebooks, Personas)
    await _tapSection(tester, '资源库');
    await tester.tap(find.byKey(const ValueKey('tavern-library-presets')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernPresetsPage), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tavern-library-lorebooks')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernLorebooksPage), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tavern-library-personas')));
    await tester.pumpAndSettle();
    expect(find.byType(TavernPersonasPage), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    // 8. Explore 我的 (Settings) & click 64K context button
    await _tapSection(tester, '我的');
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('tavern-max-context')), matching: find.text('64K')));
    await tester.pumpAndSettle();
    final settings = await tavern.readSettings();
    final preset = settings['preset']! as Map<String, Object?>;
    expect(preset['openai_max_context'], 65536);
  });
}
