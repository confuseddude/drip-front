import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/image_tint.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import 'share_link.dart';

/// "Send this fit": what the link will look like, then one tap to WhatsApp,
/// a story card for Instagram or Snapchat, a copied link, or any other app.
///
/// Sharing is how Drip grows, so this is never more than two taps from a
/// fit, and nothing here asks a question first.
Future<void> showShareFit(BuildContext context, Outfit outfit) {
  Haptics.tick();
  return showDripSheet<void>(
    context,
    builder: (_) => ShareFitSheet(outfit: outfit),
  );
}

class ShareFitSheet extends StatefulWidget {
  const ShareFitSheet({super.key, required this.outfit});
  final Outfit outfit;

  @override
  State<ShareFitSheet> createState() => _ShareFitSheetState();
}

class _ShareFitSheetState extends State<ShareFitSheet> {
  bool _story = false;
  bool _busy = false;
  final _card = GlobalKey();

  Outfit get _fit => widget.outfit;
  String get _url => fitShareUrl(_fit);
  String get _text => fitShareText(_fit, url: _url);

  void _done(String message) {
    if (!mounted) return;
    Navigator.of(context).pop();
    showDripToast(context, message);
  }

  Future<void> _whatsApp() async {
    Haptics.commit();
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_text)}'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Nothing on this phone opens it: the share sheet will do.
    }
    if (!opened) await _system();
  }

  Future<void> _copy() async {
    Haptics.commit();
    await Clipboard.setData(ClipboardData(text: _url));
    _done('Link copied.');
  }

  Future<void> _system() async {
    Haptics.commit();
    await _send(ShareParams(text: _text, subject: '${_fit.title} on Drip'));
  }

  /// Hands [params] to the phone's share sheet. If there isn't one to open,
  /// the link is on the clipboard and the user is told.
  Future<void> _send(ShareParams params) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: params.text,
          subject: params.subject,
          files: params.files,
          sharePositionOrigin: _origin(),
        ),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: _url));
      _done("Couldn't open sharing, so the link is copied instead.");
    }
  }

  /// Shows the story card, waits until its picture is really on it, then
  /// shares it at 1080×1920. Instagram drops captions, so the link is copied
  /// for the link sticker.
  Future<void> _storyCard() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _story = true;
    });
    Haptics.commit();
    XFile? card;
    try {
      card = await _drawCard();
    } catch (_) {
      // A card that can't be drawn still leaves the link.
    }
    if (!mounted) return;
    if (card == null) {
      await _system();
    } else {
      await Clipboard.setData(ClipboardData(text: _url));
      await _send(ShareParams(files: [card], text: _text));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<XFile> _drawCard() async {
    // Captured before the picture had decoded, the card came out blank.
    await precacheImage(
      dripImageProvider(_fit.image),
      context,
      onError: (e, _) => throw FileSystemException('no picture: $e'),
    ).timeout(const Duration(seconds: 12));
    // Its ground colour fades in when the server didn't send one.
    if (_fit.tint == null) {
      await Future<void>.delayed(Motion.content + Motion.quick);
    }
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(
      pixelRatio: 1080 / boundary.size.width,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw const FileSystemException('no image');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/drip-${shareId(_fit.id)}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    return XFile(file.path, mimeType: 'image/png');
  }

  Rect? _origin() {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Send this fit', style: AppText.display(20)),
          const SizedBox(height: 14),
          // One at a time (never cross-faded: the card is captured by its key).
          TweenAnimationBuilder<double>(
            key: ValueKey(_story),
            tween: Tween(begin: 0, end: 1),
            duration: Motion.dur(context, Motion.nav),
            curve: Motion.out,
            builder: (_, t, child) => Opacity(opacity: t, child: child),
            child: _story
                ? _StoryPreview(
                    key: const ValueKey('story'),
                    outfit: _fit,
                    card: _card,
                  )
                : _LinkPreview(
                    key: const ValueKey('link'),
                    outfit: _fit,
                    url: _url,
                  ),
          ),
          const SizedBox(height: 12),
          _Toggle(
            story: _story,
            onChanged: (v) {
              Haptics.tick();
              setState(() => _story = v);
            },
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Target(
                label: 'WhatsApp',
                bg: const Color(0xFF25D366),
                icon: Icons.chat_rounded,
                onTap: _whatsApp,
              ),
              _Target(
                label: 'Stories',
                bg: const Color(0xFFE1306C),
                icon: Icons.amp_stories_rounded,
                busy: _busy,
                onTap: _storyCard,
              ),
              _Target(
                label: 'Copy link',
                bg: AppColors.elevated,
                icon: Icons.link_rounded,
                onTap: _copy,
              ),
              _Target(
                label: 'More',
                bg: AppColors.elevated,
                icon: Icons.more_horiz_rounded,
                onTap: _system,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'It opens in Drip. Friends without the app get a page with every '
            'piece.',
            style: AppText.manrope(13, color: AppColors.muted, lineHeight: 19),
          ),
        ],
      ),
    );
  }
}

