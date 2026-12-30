import 'dart:async';

import 'package:flutter/material.dart';

import '../motion.dart';

/// Pages that turn by themselves while they're on screen, round and round,
/// and by hand any time.
///
/// It waits while a finger is on it, while something covers it, and while
/// less than half of it is in view. With reduced motion or a screen reader on
/// it never moves by itself.
class AutoPager extends StatefulWidget {
  const AutoPager({
    super.key,
    required this.count,
    required this.itemBuilder,
    this.every = const Duration(milliseconds: 3800),
    this.onPage,
  });
  final int count;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final Duration every;

  /// The page now showing (0 … [count] - 1).
  final ValueChanged<int>? onPage;

  @override
  State<AutoPager> createState() => _AutoPagerState();
}

class _AutoPagerState extends State<AutoPager> {
  /// Far enough in that nobody swipes back to the first page.
  static const _laps = 500;

  late final _pc = PageController(initialPage: widget.count * _laps);
  Timer? _timer;
  int _fingers = 0;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  /// A full turn from now: also after a touch, so it never moves under one.
  void _wait() {
    _timer?.cancel();
    if (widget.count > 1) _timer = Timer.periodic(widget.every, (_) => _turn());
  }

  bool get _seen {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.sizeOf(context).height;
    final shown =
        (top + box.size.height).clamp(0.0, screen) - top.clamp(0.0, screen);
    return shown >= box.size.height * 0.5;
  }

  void _turn() {
    if (!mounted || _fingers > 0 || !_pc.hasClients) return;
    if (Motion.reduced(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !_seen) {
      return;
    }
    _pc.nextPage(
      duration: const Duration(milliseconds: 620),
      curve: Motion.inOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _fingers++,
      onPointerUp: (_) => _lift(),
      onPointerCancel: (_) => _lift(),
      child: PageView.builder(
        controller: _pc,
        // One page can't go round.
        itemCount: widget.count == 1 ? widget.count * _laps + 1 : null,
        physics: widget.count == 1
            ? const NeverScrollableScrollPhysics()
            : null,
        // The next picture is ready before its turn.
        allowImplicitScrolling: true,
        onPageChanged: (i) => widget.onPage?.call(i % widget.count),
        itemBuilder: (context, i) =>
            widget.itemBuilder(context, i % widget.count),
      ),
    );
  }

  void _lift() {
    if (_fingers > 0) _fingers--;
    if (_fingers == 0) _wait();
  }
}
