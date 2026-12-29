import 'dart:typed_data';

import '../api/api_client.dart';
import '../mock/mock_content.dart';
import '../models/tryon.dart';

/// A page of the user's try-ons, newest first.
typedef TryOnPage = ({
  List<TryOnJob> items,
  String? nextCursor,
  TryOnAllowance? allowance,
});

/// The user wearing fits: their photos, their model, the queue (`/me/model`,
/// `/gen`). Refusals carry a code on [ApiException.code]: `no_photo`,
/// `consent_required`, `quota`, `queue_full`, `plan_required`.
abstract interface class TryOnRepository {
  Future<void> giveConsent();

  /// Uploads one photo of the user for their model. Private to them.
  Future<void> addPhoto(Uint8List bytes, {required String contentType});
  Future<UserModel> buildModel();
  Future<UserModel> model();

  /// Removes the model, the source photos and the consent.
  Future<void> deleteModel();

  Future<TryOnJob> start(TryOnRequest request);
  Future<TryOnJob> job(String id);
  Future<TryOnPage> list({String? cursor, int limit = 30});

  /// Cancels a waiting job (the credit comes back) or deletes a picture.
  Future<void> remove(String id);

  /// "Tell me when" on a plan that isn't on sale yet.
  Future<void> planInterest(String planId);
}

class ApiTryOnRepository implements TryOnRepository {
  ApiTryOnRepository(this._api);
  final ApiClient _api;

  static Map<String, dynamic> _map(Object? v) =>
      (v as Map).cast<String, dynamic>();

  @override
  Future<void> giveConsent() =>
      _api.post('/me/gen-consent', {'adult': true, 'ownPhotos': true});

  @override
  Future<void> addPhoto(Uint8List bytes, {required String contentType}) async {
    final slot = _map(
      await _api.post('/me/avatar/upload-url', {'contentType': contentType}),
    );
    await _api.upload(
      slot['uploadUrl'] as String,
      bytes,
      contentType: contentType,
    );
    await _api.post('/me/avatar', {'path': slot['path']});
  }

  @override
  Future<UserModel> buildModel() async =>
      UserModel.fromJson(await _api.post('/me/model'));

  @override
  Future<UserModel> model() async =>
      UserModel.fromJson(await _api.get('/me/model'));

  @override
  Future<void> deleteModel() => _api.delete('/me/model');

  @override
  Future<TryOnJob> start(TryOnRequest request) async =>
      TryOnJob.fromJson(_map(await _api.post('/gen', request.toJson())));

  @override
  Future<TryOnJob> job(String id) async =>
      TryOnJob.fromJson(_map(await _api.get('/gen/$id')));

  @override
  Future<TryOnPage> list({String? cursor, int limit = 30}) async {
    final json = _map(
      await _api.get('/gen', query: {'limit': '$limit', 'cursor': ?cursor}),
    );
    return (
      items: [
        for (final j in (json['items'] as List?) ?? const [])
          if (j is Map) TryOnJob.fromJson(j.cast<String, dynamic>()),
      ],
      nextCursor: json['nextCursor'] as String?,
      allowance: TryOnAllowance.fromJson(json['tryOns']),
    );
  }

  @override
  Future<void> remove(String id) => _api.delete('/gen/$id');

  @override
  Future<void> planInterest(String planId) =>
      _api.post('/me/plan-interest', {'plan': planId});
}

/// In-memory queue for tests: each poll moves a job one step on.
class MockTryOnRepository implements TryOnRepository {
  MockTryOnRepository({
    this.consented = true,
    this.photos = 1,
    this.limit = 3,
    UserModel? model,
  }) : _model =
           model ??
           const UserModel(
             status: 'ready',
             imageUrl: 'assets/images/builder_model.jpg',
             photoCount: 1,
           );

  bool consented;
  int photos;
  int limit;
  int used = 0;
  UserModel _model;
  final List<TryOnJob> jobs = [];
  final List<String> interest = [];

  /// Set to make the next [start] fail this way.
  ApiException? nextError;

  @override
  Future<void> giveConsent() async => consented = true;

  @override
  Future<void> addPhoto(Uint8List bytes, {required String contentType}) async =>
      photos++;

  @override
  Future<UserModel> buildModel() async => _model = UserModel(
    status: 'ready',
    imageUrl: 'assets/images/builder_model.jpg',
    photoCount: photos,
  );

  @override
  Future<UserModel> model() async => _model;

  @override
  Future<void> deleteModel() async {
    _model = const UserModel();
    photos = 0;
    consented = false;
  }

  @override
  Future<TryOnJob> start(TryOnRequest request) async {
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
    if (!consented) {
      throw const ApiException(403, 'Say yes first', code: 'consent_required');
    }
    if (photos == 0) {
      throw const ApiException(409, 'Add a photo first', code: 'no_photo');
    }
    if (used >= limit) {
      throw const ApiException(429, 'No try-ons left', code: 'quota');
    }
    used++;
    final job = TryOnJob(
      id: 'gen_${jobs.length + 1}',
      status: TryOnStatus.queued,
      kind: request.toJson()['kind'] as String,
      fitId: request.fitId,
      userFitId: request.userFitId,
      garmentIds: request.garmentIds,
      sceneId: request.sceneId,
      title: request.title,
      outfitImage: request.image,
      createdAt: DateTime(2026, 12, 28),
      position: 1,
    );
    jobs.insert(0, job);
    return job;
  }

  @override
  Future<TryOnJob> job(String id) async {
    final i = jobs.indexWhere((j) => j.id == id);
    if (i < 0) throw const ApiException(404, 'Not found');
    final j = jobs[i];
    if (j.isFinished) return j;
    final running = j.status == TryOnStatus.running;
    return jobs[i] = TryOnJob(
      id: j.id,
      status: running ? TryOnStatus.done : TryOnStatus.running,
      fitId: j.fitId,
      userFitId: j.userFitId,
      garmentIds: j.garmentIds,
      sceneId: j.sceneId,
      title: j.title,
      outfitImage: j.outfitImage,
      createdAt: j.createdAt,
      outputUrl: running ? MockContent.shootResult : null,
    );
  }

  @override
  Future<TryOnPage> list({String? cursor, int limit = 30}) async => (
    items: [...jobs],
    nextCursor: null,
    allowance: TryOnAllowance(used: used, limit: this.limit),
  );

  @override
  Future<void> remove(String id) async => jobs.removeWhere((j) => j.id == id);

  @override
  Future<void> planInterest(String planId) async => interest.add(planId);
}
