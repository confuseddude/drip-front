/// One line under the bell on Home (`GET /activity`), already in words.
class Notice {
  const Notice({
    required this.id,
    required this.text,
    this.at,
    this.read = false,
    this.avatar,
    this.image,
    this.path,
  });

  final String id;
  final String text;
  final DateTime? at;
  final bool read;

  /// Who did it.
  final String? avatar;

  /// The fit it's about.
  final String? image;

  /// Where tapping it goes.
  final String? path;

  /// Null for something this build can't put into words.
  static Notice? fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final fit = json['fit'];
    final username = actor is Map ? actor['username'] as String? : null;
    final display = actor is Map ? actor['displayName'] as String? : null;
    final who = (display?.trim().isNotEmpty ?? false)
        ? display!.trim()
        : username == null
        ? null
        : '@$username';
    final fitId = fit is Map ? fit['id'] as String? : null;
    final data = json['data'];
    final said = data is Map ? data['text'] : null;
    final (text, path) = switch (json['type']) {
      'new_fit' when who != null => (
        '$who put up a new fit',
        fitId == null ? null : '/outfit/$fitId',
      ),
      'liked' when who != null => (
        '$who liked your fit',
        fitId == null ? null : '/outfit/$fitId',
      ),
      'followed' when who != null => (
        '$who follows you now',
        username == null ? null : '/u/$username',
      ),
      'follow_request' when who != null => (
        '$who wants to follow you',
        '/activity',
      ),
      'follow_accepted' when who != null => (
        '$who said yes. You follow them now',
        username == null ? null : '/u/$username',
      ),
      'milestone' when said is String && said.isNotEmpty => (
        said,
        fitId == null ? null : '/outfit/$fitId',
      ),
      _ => (null, null),
    };
    if (text == null) return null;
    return Notice(
      id: '${json['id']}',
      text: text,
      at: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      read: json['read'] as bool? ?? false,
      avatar: actor is Map ? actor['avatarUrl'] as String? : null,
      image: fit is Map ? fit['image'] as String? : null,
      path: path,
    );
  }
}
