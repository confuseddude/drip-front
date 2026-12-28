/// Why a picture or a model didn't happen (the server's `errorCode`), as a
/// person would say it, and what's worth doing about it.
enum TryOnFix { again, newPhoto, none }

(String, TryOnFix) whyNot(String? code) => switch (code) {
  'photo_no_person' ||
  'no_photo' => ("We couldn't see you in your photo.", TryOnFix.newPhoto),
  'photo_many_people' => (
    'There were other people in your photo. It has to be just you.',
    TryOnFix.newPhoto,
  ),
  'photo_not_adult' => (
    "Try-ons are for adults, and we couldn't be sure from that photo.",
    TryOnFix.newPhoto,
  ),
  'photo_not_dressed' => (
    'We need a photo of you in everyday clothes.',
    TryOnFix.newPhoto,
  ),
  'not_everyday_wear' => (
    "Try-ons are for everyday clothes, so this one can't be worn.",
    TryOnFix.none,
  ),
  'outfit_gone' => ("These pieces aren't on Drip any more.", TryOnFix.none),
  'source_gone' => ('The picture it started from was deleted.', TryOnFix.none),
  'blocked' => (
    'The picture maker turned this one down. A different fit will work.',
    TryOnFix.none,
  ),
  'busy' => ("It's busy right now. Give it a minute.", TryOnFix.again),
  _ => ('Something broke on our side.', TryOnFix.again),
};

/// How long a picture takes (26 s measured).
const aboutHowLong = 'About half a minute';

/// Taking one out of the queue, or deleting it, went wrong.
String couldNotRemove(String? code, String otherwise) => code == 'running'
    ? "It's being made right now. Delete it in a few seconds."
    : otherwise;
