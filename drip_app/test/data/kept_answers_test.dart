import 'dart:convert';
import 'dart:io';

import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/api/kept_answers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

/// A session token for [who], as far as the app reads it.
String _tokenOf(String who) =>
    'h.${base64Url.encode(utf8.encode(jsonEncode({'sub': who})))}.s';

class _Session extends FakeAuthRepository {
  _Session(this.who) : super(signedIn: true);
  String who;
  @override
  String? get accessToken => _tokenOf(who);
}

void main() {
  late KeptAnswers kept;
  late _Session session;
  late List<String> asked;
  late Object Function(http.Request) answer;

  ApiClient client() => ApiClient(
    baseUrl: 'https://api.test',
    auth: session,
    kept: kept,
    client: MockClient((req) async {
      asked.add('${req.method} ${req.url.path}');
      return http.Response(jsonEncode(answer(req)), 200);
    }),
  );

  setUp(() {
    kept = KeptAnswers.memory();
    session = _Session('ana');
    asked = [];
    answer = (_) => {'n': 1};
  });

  test('the next launch shows the last answer, then the new one', () async {
    expect(await client().get('/me'), {'n': 1});

    answer = (_) => {'n': 2};
    final next = client();
    final news = next.renewed.first;
    expect(await next.get('/me'), {'n': 1}, reason: 'at once, from the phone');
    expect(await news, '/me');
    expect(await next.get('/me'), {'n': 2});
    expect(asked.length, 2, reason: 'the new answer was not fetched twice');
    // Pulling to refresh asks the server.
    answer = (_) => {'n': 3};
    expect(await next.get('/me'), {'n': 3});
  });

  test('says nothing when the answer is the same', () async {
    await client().get('/me');
    final next = client();
    var told = 0;
    next.renewed.listen((_) => told++);
    await next.get('/me');
    await pumpEventQueue();
    expect(asked.length, 2);
    expect(told, 0);
  });

  test('offline, the last answer stays', () async {
    await client().get('/me');
    answer = (_) => throw http.ClientException('offline');
    final next = client();
    expect(await next.get('/me'), {'n': 1});
    await pumpEventQueue();
    expect(await client().get('/me'), {'n': 1});
  });

  test("never shows one account another's", () async {
    await client().get('/me');
    session.who = 'ben';
    answer = (_) => {'n': 2};
    expect(await client().get('/me'), {'n': 2});
  });

  test('a change drops the answers it touches, and only those', () async {
    final first = client();
    await first.get('/me');
    await first.get('/studio');
    await first.put('/outfits/f1/like');
    answer = (_) => {'n': 2};
    final next = client();
    expect(await next.get('/studio'), {'n': 2});
    expect(await next.get('/me'), {'n': 1});
    await first.post('/outfits/f1/signal', {'action': 'open'});
    expect(await client().get('/studio'), {'n': 2});
  });

  test('an answer asked for before a change is not believed', () async {
    await client().get('/studio');
    final next = client();
    final news = next.renewed.first;
    // The old list is on screen; its replacement is on the way when the user
    // likes something.
    await next.get('/studio');
    await next.put('/outfits/f1/like');
    expect(await news, '/studio');
    answer = (_) => {'n': 'after the like'};
    expect(await next.get('/studio'), {'n': 'after the like'});
  });

  test('only first pages are kept, and never the feed', () {
    expect(KeptAnswers.keeps('/activity', const {}), isTrue);
    expect(KeptAnswers.keeps('/activity', const {'cursor': '9'}), isFalse);
    expect(
      KeptAnswers.keeps('/studio/pieces', const {'source': 'catalog'}),
      isTrue,
    );
    expect(
      KeptAnswers.keeps('/studio/pieces', const {'source': 'wardrobe'}),
      isFalse,
    );
    expect(KeptAnswers.keeps('/scroll', null), isFalse);
  });

  test('survives a restart, forgets on sign-out, shrugs off damage', () async {
    final dir = await Directory.systemTemp.createTemp('drip_kept');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/answers.json');
    final key = KeptAnswers.key('ana', '/me', null);

    final one = KeptAnswers(file)..put(key, '{"n":1}');
    await one.flush();
    final two = KeptAnswers(file);
    await two.load();
    expect(two.read(key), '{"n":1}');

    await two.clear();
    expect(two.read(key), isNull);
    expect(await file.exists(), isFalse);

    await file.writeAsString('{"ana /me?": {"at": 1');
    final three = KeptAnswers(file);
    await three.load();
    expect(three.read(key), isNull);
  });

  test('links to private pictures are not kept past their hour', () async {
    final dir = await Directory.systemTemp.createTemp('drip_kept');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/answers.json');
    final then = DateTime.now()
        .subtract(const Duration(hours: 2))
        .millisecondsSinceEpoch;
    await file.writeAsString(
      jsonEncode({
        'ana /me?': {'at': then, 'body': '{"n":1}'},
        'ana /wardrobe/items?': {
          'at': then,
          'body': '{"image":"https://x.test/a?X-Goog-Signature=1"}',
        },
      }),
    );
    final k = KeptAnswers(file);
    await k.load();
    expect(k.read('ana /me?'), isNotNull);
    expect(k.read('ana /wardrobe/items?'), isNull);
  });
}
