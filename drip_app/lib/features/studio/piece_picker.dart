import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/peek_carousel.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/slide_up_sheet.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/stylist.dart';
import '../outfits/outfit_controller.dart';
import '../outfits/shop_sheet.dart';
import '../profile/page_kit.dart';
import '../profile/wishlist.dart';
import 'colour_panel.dart';
import 'colour_theory.dart';
import 'piece_colours.dart';
import 'studio_controller.dart';
import 'studio_layouts.dart';

/// Where the picker's pieces come from.
enum PieceSource { saved, wardrobe, catalogue }

/// What the picker is open for: adding a piece of [category], or swapping the
/// piece under [swapKey] for another of its kind. [source] opens it on that
/// tab; [wholeFits] on the user's saved fits instead of single pieces.
class PickerRequest {
  const PickerRequest(
    this.category, {
    this.swapKey,
    this.source,
    this.wholeFits = false,
  });
  final String category;
  final String? swapKey;
  final PieceSource? source;
  final bool wholeFits;
}

/// The Studio's piece picker: a sheet up from the bottom with one big piece
/// in the middle and its neighbours peeking either side. Swipe through them;
/// the details and the button follow the one in focus. Pieces come from what
/// the user saved, their wardrobe, or all of Drip; saved fits can also go on
/// whole. It sits in a [SlideUpSheet].
class PiecePicker extends ConsumerStatefulWidget {
  const PiecePicker({
    super.key,
    required this.request,
    required this.onClose,
    required this.onWear,
    this.onWearFit,
  });

  final PickerRequest request;
  final VoidCallback onClose;

  /// Put on (or, if it's worn, take off) [piece] as a [category] piece.
  final void Function(String category, StudioPiece piece) onWear;

  /// Put a whole saved fit on the canvas.
  final void Function(Outfit fit)? onWearFit;

  static const categories = [
    ('TOPS', 'Tops'),
    ('BOTTOMS', 'Bottoms'),
    ('FOOTWEAR', 'Shoes'),
    ('ACCESSORIES', 'Extras'),
    ('OUTERWEAR', 'Layers'),
    ('DRESSES', 'Dresses'),
  ];

  static String label(String category) => categories
      .firstWhere((c) => c.$1 == category, orElse: () => (category, category))
      .$2;

  @override
  ConsumerState<PiecePicker> createState() => _PiecePickerState();
}

class _PiecePickerState extends ConsumerState<PiecePicker> {
  late String _category = baseCategory(widget.request.category);
  late bool _whole = widget.request.wholeFits;
  late PieceSource? _chosen = widget.request.source;
  StudioPiece? _focus;

  bool get _swapping => widget.request.swapKey != null;

  AsyncValue<List<StudioPiece>> _pieces(PieceSource source) => switch (source) {
    PieceSource.saved => ref.watch(savedStudioPiecesProvider(_category)),
    PieceSource.wardrobe => ref.watch(studioPiecesProvider((_category, true))),
    PieceSource.catalogue => ref.watch(
      studioPiecesProvider((_category, false)),
    ),
  };

  /// Until the user picks a tab: their wardrobe if they started from it,
  /// else their saved pieces, or all of Drip while they've saved none here.
  PieceSource _source() {
    final chosen = _chosen;
    if (chosen != null) return chosen;
    if (ref.watch(studioProvider).fromWardrobe) return PieceSource.wardrobe;
    final saved = ref.watch(savedStudioPiecesProvider(_category));
    return saved.value?.isEmpty ?? false
        ? PieceSource.catalogue
        : PieceSource.saved;
  }

  void _setCategory(String c) {
    setState(() {
      _whole = false;
      _category = c;
      _focus = null;
    });
  }

