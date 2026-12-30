import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/meta.dart';
import '../../data/models/wardrobe.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../profile/my_profile_screen.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import '../report/report_bug_sheet.dart';
import '../studio/colour_theory.dart';
import '../studio/studio_controller.dart';
import 'wardrobe_controller.dart';
import 'worn_fits.dart';

class ItemDetailScreen extends ConsumerWidget {
  const ItemDetailScreen({super.key, required this.itemId});
  final String itemId;

  /// Corrects the tags: only the category and colour are editable, and only
  /// with values from `GET /meta`.
  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    WardrobeItem item,
  ) async {
    if (item.isProcessing) {
      showDripToast(context, 'Still being cut out. Give it a minute');
      return;
    }
    final AppMeta meta;
    try {
      meta = await ref.read(metaProvider.future);
    } catch (_) {
      if (context.mounted) showDripToast(context, "Couldn't load the options");
      return;
    }
    if (!context.mounted) return;
    var slot = item.slot;
    var colour = item.colorway.isEmpty ? null : item.colorway.toLowerCase();

    final result = await showDripSheet<bool>(
      context,
      scrollable: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SheetBody(
          title: 'What is it?',
          lead: "Drip had a guess. Put it right if it's off.",
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final c in meta.slots)
                  ChoicePill(
                    WardrobeItem.categoryLabel(c),
                    selected: slot == c,
                    onTap: () => setSheet(() => slot = c),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Colour', style: AppText.manrope(16, weight: FontWeight.w800)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final c in meta.colourFamilies)
                  ChoicePill(
                    '${c[0].toUpperCase()}${c.substring(1)}',
                    selected: colour == c,
                    dot: colourFromWords(c),
                    onTap: () => setSheet(() => colour = c),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            PillButton(
              'Save',
              kind: PillKind.accent,
              expand: true,
              onTap: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (result != true) return;
    final changedSlot = slot != item.slot ? slot : null;
    final changedColour = colour != item.colorway.toLowerCase() ? colour : null;
    if (changedSlot == null && changedColour == null) return;
    try {
      await ref
          .read(wardrobeProvider.notifier)
          .retag(item.id, slot: changedSlot, colour: changedColour);
      if (context.mounted) showDripToast(context, 'Saved');
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wardrobe = ref.watch(wardrobeProvider);
    final item = ref.watch(wardrobeItemProvider(itemId));
    final rotation = ref.watch(rotationProvider).value ?? const <String>[];
    final onRepeat = rotation.contains(itemId);

    Future<void> toggleRepeat() async {
      Haptics.commit();
      try {
        await ref
            .read(wardrobeRepositoryProvider)
            .setRotation(itemId, inRotation: !onRepeat);
        ref.invalidate(rotationProvider);
        if (context.mounted) {
          showDripToast(
            context,
            onRepeat ? 'Off repeat' : 'On repeat. Find it under Clothes',
          );
        }
      } on ApiException catch (e) {
        if (context.mounted) showDripToast(context, e.friendly);
      }
    }

    return ShellPage(
      child: Column(
        children: [
          PageHead(
            '',
            back: true,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/wardrobe'),
            actions: [
              if (item != null)
                IconAction(
                  onRepeat ? Icons.repeat_on_rounded : Icons.repeat_rounded,
                  label: onRepeat ? 'On repeat. Take it off' : 'Put on repeat',
                  onTap: toggleRepeat,
                ),
            ],
          ),
          Expanded(
            child: item == null && wardrobe.hasError
                ? Trouble(
                    'Check your connection and give it another go.',
                    onRetry: () => ref.invalidate(wardrobeProvider),
                  )
                : item == null && !wardrobe.hasValue
                ? const SingleChildScrollView(child: GridWaiting())
                : item == null
                ? Blank(
                    title: "It's not here any more",
                    body: 'This piece has left your wardrobe.',
                    action: 'Back to the wardrobe',
                    onAction: () => context.go('/wardrobe?show=clothes'),
                  )
                : _Body(item: item, onEdit: () => _edit(context, ref, item)),
          ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.item, required this.onEdit});
  final WardrobeItem item;
  final VoidCallback onEdit;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final ok = await showDripConfirm(
      context,
      title: 'Take it out?',
      message: '${item.name} leaves your wardrobe.',
      confirmLabel: 'Take it out',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(wardrobeProvider.notifier).remove(item.id);
      if (context.mounted) {
        showDripToast(context, 'Gone from your wardrobe');
        context.go('/wardrobe?show=clothes');
      }
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = item.lastWornAt;
    final facts = [
      item.category,
      if (item.colorway.isNotEmpty) item.colorway,
      if (item.price > 0) formatPrice(item.price),
    ].join(', ');
    return LayoutBuilder(
      builder: (context, box) {
        final side = profileSide(box.maxWidth);
        return ListView(
          padding: EdgeInsets.fromLTRB(
            side,
            0,
            side,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(
                24 * context.palette.roundness,
              ),
              child: SizedBox(
                height: (box.maxHeight * 0.48).clamp(240.0, 460.0),
                child: ColoredBox(
                  color: kCollageGround,
                  child: Padding(
                    padding: EdgeInsets.all(item.isReady ? 22 : 0),
                    child: DripImage(
                      item.image,
                      fit: BoxFit.contain,
                      backdrop: false,
                      logicalWidth: 360,
                      semanticLabel: item.name,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              item.name,
              style: AppText.manrope(
                24,
                weight: FontWeight.w800,
                lineHeight: 30,
              ),
            ),
            const SizedBox(height: 4),
            Text(facts, style: AppText.manrope(15, color: AppColors.muted)),
            const SizedBox(height: 12),
            if (item.isProcessing)
              Text(
                'Drip is cutting this out. It fills in by itself in a moment.',
                style: AppText.manrope(15, lineHeight: 21),
              )
            else if (item.isFailed)
              Text(
                "Drip couldn't find the piece in this photo. Take it out and "
                'try a brighter, clearer one.',
                style: AppText.manrope(
                  15,
                  lineHeight: 21,
                  color: AppColors.red,
                ),
              )
            else if (item.wearCount > 0)
              Text(
                [
                  item.wearCount == 1
                      ? 'Worn once'
                      : 'Worn ${item.wearCount} times',
                  if (last != null) 'last on ${formatDay(last)}',
                ].join(', '),
                style: AppText.manrope(15, weight: FontWeight.w700),
              ),
            const SizedBox(height: 18),
            PillButton(
              'Build a fit around it',
              kind: PillKind.accent,
              expand: true,
              onTap: item.isReady && item.slot != null
                  ? () {
                      final piece = pieceOfItem(item);
                      ref.read(studioProvider.notifier)
                        ..useSource(wardrobe: true)
                        ..setCategory(piece.category)
                        ..select(piece);
                      context.push('/studio/builder');
                    }
                  : null,
            ),
            const SizedBox(height: 10),
            ActionRow(
              icon: Icons.edit_outlined,
              label: 'Change type or colour',
              onTap: onEdit,
            ),
            if (item.origin != 'saved' && !item.isProcessing)
              ActionRow(
                icon: Icons.flag_outlined,
                label: 'The cut-out looks off',
                onTap: () => showReportBug(
                  context,
                  screen: 'wardrobe.item',
                  itemId: item.id,
                  kind: 'image',
                ),
              ),
            ActionRow(
              icon: Icons.delete_outline_rounded,
              label: 'Take it out of my wardrobe',
              color: AppColors.red,
              onTap: () => _remove(context, ref),
            ),
          ],
        );
      },
    );
  }
}
