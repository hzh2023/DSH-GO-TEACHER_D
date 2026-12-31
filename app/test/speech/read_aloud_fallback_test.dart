import 'dart:async';
import 'dart:io';

import 'package:dsh_app/companion/companion_voice.dart';
import 'package:dsh_app/companion/companion_voice_source.dart';
import 'package:dsh_app/speech/read_aloud.dart';
import 'package:dsh_app/speech/deepseek_speech.dart';
import 'package:dsh_app/speech/speech_audio.dart';
import 'package:dsh_app/speech/speech_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'speech_fakes.dart';

class _FakeCompanionVoice extends CompanionVoice {
  _FakeCompanionVoice() : super(const MethodChannel('test/companion_voice_fallback'));

  final spoken = <String>[];
  final _ctrl = StreamController<CompanionVoiceEvent>.broadcast(sync: true);

  @override
  Stream<CompanionVoiceEvent> get events => _ctrl.stream;

  @override
  Future<bool> ready({String language = 'zh-CN'}) async => true;

  @override
  Future<bool> speak(String id, String text, {bool flush = false, bool ohosCall = false}) async {
    spoken.add(text);
    _ctrl.add(CompanionVoiceEvent(CompanionVoiceEventType.start, id));
    scheduleMicrotask(() => _ctrl.add(CompanionVoiceEvent(CompanionVoiceEventType.done, id)));
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    unawaited(_ctrl.close());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ReadAloudController falls back to system TTS when DeepSeek cloud speech fails', () async {
    final voice = _FakeCompanionVoice();
    final speaker = CompanionSpeaker(voice, http.Client.new, () async => Directory.systemTemp);
    final audio = FakeAudio();
    final container = ProviderContainer(
      overrides: [
        speechVoiceSettingsProvider.overrideWith(_DeepSeekSettingsNotifier.new),
        deepSeekSpeechProvider.overrideWithValue(() async => null),
        speechAudioProvider.overrideWithValue(audio),
        speechSpeakerProvider.overrideWithValue(speaker),
      ],
    );
    addTearDown(() {
      container.dispose();
      speaker.dispose();
      voice.dispose();
    });

    Object? reportedError;
    await container.read(readAloudProvider.notifier).toggle(
      'msg-1',
      '你好，我是D老师，自动朗读已经修好啦。',
      onError: (e) => reportedError = e,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(reportedError, isNull);
    expect(voice.spoken, isNotEmpty);
    expect(voice.spoken.join(), contains('自动朗读已经修好啦'));
  });
}

class _DeepSeekSettingsNotifier extends SpeechVoiceSettingsController {
  @override
  CompanionVoiceSettings build() => const CompanionVoiceSettings(source: CompanionVoiceSource.deepseek);

  @override
  Future<CompanionVoiceSettings> ready() async => const CompanionVoiceSettings(source: CompanionVoiceSource.deepseek);
}
