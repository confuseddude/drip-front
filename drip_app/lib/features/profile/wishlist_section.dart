import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../outfits/shop_sheet.dart';
import '../photoshoot/picture_out.dart';
import '../tryon/tryon_queue.dart';
import 'page_kit.dart';

/// Someone else's wishlist. Null when it isn't theirs to show the caller.
final theirWishlistProvider = FutureProvider.autoDispose
    .family<List<WishlistItem>?, String>(
      (ref, handle) => ref.watch(wishlistRepositoryProvider).of(handle),
    );

/// `everyone | followers | private`, said plainly.
const wishlistAudiences = [
  ('everyone', 'Everyone', 'Anyone who opens your profile'),
  ('followers', 'Followers', 'Only people who follow you'),
  ('private', 'Only me', 'Nobody else can see it'),
];

/// The user's own wishlist, as slivers for the profile or its own page.
class MyWishlist extends ConsumerWidget {
  const MyWishlist({super.key, required this.side});
  final double side;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(wishlistProvider);
    final items = list.value;
    final pad = EdgeInsets.symmetric(horizontal: side);
    if (items == null) {
      return SliverPadding(
        padding: pad,
        sliver: SliverToBoxAdapter(
          child: list.hasError
              ? Trouble(
                  'Check your connection and give it another go.',
                  onRetry: () => ref.invalidate(wishlistProvider),
                )
              : const _Waiting(),
        ),
      );
    }
    if (items.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side - kGutter),
        sliver: SliverToBoxAdapter(
          child: Blank(
            title: 'Nobody can guess your size',
            body:
                "Put the things you want here, with your size, and people "
                'close to you know exactly what to get you. Add pieces from '
                'the Scroll and the Studio, or anything with a link.',
            action: 'Add something',
            onAction: () => showWishSheet(context, ref),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: pad,
      sliver: SliverList.list(
        children: [
          Row(
            children: [
              Expanded(child: _Audience()),
              IconAction(
                Icons.ios_share_rounded,
                label: 'Send your wishlist to someone',
                onTap: () => shareWishlist(context, ref, items),
              ),
              IconAction(
                Icons.add_rounded,
                label: 'Add something by hand',
                onTap: () => showWishSheet(context, ref),
              ),
            ],
          ),
          for (final i in items)
            WishRow(
              item: i,
              onTap: () => showWishSheet(context, ref, item: i),
              trailing: const Icon(
                Icons.more_horiz_rounded,
                size: 22,
                color: AppColors.muted,
              ),
              hint: 'Tap to change it',
            ),
        ],
      ),
    );
  }
}

/// Someone else's wishlist: what to get them, and where from.
class TheirWishlist extends ConsumerWidget {
  const TheirWishlist({
    super.key,
    required this.handle,
    required this.name,
    required this.side,
  });
  final String handle;
  final String name;
  final double side;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(theirWishlistProvider(handle));
    Widget note(Widget child) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: side - kGutter),
      sliver: SliverToBoxAdapter(child: child),
    );
    if (list.hasError && !list.hasValue) {
      return note(
        Trouble(
          'Check your connection and give it another go.',
          onRetry: () => ref.invalidate(theirWishlistProvider(handle)),
        ),
      );
    }
    if (!list.hasValue) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side),
        sliver: const SliverToBoxAdapter(child: _Waiting()),
      );
    }
    final items = list.value;
    if (items == null) {
      return note(
        Blank(
          title: 'Kept to themselves',
          body: "$name hasn't shared their wishlist with you.",
        ),
      );
    }
    if (items.isEmpty) {
      return note(
        Blank(
          title: 'Nothing on it yet',
          body: "When $name wants something, it'll be here.",
        ),
      );
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 8, side, 0),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          final url = item.buyUrl;
          return WishRow(
            item: item,
            onTap: url == null
                ? null
                : () => openStoreLink(context, url, store: item.brand ?? ''),
            trailing: url == null
                ? null
                : const Icon(
                    Icons.north_east_rounded,
                    size: 21,
                    color: AppColors.cream,
                  ),
            hint: 'Tap to open the store',
          );
        },
      ),
    );
  }
}

