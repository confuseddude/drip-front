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

/// Every occasion, to switch the Scroll to; [current] is ticked.
void showOccasionPicker(
  BuildContext context, {
  required String? current,
  required ValueChanged<String?> onPick,
}) {
  showDripSheet<void>(
    context,
    builder: (ctx) => SheetContent(
      title: 'Dressing for',
      children: [
        PickRow(
          label: 'Anything',
          line: 'Everything, ranked for you',
          on: current == null,
          onTap: () {
            Navigator.of(ctx).pop();
            onPick(null);
          },
        ),
        for (final o in Occasions.all)
          PickRow(
            label: o.label,
            line: o.line,
            on: o.id == current,
            onTap: () {
              Navigator.of(ctx).pop();
              onPick(o.id);
            },
          ),
      ],
    ),
  );
}

/// Every brand with fits; pick one and every fit comes from it. [current] is
/// ticked.
void showBrandPicker(
  BuildContext context, {
  required String? current,
  required ValueChanged<String?> onPick,
}) {
  showDripSheet<void>(
    context,
    scrollable: true,
    builder: (_) => _BrandSheet(current: current, onPick: onPick),
  );
}

class _BrandSheet extends ConsumerStatefulWidget {
  const _BrandSheet({required this.current, required this.onPick});
  final String? current;
  final ValueChanged<String?> onPick;

  @override
  ConsumerState<_BrandSheet> createState() => _BrandSheetState();
}

class _BrandSheetState extends ConsumerState<_BrandSheet> {
  String _find = '';

  void _pick(String? id) {
    Navigator.of(context).pop();
    widget.onPick(id);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(fitBrandsProvider);
    final find = _find.trim().toLowerCase();
    final shown = [
      for (final b in all)
        if (find.isEmpty || b.label.toLowerCase().contains(find)) b,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Fits with a brand you like', style: AppText.display(20)),
                const SizedBox(height: 4),
                Text(
                  'Every fit will have something from it.',
                  style: AppText.manrope(14, color: AppColors.muted),
                ),
                if (all.length > 8) ...[
                  const SizedBox(height: 14),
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
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
              children: [
                if (find.isEmpty)
                  PickRow(
                    label: 'Any brand',
                    line: 'Mix them all',
                    on: widget.current == null,
                    onTap: () => _pick(null),
                  ),
                for (final b in shown)
                  PickRow(
                    label: b.label,
                    line: b.fitCount == 1 ? '1 fit' : '${b.fitCount} fits',
                    logo: b.logo,
                    on: b.id == widget.current,
                    onTap: () => _pick(b.id),
                  ),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      "Nothing called that yet. We're adding brands as we go.",
                      style: AppText.manrope(
                        14,
                        color: AppColors.muted,
                        lineHeight: 21,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A choice in a picker sheet, ticked when it's the one showing.
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
    required this.label,
    required this.line,
    required this.on,
    required this.onTap,
    this.logo,
  });
  final String label;
  final String line;
  final String? logo;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentInk(context.palette);
    return Tap(
      onTap: onTap,
      semanticLabel: on ? '$label, showing now' : '$label. $line',
      scale: 0.985,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              if (logo != null && logo!.isNotEmpty) ...[
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(
                      12 * context.palette.roundness,
                    ),
                  ),
                  child: DripImage(
                    logo!,
                    fit: BoxFit.contain,
                    logicalWidth: 40,
                    backdrop: false,
                    instead: const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 14),
              ],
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
                    Text(
                      line,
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
