import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import 'occasions.dart';

/// Shop by occasion, top to bottom: the user's own first pick as a picture,
/// the rest as a list, a few to start with.
class OccasionList extends StatefulWidget {
  const OccasionList({
    super.key,
    required this.occasions,
    required this.onOpen,
  });

  /// Theirs first.
  final List<Occasion> occasions;
  final ValueChanged<Occasion> onOpen;

  @override
  State<OccasionList> createState() => _OccasionListState();
}

class _OccasionListState extends State<OccasionList> {
  static const _few = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final list = widget.occasions;
    final rest = (_all ? list.skip(1) : list.skip(1).take(_few - 1)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Semantics(
            header: true,
            child: Text('Shop by occasion', style: AppText.display(22)),
          ),
        ),
        const SizedBox(height: 14),
        _Lead(occasion: list.first, onTap: () => widget.onOpen(list.first)),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: Motion.dur(context, Motion.content),
          curve: Motion.out,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              for (final o in rest)
                _Row(
                  key: ValueKey(o.id),
                  occasion: o,
                  onTap: () => widget.onOpen(o),
                ),
            ],
          ),
        ),
        if (list.length > _few)
          TextAction(
            _all ? 'Show fewer' : 'All ${list.length} occasions',
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onTap: () => setState(() => _all = !_all),
          ),
      ],
    );
  }
}

class _Lead extends StatelessWidget {
  const _Lead({required this.occasion, required this.onTap});
  final Occasion occasion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 32;
    return Tap(
      onTap: onTap,
      semanticLabel: 'Fits for ${occasion.label}',
      scale: 0.985,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24 * context.palette.roundness),
          child: SizedBox(
            height: 212,
            width: double.infinity,
            child: ColoredBox(
              color: occasion.tint,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (occasion.image != null)
                    DripImage(
                      occasion.image!,
                      logicalWidth: width,
                      alignment: const Alignment(0, -0.15),
                      backdrop: false,
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.center,
                        colors: [Color(0xD90B0C12), Color(0x000B0C12)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          occasion.label,
                          style: AppText.display(26, lineHeight: 30),
                        ),
                        Text(
                          occasion.line,
                          style: AppText.manrope(14, lineHeight: 20),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.occasion, required this.onTap});
  final Occasion occasion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: 'Fits for ${occasion.label}',
      scale: 0.985,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(
                  16 * context.palette.roundness,
                ),
                child: SizedBox(
                  width: 108,
                  height: 82,
                  child: ColoredBox(
                    color: occasion.tint,
                    child: occasion.image == null
                        ? null
                        : DripImage(
                            occasion.image!,
                            logicalWidth: 108,
                            alignment: const Alignment(0, -0.2),
                            backdrop: false,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      occasion.label,
                      style: AppText.manrope(
                        18,
                        weight: FontWeight.w800,
                        lineHeight: 23,
                      ),
                    ),
                    Text(
                      occasion.line,
                      style: AppText.manrope(
                        13,
                        color: AppColors.muted,
                        lineHeight: 18,
                      ),
                    ),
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
