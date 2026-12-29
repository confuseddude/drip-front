import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/contrast.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../brands/brand_logo.dart';
import 'feed_controller.dart';
import 'occasions.dart';

/// The Scroll's address for [filter], opened on [id] when given.
String scrollPath({FeedFilter filter = anyFit, String? id}) => Uri(
  path: '/scroll',
  queryParameters: {
    'occasion': ?filter.occasion,
    'brand': ?filter.brand,
    'id': ?id,
  }.ifEmptyNull,
).toString();

extension on Map<String, String> {
  Map<String, String>? get ifEmptyNull => isEmpty ? null : this;
}

/// Opens the Scroll narrowed to [filter], on top of where the user is.
void openFilteredScroll(BuildContext context, FeedFilter filter) {
  Haptics.tick();
  TabDirection.value = 1;
  context.push(scrollPath(filter: filter));
}

/// Brands with fits to show, most fits first. Empty from an older server,
/// and then nothing offers a brand.
final fitBrandsProvider = Provider<List<BrandOption>>((ref) {
  final brands = ref.watch(metaProvider).value?.brands ?? const [];
  return [
    for (final b in brands)
      if (b.fitCount > 0) b,
  ];
});

/// A brand by id, by its label when the list isn't in yet.
String brandLabel(List<BrandOption> brands, String id) {
  for (final b in brands) {
    if (b.id == id) return b.label;
  }
  return id.isEmpty ? id : id[0].toUpperCase() + id.substring(1);
}

/// The two ways to narrow the feed.
enum BrowseBy {
  occasion('Occasions'),
  brand('Brands');

  const BrowseBy(this.label);
  final String label;
}

/// Occasions and brands in one place: a switch between the two, everything in
/// view to tap. The two combine, so picking one keeps the other.
void showBrowse(
  BuildContext context, {
  required FeedFilter current,
  required ValueChanged<FeedFilter> onPick,
  BrowseBy start = BrowseBy.occasion,
}) {
  showDripSheet<void>(
    context,
    scrollable: true,
    builder: (_) =>
        _BrowseSheet(current: current, onPick: onPick, start: start),
  );
}

class _BrowseSheet extends ConsumerStatefulWidget {
  const _BrowseSheet({
    required this.current,
    required this.onPick,
    required this.start,
  });
  final FeedFilter current;
  final ValueChanged<FeedFilter> onPick;
  final BrowseBy start;

  @override
  ConsumerState<_BrowseSheet> createState() => _BrowseSheetState();
}

class _BrowseSheetState extends ConsumerState<_BrowseSheet> {
  late BrowseBy _by = widget.start;
  String _find = '';

  void _pick(FeedFilter to) {
    Navigator.of(context).pop();
    widget.onPick(to);
  }

  @override
  Widget build(BuildContext context) {
    final brands = ref.watch(fitBrandsProvider);
    final now = widget.current;
    final occasion = Occasions.byId(now.occasion)?.label;
    final brand = now.brand == null ? null : brandLabel(brands, now.brand!);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text('Browse', style: AppText.display(22)),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Switch(
              on: _by,
              // An older server knows no brands: nothing to pick then.
              choices: [
                BrowseBy.occasion,
                if (brands.isNotEmpty) BrowseBy.brand,
              ],
              onPick: (b) {
                Haptics.tick();
                FocusScope.of(context).unfocus();
                setState(() => _by = b);
              },
            ),
          ),
          // What's narrowing the feed now, each to take off.
          if (occasion != null || brand != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Wrap(
                spacing: 8,
                children: [
                  if (occasion != null)
                    _Off(
                      occasion,
                      onTap: () => _pick((occasion: null, brand: now.brand)),
                    ),
                  if (brand != null)
                    _Off(
                      brand,
                      onTap: () => _pick((occasion: now.occasion, brand: null)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.dur(context, Motion.quick),
              child: _by == BrowseBy.occasion
                  ? _occasions(now)
                  : _brands(brands, now),
            ),
          ),
        ],
      ),
    );
  }

  Widget _occasions(FeedFilter now) {
    return GridView.builder(
      key: const PageStorageKey('browse-occasions'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(20) + 104,
      ),
      itemCount: Occasions.all.length,
      itemBuilder: (_, i) {
        final o = Occasions.all[i];
        return _OccasionTile(
          occasion: o,
          on: o.id == now.occasion,
          onTap: () => _pick((occasion: o.id, brand: now.brand)),
        );
      },
    );
  }

  Widget _brands(List<BrandOption> all, FeedFilter now) {
    final find = _find.trim().toLowerCase();
    final shown = [
      for (final b in all)
        if (find.isEmpty || b.label.toLowerCase().contains(find)) b,
    ];
    return SingleChildScrollView(
      key: const PageStorageKey('browse-brands'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (all.length > 8) ...[
            TextField(
              onChanged: (v) => setState(() => _find = v),
              style: AppText.manrope(15),
              decoration: InputDecoration(
                hintText: 'Find a brand',
                hintStyle: AppText.manrope(15, color: AppColors.muted),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.muted,
                ),
                filled: true,
                fillColor: AppColors.elevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    16 * context.palette.roundness,
                  ),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 4),
              child: Text(
                "Nothing called that yet. We're adding brands as we go.",
                style: AppText.manrope(
                  14,
                  color: AppColors.muted,
                  lineHeight: 21,
                ),
              ),
            )
          else
            BrandGrid(
              brands: shown,
              current: now.brand,
              count: true,
              onPick: (id) => _pick((occasion: now.occasion, brand: id)),
            ),
        ],
      ),
    );
  }
}