  void _setSource(PieceSource s) {
    setState(() {
      _chosen = s;
      if (s != PieceSource.saved) _whole = false;
      _focus = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final studio = ref.watch(studioProvider);
    final source = _source();
    final whole = _whole && source == PieceSource.saved;
    final pieces = _pieces(source);
    final worn = {
      for (final e in studio.worn.entries)
        if (baseCategory(e.key) == _category) e.value.id,
    };
    final startId = _swapping
        ? studio.worn[widget.request.swapKey]?.id
        : (worn.isEmpty ? null : worn.first);
    final label = PiecePicker.label(_category);
    final list = pieces.value ?? const <StudioPiece>[];
    final focus = list.contains(_focus)
        ? _focus
        : list.isEmpty
        ? null
        : list.firstWhere((p) => p.id == startId, orElse: () => list.first);

    return Column(
      children: [
        _Header(
          title: whole
              ? 'Wear a saved fit'
              : _swapping
              ? 'Swap ${label.toLowerCase()}'
              : 'Add ${label.toLowerCase()}',
          onClose: widget.onClose,
        ),
        TextTabs(
          labels: const ['Saved', 'Wardrobe', 'Catalogue'],
          index: source.index,
          onChanged: (i) => _setSource(PieceSource.values[i]),
        ),
        if (!_swapping)
          PillRow(
            children: [
              if (source == PieceSource.saved && widget.onWearFit != null)
                ChoicePill(
                  'Whole fits',
                  selected: whole,
                  onTap: () => setState(() => _whole = true),
                ),
              for (final (id, name) in PiecePicker.categories)
                ChoicePill(
                  name,
                  selected: !whole && id == _category,
                  onTap: () => _setCategory(id),
                ),
            ],
          ),
        if (whole)
          Expanded(child: _WholeFits(onWear: widget.onWearFit!))
        else ...[
          Expanded(
            child: pieces.when(
              loading: () => const _CarouselSkeleton(),
              error: (_, _) => _Message(
                "Couldn't load ${label.toLowerCase()}",
                action: 'Try again',
                onAction: () => source == PieceSource.saved
                    ? ref.invalidate(savedStudioPiecesProvider(_category))
                    : ref.invalidate(
                        studioPiecesProvider((
                          _category,
                          source == PieceSource.wardrobe,
                        )),
                      ),
              ),
              data: (list) => list.isEmpty
                  ? _empty(source, label.toLowerCase())
                  : PeekCarousel(
                      key: ValueKey('$_category-${source.name}'),
                      count: list.length,
                      initial: list.indexOf(focus!),
                      onFocus: (i) => setState(() => _focus = list[i]),
                      onTapFocused: (i) => widget.onWear(_category, list[i]),
                      semanticLabel: (i) => worn.contains(list[i].id)
                          ? '${list[i].name}, on the canvas'
                          : list[i].name,
                      itemBuilder: (context, i) => PieceCard(
                        image: list[i].image,
                        semanticLabel: list[i].name,
                        highlighted: worn.contains(list[i].id),
                      ),
                    ),
            ),
          ),
          if (focus != null)
            AnimatedSwitcher(
              duration: Motion.dur(context, Motion.quick),
              child: _Details(
                key: ValueKey(focus.id),
                piece: focus,
                source: source,
                category: _category,
                swapKey: widget.request.swapKey,
                worn: worn.contains(focus.id),
                onWear: () => widget.onWear(_category, focus),
              ),
            ),
        ],
      ],
    );
  }

  Widget _empty(PieceSource source, String what) => switch (source) {
    PieceSource.saved => _Message(
      'No saved $what yet',
      body: 'Save a fit in the Scroll and its pieces show up here.',
      action: 'Look in the catalogue',
      onAction: () => _setSource(PieceSource.catalogue),
    ),
    PieceSource.wardrobe => _Message(
      'No $what in your wardrobe yet',
      body: 'Snap one you own and it lands here, cut out and ready.',
      action: 'Snap a piece',
      onAction: () => context.push('/wardrobe/capture'),
    ),
    PieceSource.catalogue => _Message('No $what in the catalogue yet'),
  };
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.onClose});
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(kGutter, 8, 6, 0),
      child: Column(
        children: [
          const SheetHandle(),
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(19, weight: FontWeight.w800),
                ),
              ),
              IconAction(Icons.close_rounded, label: 'Close', onTap: onClose),
            ],
          ),
        ],
      ),
    );
  }
}

