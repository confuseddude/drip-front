import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/meta.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../outfits/outfit_controller.dart';
import '../profile/page_kit.dart';
import '../tryon/start_tryon.dart';
import '../tryon/tryon_queue.dart';
import 'photo_look.dart';
import 'photo_tile.dart';
import 'scenes.dart';

/// The photo studio: pick a place, pick what you're wearing, and get a
/// picture of you there, ready to post. Pictures join the same queue as
/// try-ons and collect below.
class PhotoshootScreen extends ConsumerStatefulWidget {
  const PhotoshootScreen({super.key, this.lookId, this.sceneId});

  /// Opens with this on ([PhotoLook.id]).
  final String? lookId;
  final String? sceneId;

  @override
  ConsumerState<PhotoshootScreen> createState() => _PhotoshootScreenState();
}

class _PhotoshootScreenState extends ConsumerState<PhotoshootScreen> {
  late String? _lookId = widget.lookId;
  late String? _sceneId = widget.sceneId;
  bool _busy = false;
  final _pictures = GlobalKey();

  Future<void> _pickLook(PhotoLooks looks, PhotoLook? now) async {
    Haptics.tick();
    final picked = await showDripSheet<String>(
      context,
      builder: (_) => _LookSheet(looks: looks, selected: now?.id),
    );
    if (picked != null && mounted) setState(() => _lookId = picked);
  }

