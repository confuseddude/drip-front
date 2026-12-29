import 'user.dart';

/// What happened (`ActivityItem.type`).
enum ActivityType {
  newFit,
  liked,
  followed,
  followRequest,
  followAccepted,
  milestone,

  /// Something a newer server sends that this build doesn't know.
  other;

  static ActivityType parse(Object? v) => switch (v) {
    'new_fit' => newFit,
    'liked' => liked,
    'followed' => followed,
    'follow_request' => followRequest,
    'follow_accepted' => followAccepted,
    'milestone' => milestone,
    _ => other,
  };
}

/// One line of the activity list (`GET /activity`).
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.type,
    this.createdAt,
    this.isRead = false,
    this.actor,
    this.fitId,
    this.fitImage,
    this.requestPending = false,
    this.data = const {},
  });

  final String id;
  final ActivityType type;
  final DateTime? createdAt;
  final bool isRead;

  /// Who did it; null for the user's own milestones.
  final DripUser? actor;
  final String? fitId;
  final String? fitImage;

  /// A follow request still waiting for an answer.
  final bool requestPending;
  final Map<String, dynamic> data;

  ActivityItem copyWith({bool? isRead, bool? requestPending}) => ActivityItem(
    id: id,
    type: type,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
    actor: actor,
    fitId: fitId,
    fitImage: fitImage,
    requestPending: requestPending ?? this.requestPending,
    data: data,
  );

  factory ActivityItem.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final fit = json['fit'];
    final type = ActivityType.parse(json['type']);
    return ActivityItem(
      id: '${json['id']}',
      type: type,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      isRead: json['read'] as bool? ?? false,
      actor: actor is Map
          ? DripUser.fromJson(actor.cast<String, dynamic>())
          : null,
      fitId: fit is Map ? fit['id'] as String? : null,
      fitImage: fit is Map ? fit['image'] as String? : null,
      requestPending: json['requestPending'] as bool? ?? false,
      data: (json['data'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }
}