/// Occasions | Brands.
class _Switch extends StatelessWidget {
  const _Switch({
    required this.on,
    required this.choices,
    required this.onPick,
  });
  final BrowseBy on;
  final List<BrowseBy> choices;
  final ValueChanged<BrowseBy> onPick;

  @override
  Widget build(BuildContext context) {
    final r = 16 * context.palette.roundness;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.cream.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(r + 4),
      ),
      child: Row(
        children: [
          for (final c in choices)
            Expanded(
              child: Semantics(
                button: true,
                selected: c == on,
                label: c.label,
                excludeSemantics: true,
                onTap: () => onPick(c),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPick(c),
                  child: AnimatedContainer(
                    duration: Motion.dur(context, Motion.quick),
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c == on ? AppColors.cream : Colors.transparent,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: Text(
                      c.label,
                      style: AppText.manrope(
                        15,
                        weight: FontWeight.w800,
                        color: c == on ? AppColors.base : AppColors.cream,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Off extends StatelessWidget {
  const _Off(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    semanticLabel: 'Stop showing only $label',
    child: ExcludeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.manrope(14, weight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 5),
            const Icon(Icons.close_rounded, size: 18, color: AppColors.cream),
            const SizedBox(width: 6),
          ],
        ),
      ),
    ),
  );
}

class _OccasionTile extends StatelessWidget {
  const _OccasionTile({
    required this.occasion,
    required this.on,
    required this.onTap,
  });
  final Occasion occasion;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = BorderRadius.circular(18 * p.roundness);
    return Tap(
      onTap: onTap,
      semanticLabel: on
          ? '${occasion.label}, showing now'
          : 'Fits for ${occasion.label}',
      child: ExcludeSemantics(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: occasion.tint, borderRadius: r),
          foregroundDecoration: BoxDecoration(
            borderRadius: r,
            border: on ? Border.all(color: p.accent, width: 3) : null,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (occasion.image != null)
                DripImage(
                  occasion.image!,
                  logicalWidth: 220,
                  alignment: const Alignment(0, -0.2),
                  backdrop: false,
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.center,
                    colors: [Color(0xE00B0C12), Color(0x100B0C12)],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 10,
                child: Text(
                  occasion.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(16, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A choice in a picker sheet, ticked when it's the one showing.
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
    required this.label,
    this.line,
    required this.on,
    required this.onTap,
  });
  final String label;
  final String? line;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentInk(context.palette);
    return Tap(
      onTap: onTap,
      semanticLabel: on ? '$label, showing now' : [label, ?line].join('. '),
      scale: 0.985,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppText.manrope(
                        16,
                        weight: FontWeight.w700,
                        color: on ? accent : AppColors.cream,
                      ),
                    ),
                    if (line != null)
                      Text(
                        line!,
                        style: AppText.manrope(13, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
              if (on) Icon(Icons.check_rounded, size: 22, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
