import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/models/meta.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drip opened with no signal: the lists the whole app needs come in by
/// themselves once there is one.
void main() {
  Future<int> triesAfter(WidgetTester t, int status) async {
    final repo = _Flaky(status);
    final c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [accountRepositoryProvider.overrideWithValue(repo)],
    );
    c.listen(metaProvider, (_, _) {}, onError: (_, _) {});
    await t.pump(const Duration(seconds: 1));
    expect(c.read(metaProvider).hasError, isTrue);
    await t.pump(askAgainAfter);
    await t.pump(const Duration(seconds: 1));
    if (repo.tries > 1) expect(c.read(metaProvider).hasValue, isTrue);
    c.dispose();
    return repo.tries;
  }

  testWidgets('offline, then back: asked again', (t) async {
    expect(await triesAfter(t, 0), 2);
  });
  testWidgets('server down, then up: asked again', (t) async {
    expect(await triesAfter(t, 503), 2);
  });
  testWidgets('a refusal is not repeated', (t) async {
    expect(await triesAfter(t, 403), 1);
  });
}

class _Flaky extends MockAccountRepository {
  _Flaky(this.status);
  final int status;
  int tries = 0;
  @override
  Future<AppMeta> meta() async {
    if (++tries == 1) throw ApiException(status, 'no');
    return super.meta();
  }
}
