import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsh_app/companion/companion_voice_source.dart';
import 'package:dsh_app/speech/deepseek_speech.dart';
import 'package:dsh_app/speech/speech_settings.dart';
import 'package:dsh_app/state/account_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'speech_fakes.dart';

class _Account extends AccountController {
  @override
  AccountState build() => const AccountState(phase: AccountPhase.signedOut);

  void setSignedIn(bool signedIn) => state = AccountState(
    phase: signedIn ? AccountPhase.signedIn : AccountPhase.signedOut,
    connected: true,
  );
}

class _Settings extends SettingsController {
  @override
  AppSettings build() => const AppSettings(loaded: true);
}

void main() {
  test('a login on the same Host enables account TTS for the male companion voice', () async {
    SharedPreferences.setMockInitialValues({});
    invalidateDeepSeekSpeech();
    addTearDown(invalidateDeepSeekSpeech);
    var authenticated = false;
    final voices = <Object?>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final response = request.response;
      if (request.method == 'GET') {
        response.headers.contentType = ContentType.json;
        response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
        response.add(gzip.encode(utf8.encode(jsonEncode({'credential': authenticated ? 'account' : null}))));
      } else {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        voices.add(body['voice']);
        response.add([1, 2, 3, 4]);
      }
      await response.close();
    });
    final client = DshClient(DshConnection(Uri.parse('http://127.0.0.1:${server.port}')));
    addTearDown(client.close);
    final container = ProviderContainer(
      overrides: [
        accountProvider.overrideWith(_Account.new),
        settingsProvider.overrideWith(_Settings.new),
        activeConnectionProvider.overrideWithValue(AsyncData(HostConnection(client: client, isLocal: true))),
      ],
    );
    addTearDown(container.dispose);

    final resolve = container.read(deepSeekSpeechProvider);
    expect(await resolve(), isNull); // A negative probe stays cached until login.
    authenticated = true;
    (container.read(accountProvider.notifier) as _Account).setSignedIn(true);
    final speech = await resolve();
    expect(speech?.route, DeepSeekSpeechRoute.account);
    final globalVoice = await container.read(speechVoiceSettingsProvider.notifier).ready();
    await container.read(companionVoiceSettingsProvider.notifier).ready();
    final roomVoice = container.read(companionEffectiveVoiceProvider)!;
    expect(roomVoice.follow, isFalse);
    expect(roomVoice.source, CompanionVoiceSource.deepseek);
    expect((globalVoice.deepseekVoice, roomVoice.deepseekVoice), ('tide', 'tide'));
    expect(
      await speech!.synthesize('你好。', voice: roomVoice.deepseekVoice).expand((chunk) => chunk).toList(),
      [1, 2, 3, 4],
    );
    expect(voices, ['tide']);
    speech.close();

    authenticated = false;
    (container.read(accountProvider.notifier) as _Account).setSignedIn(false);
    expect(await resolve(), isNull);
  });

  test('a saved DeepSeek voice choice wins over the male default', () {
    final selected = CompanionVoiceSettings.fromPlain({'source': 'deepseek', 'deepseekVoice': 'stella'});
    expect(selected.deepseekVoice, 'stella');
  });

  group('DirectDeepSeekSpeech', () {
    test('TTS asks for PCM with the key and the voice, and streams the audio', () async {
      late http.Request seen;
      final client = MockClient.streaming((request, body) async {
        seen = http.Request(request.method, request.url)
          ..headers.addAll(request.headers)
          ..bodyBytes = await body.toBytes();
        return http.StreamedResponse(
          Stream.fromIterable([
            [1, 2, 3],
            [4, 5],
          ]),
          200,
        );
      });
      final speech = DirectDeepSeekSpeech('sk-test', client: () => client);
      final chunks = await speech.synthesize('你好', voice: 'tide').toList();
      expect(chunks, [
        [1, 2, 3],
        [4, 5],
      ]);
      expect(seen.url.toString(), 'https://api.deepseek.com/v1/tools/tts');
      expect(seen.headers['authorization'], 'Bearer sk-test');
      final body = jsonDecode(utf8.decode(seen.bodyBytes)) as Map;
      expect(body, {'text': '你好', 'voice_id': 'tide', 'format': 'pcm', 'filter_markdown': true});
    });

    test('an unknown voice falls back to tide', () async {
      late Map body;
      final client = MockClient((request) async {
        body = jsonDecode(request.body) as Map;
        return http.Response.bytes([0, 0], 200);
      });
      await DirectDeepSeekSpeech('k', client: () => client).synthesize('a', voice: 'nope').toList();
      expect(body['voice_id'], 'tide');
    });

    for (final (status, failure) in [
      (401, DeepSeekSpeechFailure.unauthorized),
      (402, DeepSeekSpeechFailure.insufficientBalance),
      (400, DeepSeekSpeechFailure.rejected),
      (429, DeepSeekSpeechFailure.rateLimited),
      (503, DeepSeekSpeechFailure.busy),
    ]) {
      test('HTTP $status is ${failure.name}, with the service\'s words and no key', () async {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {'message': 'reason $status'},
            }),
            status,
          ),
        );
        final speech = DirectDeepSeekSpeech('sk-secret', client: () => client);
        await expectLater(
          speech.synthesize('x').toList(),
          throwsA(
            isA<DeepSeekSpeechError>()
                .having((e) => e.failure, 'failure', failure)
                .having((e) => e.detail, 'detail', 'reason $status')
                .having((e) => e.toString(), 'text', isNot(contains('sk-secret'))),
          ),
        );
      });
    }

    test('ASR sends the WAV as multipart file and returns the text', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response.bytes(
          utf8.encode(jsonEncode({'request_id': 'r', 'text': ' 上海今天天气怎么样？ ', 'duration_ms': 3200})),
          200,
        );
      });
      final text = await DirectDeepSeekSpeech('sk-a', client: () => client).transcribe(Uint8List(100));
      expect(text, '上海今天天气怎么样？');
      expect(seen.url.path, '/v1/tools/asr');
      expect(seen.headers['content-type'], startsWith('multipart/form-data'));
      expect(seen.body, contains('name="file"; filename="speech.wav"'));
    });

    test('ASR refuses a recording over 8 MiB without asking', () async {
      var asked = false;
      final client = MockClient((_) async {
        asked = true;
        return http.Response('{}', 200);
      });
      await expectLater(
        DirectDeepSeekSpeech('k', client: () => client).transcribe(Uint8List(deepSeekAsrMaxBytes + 1)),
        throwsA(isA<DeepSeekSpeechError>().having((e) => e.failure, 'failure', DeepSeekSpeechFailure.tooLarge)),
      );
      expect(asked, isFalse);
    });
  });

  test('deepSeekWav wraps 24 kHz mono PCM16', () {
    final wav = deepSeekWav(Uint8List.fromList([1, 2, 3, 4, 5]));
    final data = ByteData.sublistView(wav);
    expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
    expect(data.getUint32(24, Endian.little), 24000);
    expect(data.getUint16(22, Endian.little), 1);
    expect(data.getUint32(40, Endian.little), 4); // An odd last byte is dropped.
    expect(wav.length, 48);
  });

  group('AccountThenKeySpeech', () {
    setUp(resetDeepSeekAccountRefusal);

    test('the account turned away before any audio: the key reads it, and every later request', () async {
      final account = FakeDeepSeek(fail: const DeepSeekSpeechError(DeepSeekSpeechFailure.signIn));
      final key = FakeDeepSeek();
      var keys = 0;
      final speech = AccountThenKeySpeech(account, () {
        keys++;
        return key;
      });
      expect(await speech.synthesize('你好').toList(), isNotEmpty);
      expect(await speech.transcribe(Uint8List(4)), '你好');
      expect(account.asked, ['你好']);
      expect(account.heard, isEmpty);
      expect(key.asked, ['你好']);
      expect(keys, 1);
      expect(account.closed, isFalse, reason: 'requests already on the account finish');
    });

    test('other failures are the account\'s own and are not retried with the key', () async {
      final account = FakeDeepSeek(fail: const DeepSeekSpeechError(DeepSeekSpeechFailure.insufficientBalance));
      final key = FakeDeepSeek();
      final speech = AccountThenKeySpeech(account, () => key);
      await expectLater(
        speech.synthesize('你好').toList(),
        throwsA(
          isA<DeepSeekSpeechError>().having((e) => e.failure, 'failure', DeepSeekSpeechFailure.insufficientBalance),
        ),
      );
      expect(key.asked, isEmpty);
    });
  });
}
