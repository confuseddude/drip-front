import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/auto_pager.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../../routing/main_shell.dart';
import '../tryon/tryon_queue.dart';
import '../../data/providers.dart';
import '../session/session_controller.dart';
import 'occasion_stage.dart';

/// A kind of piece: a page on Home, and a feed of its own.
enum PieceKind {
  tops('top', 'Tops'),
  bottoms('bottom', 'Bottoms'),
  shoes('shoes', 'Shoes'),
  layers('outer', 'Layers'),
  extras('accessory', 'Extras');

  const PieceKind(this.slot, this.label);
  final String slot;
  final String label;
}

/// One shelf's pieces, a page at a time.
class ShelfController extends AsyncNotifier<List<StudioPiece>> {
  ShelfController(this.kind);
  final PieceKind kind;
  String? _next;
  String? _gender;
  bool _loading = false;

  /// Whether there's another page to ask for.
  bool get hasMore => _next != null;

  @override
  Future<List<StudioPiece>> build() async {
    // Scrolled past and back: it's still there.
    ref.keepAlive();
    _gender = ref.watch(onboardingProvider.select((s) => s.shopsFor));
    final page = await ref
        .watch(feedRepositoryProvider)
        .pieces(kind.slot, gender: _gender);
    _next = page.nextCursor;
    return _usable(page.items);
  }

  static List<StudioPiece> _usable(List<StudioPiece> all) => [
    for (final p in all)
      if (p.image.isNotEmpty) p,
  ];

  Future<void> loadMore() async {
    final now = state.value;
    final cursor = _next;
    if (now == null || cursor == null || _loading) return;
    _loading = true;
    try {
      final page = await ref
          .read(feedRepositoryProvider)
          .pieces(kind.slot, cursor: cursor, gender: _gender);
      if (!ref.mounted) return;
      _next = page.nextCursor;
      final seen = {for (final p in now) p.id};
      state = AsyncData([
        ...now,
        for (final p in _usable(page.items))
          if (!seen.contains(p.id)) p,
      ]);
    } on ApiException {
      // Asked again at the next scroll to the end.
    } finally {
      _loading = false;
    }
  }
}

final shelfProvider =
    AsyncNotifierProvider.family<ShelfController, List<StudioPiece>, PieceKind>(
      ShelfController.new,
    );

/// Garments the user wants, by garment id → wishlist id, kept up with taps
/// before the server answers.
class WishedPieces extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    final items = ref.watch(wishlistProvider).value ?? const <WishlistItem>[];
    return {
      for (final i in items)
        if (i.garmentId != null) i.garmentId!: i.id,
    };
  }

  /// Returns whether it's on the list now. Throws when the server says no.
  Future<bool> toggle(String garmentId) async {
    final repo = ref.read(wishlistRepositoryProvider);
    final was = state;
    final id = was[garmentId];
    if (id != null) {
      state = {...was}..remove(garmentId);
      try {
        if (id.isNotEmpty) await repo.remove(id);
      } catch (_) {
        if (ref.mounted) state = was;
        rethrow;
      }
    } else {
      state = {...was, garmentId: ''};
      try {
        final item = await repo.addGarment(garmentId);
        if (ref.mounted) state = {...state, garmentId: item.id};
      } catch (_) {
        if (ref.mounted) state = was;
        rethrow;
      }
    }
    if (ref.mounted) ref.invalidate(wishlistProvider);
    return id == null;
  }
}

final wishedPiecesProvider =
    NotifierProvider<WishedPieces, Map<String, String>>(WishedPieces.new);

/// Adds or removes a piece and says so.
Future<void> toggleWish(
  BuildContext context,
  WidgetRef ref,
  String garmentId,
) async {
  Haptics.commit();
  try {
    final on = await ref.read(wishedPiecesProvider.notifier).toggle(garmentId);
    if (context.mounted) {
      showDripToast(context, on ? 'On your wishlist.' : 'Off your wishlist.');
    }
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}

/// A kind of clothes with the page to itself: its pieces come round one at a
/// time, the room taking a little of each one's colour. Tap one to scroll
/// through nothing but that kind, from there.
///
/// Nothing at all when the catalogue has none, or can't be reached (Home has
/// already said so at the top).
class KindStage extends ConsumerStatefulWidget {
  const KindStage(this.kind, {super.key, required this.height});
  final PieceKind kind;
  final double height;

  @override
  ConsumerState<KindStage> createState() => _KindStageState();
}

class _KindStageState extends ConsumerState<KindStage> {
  /// Enough for a good look round; the feed behind it has the rest.
  static const _round = 12;
  int _at = 0;

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final pieces = ref.watch(shelfProvider(kind));
    final list = pieces.value?.take(_round).toList();
    if (pieces.hasError && list == null) return const SizedBox.shrink();
    if (list != null && list.isEmpty) return const SizedBox.shrink();
    final now = list == null ? null : list[_at % list.length];
    final tone = StageTone.show(context.palette, now?.hex);
    return SizedBox(
      height: widget.height,
      child: LivingGround(
        tone: tone,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (list == null)
              const ShimmerScope(
                child: Center(
                  child: Skeleton(width: 220, height: 300, radius: 28),
                ),
              )
            else
              AutoPager(
                count: list.length,
                onPage: (i) => setState(() => _at = i),
                itemBuilder: (_, i) => _StagePiece(
                  piece: list[i],
                  kind: kind,
                  ink: tone.ink,
                  onTap: () => openPieces(context, kind, id: list[i].id),
                ),
              ),
            Positioned(
              left: 20,
              right: 20,
              top: 16,
              child: IgnorePointer(
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Semantics(
                    header: true,
                    child: Text(
                      kind.label,
                      style: AppText.display(
                        44,
                        lineHeight: 48,
                        color: tone.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the feed of nothing but [kind], on piece [id] when given.
void openPieces(BuildContext context, PieceKind kind, {String? id}) {
  Haptics.tick();
  TabDirection.value = 1;
  context.push(piecesPath(kind, id: id));
}

String piecesPath(PieceKind kind, {String? id}) => Uri(
  path: '/pieces/${kind.name}',
  queryParameters: id == null ? null : {'id': id},
).toString();

class _StagePiece extends StatelessWidget {
  const _StagePiece({
    required this.piece,
    required this.kind,
    required this.ink,
    required this.onTap,
  });
  final StudioPiece piece;
  final PieceKind kind;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Tap(
      onTap: onTap,
      scale: 1,
      semanticLabel: '${piece.name}. See all ${kind.label.toLowerCase()}',
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            70,
            20,
            MediaQuery.paddingOf(context).bottom + 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: DripImage(
                    piece.image,
                    fit: BoxFit.contain,
                    logicalWidth: width.clamp(0, 720) - 40,
                    backdrop: false,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            piece.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.manrope(
                              18,
                              weight: FontWeight.w800,
                              lineHeight: 23,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                if (piece.price > 0)
                                  TextSpan(
                                    text: '${formatPrice(piece.price)}  ',
                                    style: AppText.mono(15, color: ink),
                                  ),
                                TextSpan(text: piece.brand ?? ''),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.manrope(
                              15,
                              color: ink.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    StageGo(color: ink),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