/// One wanted thing: picture, name, size, price and the note that goes with
/// it.
class WishRow extends StatelessWidget {
  const WishRow({
    super.key,
    required this.item,
    required this.onTap,
    this.trailing,
    this.hint = '',
  });
  final WishlistItem item;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final size = item.size?.trim() ?? '';
    final note = item.note?.trim() ?? '';
    final brand = item.brand?.trim() ?? '';
    return Tap(
      onTap: onTap,
      scale: 0.99,
      semanticLabel: [
        item.title,
        if (brand.isNotEmpty) brand,
        if (size.isNotEmpty) 'size $size',
        if ((item.price ?? 0) > 0) formatPrice(item.price!),
        if (note.isNotEmpty) note,
        if (onTap != null) hint,
      ].join('. '),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 84,
              height: 104,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  14 * context.palette.roundness,
                ),
                child: ColoredBox(
                  color: item.image == null
                      ? AppColors.elevated
                      : kCollageGround,
                  child: item.image == null
                      ? const Icon(
                          Icons.card_giftcard_rounded,
                          color: AppColors.muted,
                        )
                      : Padding(
                          padding: const EdgeInsets.all(8),
                          child: DripImage(
                            item.image!,
                            fit: BoxFit.contain,
                            backdrop: false,
                            logicalWidth: 84,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(
                      15.5,
                      weight: FontWeight.w800,
                      lineHeight: 20,
                    ),
                  ),
                  if (size.isNotEmpty ||
                      brand.isNotEmpty ||
                      (item.price ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (size.isNotEmpty)
                            TextSpan(
                              text: 'Size $size',
                              style: AppText.manrope(
                                14,
                                weight: FontWeight.w700,
                                color: AppColors.cyan,
                              ),
                            ),
                          if (size.isNotEmpty && brand.isNotEmpty)
                            const TextSpan(text: '   '),
                          if (brand.isNotEmpty) TextSpan(text: brand),
                          if ((item.price ?? 0) > 0) ...[
                            if (size.isNotEmpty || brand.isNotEmpty)
                              const TextSpan(text: '   '),
                            TextSpan(
                              text: formatPrice(item.price!),
                              style: AppText.mono(13.5, color: AppColors.cream),
                            ),
                          ],
                        ],
                      ),
                      style: AppText.manrope(14, color: AppColors.muted),
                    ),
                  ],
                  if (note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        note,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.manrope(
                          14,
                          lineHeight: 20,
                          color: AppColors.cream.withValues(alpha: 0.82),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              SizedBox(width: 40, height: 48, child: Center(child: trailing)),
          ],
        ),
      ),
    );
  }
}

/// Who can see it, and the way to change that.
class _Audience extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now =
        ref.watch(accountProvider).value?.wishlistVisibility ?? 'followers';
    final (_, label, _) = wishlistAudiences.firstWhere(
      (a) => a.$1 == now,
      orElse: () => wishlistAudiences[1],
    );
    return Tap(
      onTap: () => _change(context, ref, now),
      semanticLabel: 'Who can see it: $label. Tap to change',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Icon(
              now == 'private'
                  ? Icons.lock_outline_rounded
                  : now == 'everyone'
                  ? Icons.public_rounded
                  : Icons.group_outlined,
              size: 19,
              color: AppColors.muted,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                now == 'private' ? 'Only you can see it' : '$label can see it',
                maxLines: 2,
                style: AppText.manrope(14, weight: FontWeight.w600),
              ),
            ),
            const Icon(
              Icons.expand_more_rounded,
              size: 20,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _change(BuildContext context, WidgetRef ref, String now) async {
    final pick = await showDripSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: 'Who can see your wishlist?',
        children: [
          for (final (id, label, detail) in wishlistAudiences)
            ActionRow(
              icon: id == now
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              label: label,
              detail: detail,
              onTap: () => Navigator.of(ctx).pop(id),
            ),
        ],
      ),
    );
    if (pick == null || pick == now || !context.mounted) return;
    try {
      await ref.read(wishlistRepositoryProvider).setVisibility(pick);
      ref.invalidate(accountProvider);
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const ShimmerScope(
    child: Padding(
      padding: EdgeInsets.only(top: 14),
      child: Column(
        children: [
          Skeleton(height: 104, radius: 16),
          SizedBox(height: 14),
          Skeleton(height: 104, radius: 16),
        ],
      ),
    ),
  );
}

/// What goes out with a shared wishlist: enough to buy from without the app.
/// The profile link goes along only when the list is open to everyone, so it
/// never points at something the reader can't see.
String wishlistText(
  List<WishlistItem> items, {
  String? username,
  bool open = false,
}) {
  final base = Env.shareBaseUrl.endsWith('/')
      ? Env.shareBaseUrl.substring(0, Env.shareBaseUrl.length - 1)
      : Env.shareBaseUrl;
  final lines = [
    for (final i in items.take(8))
      [
        '- ${i.title}',
        if ((i.size ?? '').isNotEmpty) ' (size ${i.size})',
        if (i.buyUrl != null) '\n  ${i.buyUrl}',
      ].join(),
  ];
  return [
    "What I'd love:",
    ...lines,
    if (items.length > 8) 'and ${items.length - 8} more',
    if (open && username != null) '\n$base/u/$username',
  ].join('\n');
}

