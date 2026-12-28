import 'package:flutter/painting.dart';

import '../../data/models/outfit.dart';

/// Something to get dressed for. Home lists these; tapping one opens the
/// Scroll on fits that suit it.
///
/// Suitability is the fit's formality (1 casual … 5 formal, set on every
/// banked fit) falling inside [minFormality]..[maxFormality]. The server
/// filters `/scroll?occasion=` itself; this is the check behind it.
class Occasion {
  const Occasion(
    this.id,
    this.label,
    this.line,
    this.minFormality,
    this.maxFormality,
    this.tint, {
    this.image,
    this.credit,
  });

  final String id;
  final String label;

  /// A short line under the name.
  final String line;
  final int minFormality;
  final int maxFormality;

  /// The card's colour: behind the photo while it loads, and the whole card
  /// if there's no photo.
  final Color tint;

  /// Background photo: an asset (`assets/occasions/<id>.webp`) or a URL.
  /// Swap the file to change it; nothing else references it.
  final String? image;

  /// Who took [image] (Pexels, free licence; credit is courtesy).
  final String? credit;

  bool suits(Outfit o) {
    final f = o.formality;
    return f != null && f >= minFormality && f <= maxFormality;
  }
}

abstract final class Occasions {
  static const all = [
    Occasion(
      'date-night',
      'Date night',
      'Dinner, drinks, a little shine',
      2,
      4,
      Color(0xFF5A2A4F),
      image: 'assets/occasions/date-night.webp',
      credit: 'Wesley Davi / Pexels',
    ),
    Occasion(
      'concert',
      'Concerts',
      'Loud, sweaty, unforgettable',
      1,
      3,
      Color(0xFF1F2C5C),
      image: 'assets/occasions/concert.webp',
      credit: 'Vizi Kata / Pexels',
    ),
    Occasion(
      'late-night-dinner',
      'Late-night dinner',
      'Low light, sharp lines',
      3,
      4,
      Color(0xFF3B2A1E),
      image: 'assets/occasions/late-night-dinner.webp',
      credit: 'Bianca Jelezniac / Pexels',
    ),
    Occasion(
      'university',
      'University',
      'Lectures to the canteen',
      1,
      2,
      Color(0xFF24513A),
      image: 'assets/occasions/university.webp',
      credit: 'Daiatreilang Synnah / Pexels',
    ),
    Occasion(
      'parties',
      'Parties',
      'House parties and birthdays',
      1,
      3,
      Color(0xFF6B1F2A),
      image: 'assets/occasions/parties.webp',
      credit: 'MART PRODUCTION / Pexels',
    ),
    Occasion(
      'clubs',
      'Clubs',
      'Dark rooms, bright fits',
      2,
      4,
      Color(0xFF14161F),
      image: 'assets/occasions/clubs.webp',
      credit: 'Jos Peñarán / Pexels',
    ),
    Occasion(
      'picnics',
      'Picnics',
      'Sun, grass, easy layers',
      1,
      2,
      Color(0xFF6B7048),
      image: 'assets/occasions/picnics.webp',
      credit: 'Lucas Agustín / Pexels',
    ),
    Occasion(
      'derbies',
      'Derbies',
      'Race day, dressed up',
      4,
      5,
      Color(0xFF2F4BD6),
      image: 'assets/occasions/derbies.webp',
      credit: 'Anya Juárez Tenorio / Pexels',
    ),
    Occasion(
      'golf',
      'Golf',
      'Clubhouse-ready',
      2,
      3,
      Color(0xFF2E5D3A),
      image: 'assets/occasions/golf.webp',
      credit: 'Anthony / Pexels',
    ),
    Occasion(
      'sports',
      'Sports',
      'Match day and the stands',
      1,
      2,
      Color(0xFFD2601F),
      image: 'assets/occasions/sports.webp',
      credit: 'Ajay Parab / Pexels',
    ),
    Occasion(
      'family-events',
      'Family events',
      'Smart enough for everyone',
      2,
      4,
      Color(0xFF8A6E4B),
      image: 'assets/occasions/family-events.webp',
      credit: 'Yan Krukau / Pexels',
    ),
    Occasion(
      'wedding',
      'Weddings',
      'The big day, your best fit',
      4,
      5,
      Color(0xFF7A5C2E),
      image: 'assets/occasions/wedding.webp',
      credit: 'Milan Vekariya / Pexels',
    ),
  ];

  /// [all], with the ones in [picked] first (in their usual order).
  static List<Occasion> pickedFirst(Set<String> picked) => [
    for (final o in all)
      if (picked.contains(o.id)) o,
    for (final o in all)
      if (!picked.contains(o.id)) o,
  ];

  static Occasion? byId(String? id) {
    for (final o in all) {
      if (o.id == id) return o;
    }
    return null;
  }
}
