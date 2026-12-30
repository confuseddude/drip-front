import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../motion.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';

/// Loading indicator in the Drip visual language: the brand's red drop (the
/// dot of the wordmark's "i") swells and settles, with a soft ripple. One
/// element, one rhythm, so every wait reads as the same product.
class LoadingState extends StatefulWidget {
  const LoadingState({super.key, this.label = '', this.compact = false});
  final String label;
  final bool compact;

  @override
  State<LoadingState> createState() => _LoadingStateState();
}

class _LoadingStateState extends State<LoadingState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final reduced = Motion.reduced(context);
    final size = widget.compact ? 10.0 : 14.0;
    final drop = SizedBox(
      width: size * 3,
      height: size * 3,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = reduced ? 0.5 : _c.value;
          // Swell fast, settle slow: ease-out on the rise.
          final swell = Curves.easeOutCubic.transform(t < 0.4 ? t / 0.4 : 1);
          final settle = t < 0.4 ? 0.0 : (t - 0.4) / 0.6;
          final scale = 0.78 + 0.22 * swell - 0.06 * settle;
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: (1 - t) * 0.5,
                child: Container(
                  width: size * (1 + t * 1.8),
                  height: size * (1 + t * 1.8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 1),
                  ),
                ),
              ),
              Transform.scale(
                scale: scale,
                child: Container(
                  width: size,
                  height: size * 0.86,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(size),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.45),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (widget.compact) return Center(child: drop);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          drop,
          if (widget.label.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              widget.label,
              textAlign: TextAlign.center,
              style: AppText.manrope(13, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nothing-to-show placeholder with an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.glyph,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;

  /// A mark above the title, for the few screens that have one.
  final String? glyph;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.dur(context, Motion.content),
            curve: Motion.out,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 8 * (1 - t)),
                child: child,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (glyph != null) ...[
                  Text(glyph!, style: AppText.inter(26, color: p.accent)),
                  const SizedBox(height: 14),
                ],
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppText.display(20, lineHeight: 26),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppText.manrope(
                    14.5,
                    color: AppColors.muted,
                    lineHeight: 22,
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(height: 24),
                  AppButton(
                    label: actionLabel!,
                    onPressed: onAction,
                    caps: false,
                    height: 50,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Failure state with a retry action.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.onRetry,
    this.message = 'Check your connection and try again.',
  });
  final VoidCallback onRetry;
  final String message;

  /// Uses the API's own wording when [error] came from it.
  factory ErrorState.from(Object? error, {required VoidCallback onRetry}) =>
      error is ApiException
      ? ErrorState(onRetry: onRetry, message: error.friendly)
      : ErrorState(onRetry: onRetry);

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      title: "That didn't load",
      message: message,
      actionLabel: 'Try again',
      onAction: onRetry,
    );
  }
}

/// Renders an [AsyncValue] with the Drip loading / error states.
extension AsyncValueUi<T> on AsyncValue<T> {
  Widget whenDrip({
    required Widget Function(T data) data,
    required VoidCallback onRetry,
    String loadingLabel = '',
    String? errorMessage,
  }) {
    return when(
      data: data,
      loading: () => LoadingState(label: loadingLabel),
      error: (e, _) => errorMessage == null
          ? ErrorState.from(e, onRetry: onRetry)
          : ErrorState(onRetry: onRetry, message: errorMessage),
    );
  }
}