Future<void> shareWishlist(
  BuildContext context,
  WidgetRef ref,
  List<WishlistItem> items,
) async {
  final account = ref.read(accountProvider).value;
  final origin = shareOrigin(context);
  try {
    await SharePlus.instance.share(
      ShareParams(
        text: wishlistText(
          items,
          username: account?.username,
          open: account?.wishlistVisibility == 'everyone',
        ),
        sharePositionOrigin: origin,
      ),
    );
  } catch (_) {
    if (context.mounted) showDripToast(context, "Couldn't open sharing");
  }
}

/// Adds something by hand, or changes [item].
Future<void> showWishSheet(
  BuildContext context,
  WidgetRef ref, {
  WishlistItem? item,
}) => showDripSheet<void>(context, builder: (_) => _WishSheet(item: item));

class _WishSheet extends ConsumerStatefulWidget {
  const _WishSheet({this.item});
  final WishlistItem? item;

  @override
  ConsumerState<_WishSheet> createState() => _WishSheetState();
}

class _WishSheetState extends ConsumerState<_WishSheet> {
  final _title = TextEditingController();
  final _url = TextEditingController();
  late final _size = TextEditingController(text: widget.item?.size ?? '');
  late final _note = TextEditingController(text: widget.item?.note ?? '');
  bool _busy = false;
  String? _titleError;
  String? _urlError;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _url, _size, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work, String done) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      ref
        ..invalidate(wishlistProvider)
        ..invalidate(accountProvider);
      if (!mounted) return;
      final messenger = Navigator.of(context);
      showDripToast(context, done);
      messenger.pop();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.friendly;
        });
      }
    }
  }

  Future<void> _save() async {
    final repo = ref.read(wishlistRepositoryProvider);
    final size = _size.text.trim(), note = _note.text.trim();
    final item = widget.item;
    if (item != null) {
      await _run(() => repo.update(item.id, size: size, note: note), 'Changed');
      return;
    }
    final title = _title.text.trim();
    final url = webLink(_url.text);
    setState(() {
      _titleError = title.isEmpty ? 'Give it a name' : null;
      _urlError = _url.text.trim().isNotEmpty && url == null
          ? "That doesn't look like a link"
          : null;
    });
    if (_titleError != null || _urlError != null) return;
    await _run(
      () => repo.addCustom(
        title,
        url: url,
        size: size.isEmpty ? null : size,
        note: note.isEmpty ? null : note,
      ),
      "It's on your wishlist",
    );
  }

  Widget _field(
    TextEditingController c,
    String hint, {
    int lines = 1,
    String? error,
    bool focus = false,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DripField(
      controller: c,
      hint: hint,
      radius: 14,
      maxLines: lines,
      autofocus: focus,
      keyboardType: keyboard,
      errorText: error,
      textStyle: AppText.manrope(15.5),
      padding: const EdgeInsets.all(14),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SheetBody(
      title: item == null ? 'What do you want?' : item.title,
      lead: item == null ? 'Anything counts, from any shop.' : null,
      children: [
        if (item == null) ...[
          _field(_title, 'What it is', error: _titleError, focus: true),
          _field(
            _url,
            'Link to it (optional)',
            error: _urlError,
            keyboard: TextInputType.url,
          ),
        ],
        _field(_size, 'Your size (optional)'),
        _field(_note, 'A note, like the colour you want (optional)', lines: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!,
              style: AppText.manrope(13.5, color: AppColors.red),
            ),
          ),
        const SizedBox(height: 4),
        PillButton(
          item == null ? 'Add it' : 'Done',
          kind: PillKind.accent,
          expand: true,
          busy: _busy,
          onTap: _save,
        ),
        if (item != null) ...[
          const SizedBox(height: 10),
          if (item.buyUrl != null) ...[
            PillButton(
              'Open the store',
              expand: true,
              onTap: _busy
                  ? null
                  : () => openStoreLink(
                      context,
                      item.buyUrl!,
                      store: item.brand ?? '',
                    ),
            ),
            const SizedBox(height: 10),
          ],
          PillButton(
            'Take it off the list',
            expand: true,
            onTap: _busy
                ? null
                : () => _run(
                    () => ref.read(wishlistRepositoryProvider).remove(item.id),
                    'Off your wishlist',
                  ),
          ),
        ],
      ],
    );
  }
}

/// What someone typed or pasted as a web link, or null when it isn't one.
/// "nike.com/x" gets its https.
String? webLink(String text) {
  final t = text.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  final uri = Uri.tryParse(t.contains('://') ? t : 'https://$t');
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
    return null;
  }
  return uri.host.contains('.') && !uri.host.endsWith('.') ? '$uri' : null;
}