  Future<void> _shoot(PhotoLook look, MetaOption scene) async {
    Haptics.commit();
    setState(() => _busy = true);
    int count() => ref.read(tryOnQueueProvider).value?.jobs.length ?? 0;
    final before = count();
    final free = ref.read(accountProvider).value?.planId == DripPlan.free.id;
    await startTryOn(
      context,
      ref,
      // Without the photo studio in their plan it goes as a plain try-on.
      look.inScene(free && scene.id == 'studio' ? null : scene.id),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (count() <= before) return;
    await WidgetsBinding.instance.endOfFrame;
    final at = _pictures.currentContext;
    if (at != null && at.mounted) {
      await Scrollable.ensureVisible(
        at,
        duration: Motion.dur(at, Motion.content),
        curve: Motion.out,
        alignment: 0.1,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = ref.watch(metaProvider);
    final looks = ref.watch(photoLooksProvider);
    final queue = ref.watch(tryOnQueueProvider);
    final photos = [
      for (final j in queue.value?.jobs ?? const <TryOnJob>[])
        if (j.isPhoto) j,
    ];
    final scenes = meta.value?.scenes ?? const <MetaOption>[];
    final look = looks.byId(_lookId) ?? looks.all.firstOrNull;
    final scene =
        scenes.where((s) => s.id == _sceneId).firstOrNull ?? scenes.firstOrNull;
    final left = queue.value?.allowance;
    final plan = scene == null ? null : _planFor(meta.value, look, scene);
    final tried = look is TriedLook ? look : looks.tried.firstOrNull;

    return Scaffold(
      backgroundColor: context.palette.ground,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth > 760
                ? (box.maxWidth - 720) / 2
                : kGutter;
            final width = box.maxWidth - side * 2;
            return CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(
                  child: PageHead('Photo studio', back: true),
                ),
                if (meta.hasError && !meta.hasValue)
                  SliverToBoxAdapter(
                    child: Trouble(
                      'Check your connection and give it another go.',
                      onRetry: () => ref.invalidate(metaProvider),
                    ),
                  )
                else if (!meta.hasValue)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      child: ShimmerScope(
                        child: Skeleton(height: _stageHeight(box), radius: 26),
                      ),
                    ),
                  )
                else if (scene == null)
                  const SliverToBoxAdapter(
                    child: Blank(
                      title: 'Not open yet',
                      body: "The photo studio's being set up. Check back soon.",
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: _Stage(
                      scenes: scenes,
                      scene: scene,
                      look: look,
                      side: side,
                      height: _stageHeight(box),
                      onScene: (s) => setState(() => _sceneId = s.id),
                      onLook: () => _pickLook(looks, look),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 18, side, 0),
                    sliver: SliverList.list(
                      children: [
                        AnimatedSwitcher(
                          duration: Motion.dur(context, Motion.quick),
                          child: Align(
                            key: ValueKey(scene.id),
                            alignment: Alignment.centerLeft,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  scene.label,
                                  style: AppText.display(24, lineHeight: 28),
                                ),
                                if (scene.blurb.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    scene.blurb,
                                    style: AppText.manrope(
                                      15,
                                      color: AppColors.muted,
                                      lineHeight: 21,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (plan != null) ...[
                          Text(
                            'Pictures in a place like this come with '
                            '${plan.name}. Editing your try-ons is free.',
                            style: AppText.manrope(
                              15,
                              weight: FontWeight.w700,
                              lineHeight: 21,
                            ),
                          ),
                          const SizedBox(height: 14),
                          PillButton(
                            'See ${plan.name}',
                            kind: PillKind.accent,
                            expand: true,
                            height: 54,
                            onTap: () => context.push('/plans'),
                          ),
                          if (tried != null) ...[
                            const SizedBox(height: 10),
                            PillButton(
                              'Edit a try-on instead',
                              expand: true,
                              onTap: () => context.push(
                                '/photoshoot/edit/${tried.job.id}',
                              ),
                            ),
                          ],
                        ] else
                          PillButton(
                            look == null
                                ? 'Pick what to wear'
                                : 'Take the picture',
                            kind: PillKind.accent,
                            expand: true,
                            height: 54,
                            busy: _busy,
                            onTap: () => look == null
                                ? _pickLook(looks, look)
                                : _shoot(look, scene),
                          ),
                        if (plan == null && left != null && left.limit > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              left.remaining == 0
                                  ? "That's all your pictures for this month"
                                  : '${left.remaining} of ${left.limit} '
                                        'pictures left this month',
                              textAlign: TextAlign.center,
                              style: AppText.manrope(
                                13.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 34, side, 12),
                  sliver: SliverToBoxAdapter(
                    key: _pictures,
                    child: photos.isEmpty
                        ? null
                        : Text('Your pictures', style: AppText.display(19)),
                  ),
                ),
                if (photos.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: PhotoGrid(jobs: photos, width: width),
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 32 + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The plan a picture of [look] in [scene] needs, or null when the user's
  /// own plan covers it. The plain studio backdrop is an ordinary try-on, so
  /// everyone has it; every other place, and moving a finished try-on
  /// somewhere else, comes with the second plan.
  DripPlan? _planFor(AppMeta? meta, PhotoLook? look, MetaOption scene) {
    if (scene.id == 'studio' && look is! TriedLook) return null;
    final account = ref.watch(accountProvider).value;
    if (account == null || account.planId != DripPlan.free.id) return null;
    return meta?.plans.where((p) => p.id == 'pro').firstOrNull;
  }

  /// Tall enough to feel the place, short enough that the button shows.
  static double _stageHeight(BoxConstraints box) =>
      (box.maxHeight * 0.52).clamp(240.0, 560.0);
}

/// The places, one at a time and full of picture, with what the user is
/// wearing pinned to the corner.
class _Stage extends StatefulWidget {
  const _Stage({
    required this.scenes,
    required this.scene,
    required this.look,
    required this.side,
    required this.height,
    required this.onScene,
    required this.onLook,
  });
  final List<MetaOption> scenes;
  final MetaOption scene;
  final PhotoLook? look;
  final double side;
  final double height;
  final ValueChanged<MetaOption> onScene;
  final VoidCallback onLook;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  PageController? _pages;
  double _fraction = 0;

  int get _at => widget.scenes.indexWhere((s) => s.id == widget.scene.id);

  /// The next place shows at the edge, so it's plain there are more.
  void _fit(double width) {
    final fraction = ((width - widget.side * 2 - 24) / width).clamp(0.4, 0.95);
    if (_pages != null && (fraction - _fraction).abs() < 0.001) return;
    _pages?.dispose();
    _fraction = fraction;
    _pages = PageController(
      viewportFraction: fraction,
      initialPage: _at < 0 ? 0 : _at,
    );
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final round = 26 * context.palette.roundness;
    return LayoutBuilder(
      builder: (context, box) {
        _fit(box.maxWidth);
        return SizedBox(
          height: widget.height,
          child: Stack(
            children: [
              PageView.builder(
                key: ValueKey(_fraction),
                controller: _pages,
                itemCount: widget.scenes.length,
                onPageChanged: (i) {
                  Haptics.tick();
                  widget.onScene(widget.scenes[i]);
                },
                itemBuilder: (context, i) {
                  final s = widget.scenes[i];
                  final image = sceneImage(s.id);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Semantics(
                      label: '${s.label}. ${s.blurb}',
                      image: true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(round),
                        child: image == null
                            ? ColoredBox(
                                color: AppColors.elevated,
                                child: Center(
                                  child: Text(
                                    s.label,
                                    style: AppText.display(22),
                                  ),
                                ),
                              )
                            : DripImage(
                                image,
                                logicalWidth: box.maxWidth * _fraction,
                              ),
                      ),
                    ),
                  );
                },
              ),
              Positioned(
                left: widget.side + 24,
                bottom: 14,
                child: _Wearing(
                  look: widget.look,
                  height: (widget.height * 0.36).clamp(104.0, 190.0),
                  onTap: widget.onLook,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Wearing extends StatelessWidget {
  const _Wearing({
    required this.look,
    required this.height,
    required this.onTap,
  });
  final PhotoLook? look;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = look;
    return Tap(
      onTap: onTap,
      scale: 0.96,
      semanticLabel: l == null
          ? 'Pick what to wear'
          : "You're wearing ${l.title}. Tap to change",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: height * 0.72,
            height: height,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1ECE0),
              borderRadius: BorderRadius.circular(17),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: AnimatedSwitcher(
              duration: Motion.dur(context, Motion.quick),
              child: l == null
                  ? const Center(
                      key: ValueKey('none'),
                      child: Icon(
                        Icons.add_rounded,
                        size: 30,
                        color: Color(0xFF0E1018),
                      ),
                    )
                  : SizedBox.expand(
                      key: ValueKey(l.id),
                      child: LookPicture(l, radius: 14),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xE60E1018),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              l == null ? 'Pick a fit' : 'Change fit',
              style: AppText.manrope(
                13,
                weight: FontWeight.w700,
                color: const Color(0xFFF1ECE0),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything there is to wear: try-ons first, since the user is already in
/// them.
class _LookSheet extends ConsumerWidget {
  const _LookSheet({required this.looks, required this.selected});
  final PhotoLooks looks;
  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (looks.isEmpty) {
      final loading = ref.watch(libraryProvider).isLoading;
      return SheetBody(
        title: loading ? 'Getting your fits' : 'Nothing to wear yet',
        lead: loading
            ? null
            : 'Save a fit from the Scroll or build one in the Studio, then '
                  'bring it here.',
        children: [
          if (!loading) ...[
            PillButton(
              'Find a fit',
              kind: PillKind.accent,
              expand: true,
              onTap: () {
                Navigator.of(context).pop();
                context.go('/scroll');
              },
            ),
            const SizedBox(height: 10),
            PillButton(
              'Build one',
              expand: true,
              onTap: () {
                Navigator.of(context).pop();
                context.push('/studio/builder');
              },
            ),
          ],
        ],
      );
    }
    Widget row(String title, List<PhotoLook> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.manrope(15, weight: FontWeight.w800)),
        const SizedBox(height: 10),
        SizedBox(
          height: 164,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => Tap(
              onTap: () => Navigator.of(context).pop(list[i].id),
              semanticLabel: 'Wear ${list[i].title}',
              child: Container(
                width: 116,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    width: 2.5,
                    color: list[i].id == selected
                        ? context.palette.accent
                        : AppColors.transparent,
                  ),
                ),
                child: LookPicture(list[i]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
    return SheetBody(
      title: 'What are you wearing?',
      children: [
        if (looks.tried.isNotEmpty) row('Your try-ons', looks.tried),
        if (looks.built.isNotEmpty) row('Built by you', looks.built),
        if (looks.saved.isNotEmpty) row('Saved and liked', looks.saved),
      ],
    );
  }
}
