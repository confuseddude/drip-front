import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/stylist.dart';
import '../profile/colour_theory_profile_screen.dart';
import '../profile/page_kit.dart';
import '../social/social_controller.dart';
import 'colour_theory.dart';
import 'piece_colours.dart';
import 'studio_controller.dart';
import 'studio_layouts.dart';

/// The wearer's own colours: their season's palette, else the colours they
/// said they like. Empty when neither is known.
typedef MyColours = ({List<Color> colours, String? season});

final myColoursProvider = Provider<MyColours>((ref) {
  final id = ref.watch(mySeasonIdProvider);
  final seasons = id == null
      ? null
      : ref.watch(colourSeasonsProvider).value ?? const [];
  for (final s in seasons ?? const []) {
    if (s.id == id) return (colours: s.palette, season: s.name);
  }
  return (
    colours: ref.watch(myProfileProvider).value?.palette ?? const [],
    season: null,
  );
});

/// The canvas's colours, in the order of its pieces, with the key of each.
final canvasColoursProvider = Provider<List<(String, Color)>>((ref) {
  final worn = ref.watch(studioProvider.select((s) => s.worn));
  final read = ref.watch(pieceColoursProvider);
  return [
    for (final e in worn.entries)
      if (colourOf(e.value, read) case final Color c) (e.key, c),
  ];
});

/// The slot to work on: the piece holding the fit back, else the first thing
/// it's missing.
({String category, String? swapKey})? slotToImprove(
  Map<String, StudioPiece> worn,
  List<(String, Color)> colours,
) {
  final bad = weakest([for (final c in colours) c.$2]);
  if (bad != null) {
    final key = colours[bad].$1;
    return (category: baseCategory(key), swapKey: key);
  }
  final missing = FitLayouts.plan(worn).missing;
  if (missing.isNotEmpty) {
    return (category: categoryForLayoutSlot(missing.first.slot), swapKey: null);
  }
  return (category: 'ACCESSORIES', swapKey: null);
}