/// The piece in focus: its name, store and price, whether its colour helps
/// the fit, and what can be done with it.
class _Details extends ConsumerWidget {
  const _Details({
    super.key,
    required this.piece,
    required this.source,
    required this.category,
    required this.swapKey,
    required this.worn,
    required this.onWear,
  });
  final StudioPiece piece;
  final PieceSource source;
  final String category;
  final String? swapKey;
  final bool worn;
  final VoidCallback onWear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final links = ref.watch(pieceLinksProvider);
    final link =
        piece.buyUrl ?? links[piece.image] ?? links[piece.name.toLowerCase()];
    final store = piece.brand ?? '';
    final color = colourOf(piece, ref.watch(pieceColoursProvider));
    final rest = [
      for (final (key, c) in ref.watch(canvasColoursProvider))
        if (key != swapKey && !(worn && baseCategory(key) == category)) c,
    ];
    final mine = ref.watch(myColoursProvider).colours;
    String? hint;
    if (color != null && rest.isNotEmpty) {
      final read = readColours([...rest, color]);
      hint = read.works
          ? suits(color, mine)
                ? '${read.line}, and it suits you'
                : read.line
          : read.line;
    } else if (color != null && suits(color, mine)) {
      hint = 'One of your colours';
    }
    final fromDrip = source != PieceSource.wardrobe && !piece.fromWardrobe;
    final wanted = fromDrip && ref.watch(wantedProvider(piece.id));

    return Padding(
      padding: const EdgeInsets.fromLTRB(kGutter, 4, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      piece.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.manrope(16, weight: FontWeight.w800),
                    ),
                    if (store.isNotEmpty || piece.price > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text.rich(
                          TextSpan(
                            style: AppText.manrope(13, color: AppColors.muted),
                            children: [
                              if (store.isNotEmpty) TextSpan(text: store),
                              if (store.isNotEmpty && piece.price > 0)
                                const TextSpan(text: '  '),
                              if (piece.price > 0)
                                TextSpan(
                                  text: formatPrice(piece.price),
                                  style: AppText.mono(
                                    13,
                                    color: AppColors.cream,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (fromDrip)
                IconAction(
                  wanted
                      ? Icons.card_giftcard_rounded
                      : Icons.card_giftcard_outlined,
                  label: wanted
                      ? 'On your wishlist. Tap to take it off'
                      : 'Add to your wishlist',
                  color: wanted ? AppColors.cyan : null,
                  onTap: () => toggleWant(context, ref, piece.id),
                ),
              if (link != null)
                IconAction(
                  Icons.north_east_rounded,
                  label: 'See it in the store',
                  onTap: () => openStoreLink(context, link, store: store),
                ),
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 12, 0),
              child: Row(
                children: [
                  Swatch(color!, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.manrope(13, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PillButton(
              worn
                  ? 'Take it off'
                  : swapKey != null
                  ? 'Swap it in'
                  : 'Put it on',
              kind: worn ? PillKind.quiet : PillKind.accent,
              expand: true,
              onTap: onWear,
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's saved and liked fits; tapping one puts all of it on.
class _WholeFits extends ConsumerWidget {
  const _WholeFits({required this.onWear});
  final void Function(Outfit fit) onWear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    return library.when(
      loading: () => const _CarouselSkeleton(),
      error: (_, _) => _Message(
        "Couldn't load your saved fits",
        action: 'Try again',
        onAction: () => ref.invalidate(libraryProvider),
      ),
      data: (lib) {
        final seen = <String>{};
        final fits = [
          for (final f in [...lib.saved, ...lib.liked])
            if (seen.add(f.id) && wornOfOutfit(f).isNotEmpty) f,
        ];
        if (fits.isEmpty) {
          return const _Message(
            'No saved fits to start from',
            body: "Save one in the Scroll, then come back and make it yours.",
          );
        }
        return LayoutBuilder(
          builder: (context, box) => GridView.builder(
            padding: const EdgeInsets.fromLTRB(kGutter, 8, kGutter, 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columnsFor(box.maxWidth, tile: 130),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.72,
            ),
            itemCount: fits.length,
            itemBuilder: (context, i) => Tap(
              onTap: () => onWear(fits[i]),
              semanticLabel: 'Put on ${fits[i].title}',
              child: FitPicture.of(fits[i]),
            ),
          ),
        );
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.title, {this.body, this.action, this.onAction});
  final String title;
  final String? body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.manrope(17, weight: FontWeight.w800),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: AppText.manrope(
                  14,
                  color: AppColors.muted,
                  lineHeight: 20,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              PillButton(action!, onTap: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class _CarouselSkeleton extends StatelessWidget {
  const _CarouselSkeleton();

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: LayoutBuilder(
        builder: (context, c) => Center(
          child: Skeleton(
            width: c.maxWidth * 0.62 - 12,
            height: c.maxHeight - 12,
            radius: 24,
          ),
        ),
      ),
    );
  }
}
