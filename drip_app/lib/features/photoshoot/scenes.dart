/// Pictures of the photo studio's places, by the scene id in
/// `GET /meta.scenes`. A scene the server adds before the app has a picture
/// for it still shows, without one.
const _pictured = {
  'studio',
  'golden-hour',
  'neon-street',
  'cafe',
  'rooftop',
  'campus',
  'gallery',
  'monsoon',
  'film-flash',
  'poolside-evening',
};

String? sceneImage(String? id) =>
    _pictured.contains(id) ? 'assets/scenes/$id.webp' : null;