/// The fit's own ground colour: the server's, or read off the picture when an
/// older server didn't send one.
class _Tinted extends StatelessWidget {
  const _Tinted({required this.outfit, required this.builder});
  final Outfit outfit;
  final Widget Function(BuildContext context, Color tint) builder;

  @override
  Widget build(BuildContext context) => outfit.tint == null
      ? ImageTint(
          image: outfit.image,
          fallback: AppColors.cream,
          builder: builder,
        )
      : builder(context, Color(outfit.tint!));
}

/// How the link unfurls in a chat: the fit on its own colour, the Drip mark,
/// the name, pieces and price, and the address.
class _LinkPreview extends StatelessWidget {
  const _LinkPreview({super.key, required this.outfit, required this.url});
  final Outfit outfit;
  final String url;

  @override
  Widget build(BuildContext context) {
    final n = outfit.pieces.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: AppColors.base,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tinted(
              outfit: outfit,
              builder: (context, tint) => Container(
                height: 150,
                color: tint,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: DripImage(
                          outfit.image,
                          fit: BoxFit.contain,
                          backdrop: false,
                        ),
                      ),
                    ),
                    const Positioned(left: 10, top: 10, child: _Mark()),
                    if (n > 0 || outfit.price > 0)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: _Chip(
                          [
                            if (n > 0) '$n ${n == 1 ? 'piece' : 'pieces'}',
                            if (outfit.price > 0) formatPrice(outfit.price),
                          ].join(', '),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 12),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: context.palette.accent, width: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${outfit.title} on Drip',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(14, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Shop every piece, or make it your own.',
                    style: AppText.manrope(12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    url.replaceFirst(RegExp(r'^https?://'), ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(12, color: AppColors.cyan),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The story card, drawn here at 9:16 and captured at 1080×1920.
class _StoryPreview extends StatelessWidget {
  const _StoryPreview({super.key, required this.outfit, required this.card});
  final Outfit outfit;
  final GlobalKey card;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        RepaintBoundary(
          key: card,
          child: _Tinted(
            outfit: outfit,
            builder: (context, tint) {
              final ink = inkOn(tint);
              return Container(
                width: 135,
                height: 240,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DripWordmark(
                      height: 16,
                      variant: WordmarkVariant.mono,
                      color: ink,
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: DripImage(
                        outfit.image,
                        fit: BoxFit.contain,
                        backdrop: false,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      outfit.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.display(10, color: ink, lineHeight: 11),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Shop it on Drip',
                        style: AppText.manrope(
                          8,
                          weight: FontWeight.w800,
                          color: tint,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A story-sized card',
                style: AppText.manrope(14, weight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'For Instagram and Snapchat. The link is copied too: paste it '
                'into a link sticker.',
                style: AppText.manrope(
                  12.5,
                  color: AppColors.muted,
                  lineHeight: 18,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 30,
      decoration: BoxDecoration(
        color: AppColors.base,
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: const DripWordmark(height: 18),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.base,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(label, style: AppText.manrope(12, weight: FontWeight.w800)),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.story, required this.onChanged});
  final bool story;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool on, bool value) => Expanded(
      child: Tap(
        onTap: () => onChanged(value),
        semanticLabel: label,
        scale: 0.98,
        child: AnimatedContainer(
          duration: Motion.dur(context, Motion.quick),
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.cream : AppColors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: AppText.manrope(
              14,
              weight: FontWeight.w800,
              color: on ? AppColors.base : AppColors.muted,
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.base,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          tab('Link with preview', !story, false),
          const SizedBox(width: 4),
          tab('Story card', story, true),
        ],
      ),
    );
  }
}

class _Target extends StatelessWidget {
  const _Target({
    required this.label,
    required this.bg,
    required this.icon,
    required this.onTap,
    this.busy = false,
  });
  final String label;
  final Color bg;
  final IconData icon;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ink = inkOn(bg);
    return Tap(
      onTap: busy ? null : onTap,
      semanticLabel: label,
      scale: 0.92,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(18),
              ),
              child: busy
                  ? Padding(
                      padding: const EdgeInsets.all(17),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    )
                  : Icon(icon, size: 26, color: ink),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              style: AppText.manrope(12.5, weight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
