import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/outfit.dart';

class BagLine {
  const BagLine({
    required this.name,
    required this.subtitle,
    required this.price,
    this.url,
    this.image,
    this.store = '',
  });

  /// A fit's piece, with the way to its shop.
  factory BagLine.piece(OutfitPiece p) => BagLine(
    name: p.name,
    subtitle: p.brand.isEmpty
        ? '${p.slot[0]}${p.slot.substring(1).toLowerCase()}'
        : p.brand,
    price: p.price,
    url: p.buyUrl,
    image: p.imageSmall ?? p.image,
    store: p.brand,
  );
  final String name;
  final String subtitle;
  final int price;
  final String? url;
  final String? image;
  final String store;
}

/// The shop list: pieces the user means to buy. Drip sells nothing itself, so
/// each one opens at its own shop.
class BagController extends Notifier<List<BagLine>> {
  @override
  List<BagLine> build() => const [];

  bool contains(String name) => state.any((l) => l.name == name);

  /// Adds [lines], skipping ones already in the bag. Returns how many were added.
  int addAll(Iterable<BagLine> lines) {
    final fresh = [
      for (final l in lines)
        if (!contains(l.name)) l,
    ];
    if (fresh.isNotEmpty) state = [...state, ...fresh];
    return fresh.length;
  }

  void remove(String name) => state = [
    for (final l in state)
      if (l.name != name) l,
  ];

  void clear() => state = const [];

  int get total => state.fold(0, (s, l) => s + l.price);
}

final bagProvider = NotifierProvider<BagController, List<BagLine>>(
  BagController.new,
);