/// Pieces for a slot that would sit best with the rest of the canvas and the
/// wearer's colours, best first. Only pieces whose colour is known.
final betterPiecesProvider = FutureProvider.autoDispose
    .family<List<StudioPiece>, ({String category, String? swapKey})>((
      ref,
      slot,
    ) async {
      final all = await ref.watch(
        studioPiecesProvider((slot.category, false)).future,
      );
      final rest = [
        for (final (key, c) in ref.watch(canvasColoursProvider))
          if (key != slot.swapKey) c,
      ];
      final mine = ref.watch(myColoursProvider).colours;
      final worn = {
        for (final p in ref.watch(studioProvider.select((s) => s.worn)).values)
          p.id,
      };
      final scored = <(StudioPiece, double)>[
        for (final p in all)
          if (!worn.contains(p.id))
            if (colourOf(p, const {}) case final Color c)
              (p, fitness(c, worn: rest, mine: mine)),
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      return [
        for (final (p, s) in scored.take(10))
          if (s >= 0.6) p,
      ];
    });

/// The one line under the canvas: the fit's colours and how they're getting
/// on. Tap for the why.
class ColourLine extends ConsumerWidget {
  const ColourLine({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colours = ref.watch(canvasColoursProvider);
    final read = readColours([for (final c in colours) c.$2]);
    return Tap(
      onTap: onTap,
      semanticLabel: 'Colour help. ${read.line}',
      scale: 0.99,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (colours.isEmpty)
              const Icon(
                Icons.palette_outlined,
                size: 21,
                color: AppColors.muted,
              )
            else
              SizedBox(
                width: 20 + 13.0 * (colours.take(5).length - 1),
                height: 22,
                child: Stack(
                  children: [
                    for (final (i, c) in colours.take(5).indexed)
                      Positioned(left: i * 13.0, child: Swatch(c.$2, size: 20)),
                  ],
                ),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.dur(context, Motion.quick),
                child: Align(
                  key: ValueKey(read.line),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    read.line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(
                      14,
                      weight: FontWeight.w700,
                      lineHeight: 18,
                      color: colours.length < 2
                          ? AppColors.muted
                          : AppColors.cream,
                    ),
                  ),
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_up_rounded,
              size: 22,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Colour help in full: what the fit's colours are doing, which of the
/// wearer's colours to bring in, and pieces that would.
class ColourPanel extends ConsumerStatefulWidget {
  const ColourPanel({super.key, required this.onPick, this.inSheet = true});

  /// Puts [StudioPiece] on, in place of `swapKey` when there is one.
  final void Function(String category, String? swapKey, StudioPiece piece)
  onPick;
  final bool inSheet;

  @override
  ConsumerState<ColourPanel> createState() => _ColourPanelState();
}

class _ColourPanelState extends ConsumerState<ColourPanel> {
  ({String category, String? swapKey})? _slot;

  static String _noun(String category) => switch (category) {
    'TOPS' => 'top',
    'BOTTOMS' => 'bottoms',
    'FOOTWEAR' => 'shoes',
    'OUTERWEAR' => 'layer',
    'DRESSES' => 'dress',
    _ => 'extras',
  };

  @override
  Widget build(BuildContext context) {
    final worn = ref.watch(studioProvider.select((s) => s.worn));
    final colours = ref.watch(canvasColoursProvider);
    final list = [for (final c in colours) c.$2];
    final read = readColours(list);
    final mine = ref.watch(myColoursProvider);
    final slot =
        (_slot != null &&
            (_slot!.swapKey == null || worn.containsKey(_slot!.swapKey)))
        ? _slot!
        : slotToImprove(worn, colours)!;
    final pieces = ref.watch(betterPiecesProvider(slot));
    final tryThese = coloursToTry([
      for (final (key, c) in colours)
        if (key != slot.swapKey) c,
    ], mine: mine.colours);

    // Every slot of the fit, worn (to swap) or empty (to fill).
    final slots = <({String category, String? swapKey})>[
      for (final key in worn.keys)
        if (!isAccessoryKey(key)) (category: baseCategory(key), swapKey: key),
      for (final m in FitLayouts.plan(worn).missing)
        (category: categoryForLayoutSlot(m.slot), swapKey: null),
      (category: 'ACCESSORIES', swapKey: null),
    ];

    final small = AppText.manrope(14.5, color: AppColors.muted, lineHeight: 21);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        widget.inSheet ? 22 : 0,
        14,
        widget.inSheet ? 0 : 0,
        22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (list.isNotEmpty) ...[
                  _Bolt(colours: list),
                  const SizedBox(height: 16),
                ],
                Text(read.line, style: AppText.display(20, lineHeight: 25)),
                const SizedBox(height: 8),
                Text(read.why, style: small),
              ],
            ),
          ),
          if (tryThese.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(
              mine.season != null
                  ? 'From your ${mine.season} colours'
                  : mine.colours.isNotEmpty
                  ? 'From the colours you like'
                  : 'Would sit well with it',
              style: AppText.manrope(16, weight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                for (final c in tryThese)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Swatch(c, size: 26),
                      const SizedBox(width: 8),
                      Text(
                        NamedColour.of(c).name,
                        style: AppText.manrope(14, weight: FontWeight.w600),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (mine.season == null) ...[
            const SizedBox(height: 10),
            Tap(
              onTap: () {
                if (widget.inSheet) Navigator.of(context).pop();
                context.push('/me/colour-theory');
              },
              semanticLabel: 'Pick your colour season',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  'Pick your colour season for a closer match',
                  style: AppText.manrope(
                    14,
                    weight: FontWeight.w700,
                    color: AppColors.cyan,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Pieces that would help',
            style: AppText.manrope(16, weight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          PillRow(
            padding: const EdgeInsets.only(right: 22),
            children: [
              for (final s in slots)
                ChoicePill(
                  s.swapKey == null
                      ? 'Add ${_noun(s.category)}'
                      : 'Swap ${_noun(s.category)}',
                  selected: s == slot,
                  onTap: () => setState(() => _slot = s),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 176,
            child: pieces.when(
              loading: () => ShimmerScope(
                child: Row(
                  children: [
                    for (var i = 0; i < 2; i++) ...const [
                      Skeleton(width: 120, height: 176, radius: 16),
                      SizedBox(width: 10),
                    ],
                  ],
                ),
              ),
              error: (_, _) => Align(
                alignment: Alignment.topLeft,
                child: Text("Couldn't load pieces. Try again.", style: small),
              ),
              data: (list) => list.isEmpty
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 22, top: 6),
                        child: Text(
                          'Nothing in the catalogue is a clear match for '
                          'this one. Browse and trust your eye.',
                          style: small,
                        ),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(right: 22),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => _Suggestion(
                        piece: list[i],
                        onTap: () =>
                            widget.onPick(slot.category, slot.swapKey, list[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The fit's colours as one bolt of cloth, a stripe each.
class _Bolt extends StatelessWidget {
  const _Bolt({required this.colours});
  final List<Color> colours;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, c) in colours.indexed)
              Expanded(
                flex: i == 0 ? 3 : 2,
                child: ColoredBox(color: c),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.piece, required this.onTap});
  final StudioPiece piece;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = colourOf(piece, const {});
    return Tap(
      onTap: onTap,
      semanticLabel: 'Put on ${piece.name}',
      child: SizedBox(
        width: 120,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: 120,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: kCollageGround,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: DripImage(
                  piece.image,
                  fit: BoxFit.contain,
                  backdrop: false,
                  logicalWidth: 120,
                ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                if (c != null) ...[
                  Swatch(c, size: 13),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    piece.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(13, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
