import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/platform/shop_link.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/top_bar.dart';
import '../../routing/main_shell.dart';
import '../home/feed_controller.dart';
import '../home/occasions.dart';
import '../session/session_controller.dart';
import '../settings/settings_screen.dart';
import 'onboarding_data.dart';
import 'onboarding_widgets.dart';
import 'question_steps.dart';
import 'taste.dart';

/// The parts of a user's style, editable any time: the questions onboarding
/// asks, plus what they already own.
enum StylePart {
  who('Dress me for', 'Whose clothes lead your feed.'),
  style('Style', 'Tap everything you’d actually wear out.'),
  colours('Colours', 'Tap to love it. Tap again to ban it for good.'),
  occasions('Occasions', 'What you get dressed for most.'),
  brands('Brands', 'Fits with these come up first.'),
  spend('Budget', 'What you’re usually fine paying for one piece.'),
  apps(
    'Shopping apps',
    'Fits you can buy there come up more, and pieces open in the store’s app '
        'when you have it.',
  ),
  sizes(
    'Sizes',
    'How it sits shapes your feed. The sizes shape your model when you try '
        'things on.',
  ),
  skin('Skin tone', 'For colour theory: the shades that light you up.'),
  closet('Your closet', 'What you already own, so the feed builds on it.');

  const StylePart(this.label, this.body);
  final String label;
  final String body;
}

/// What's saved for [part], in a few words.
String stylePartSummary(
  StylePart part,
  OnboardingState p, {
  List<(String, String)> apps = const [],
}) {
  String or(Iterable<String> items, [String none = 'Not set']) =>
      items.isEmpty ? none : listed(items.toList());
  String words(Iterable<String> items) => capitalised(or(midSentence(items)));
  return switch (part) {
    StylePart.who => switch (p.gender) {
      'male' => 'Men’s',
      'female' => 'Women’s',
      'unspecified' => 'Both',
      _ => 'Not set',
    },
    StylePart.style => words(OnboardingData.styleLabels(p.moodIds, p.genres)),
    StylePart.colours => words([
      for (final c in OnboardingData.colours)
        if (p.paletteIds.contains(c.id)) c.name,
      for (final c in p.customColours)
        if (p.paletteIds.contains(c.id)) c.name,
    ]),
    StylePart.occasions => words([
      for (final o in Occasions.all)
        if (p.occasions.contains(o.id)) o.label,
    ]),
    StylePart.brands => or(p.brands),
    StylePart.spend =>
      !p.budgetSet
          ? 'Not set'
          : p.budget >= OnboardingData.budgetMax
          ? 'No limit'
          : 'Around ₹${_thousands(p.budget)}',
    StylePart.apps => or([
      for (final (id, label) in apps)
        if (p.shoppingApps.contains(id)) label,
    ]),
    StylePart.sizes => switch ([
      ?p.sizes.top,
      if (p.sizes.waistIn != null) '${p.sizes.waistIn} in',
      if (p.sizes.shoe != null) 'UK ${p.sizes.shoe}',
    ]) {
      [] => 'Not set',
      final s => s.join(', '),
    },
    StylePart.skin => p.skinTone == null ? 'Not set' : 'Set',
    StylePart.closet => or([...p.clothes, ...p.accessories]),
  };
}

String _thousands(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// Settings → Your style: everything Drip dresses you by, each a tap from
/// being changed. The same picks onboarding made (one source of truth,
/// `onboardingProvider`), saved to the account.
class StyleScreen extends ConsumerWidget {
  const StyleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picks = ref.watch(onboardingProvider);
    final apps = [
      for (final a in ref.watch(shoppingAppOptionsProvider)) (a.id, a.label),
    ];
    final line = tasteLine(picks);
    return ShellPage(
      child: Column(
        children: [
          const DripTopBar(title: 'YOUR STYLE', leading: BackGlyph()),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                0,
                12,
                0,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                  child: Text(
                    line == null
                        ? 'Tell Drip how you dress and your feed follows.'
                        : '$line.',
                    style: AppText.manrope(
                      20,
                      weight: FontWeight.w800,
                      lineHeight: 27,
                    ),
                  ),
                ),
                SettingsGroup(
                  children: [
                    for (final p in StylePart.values)
                      SettingsRow(
                        label: p.label,
                        value: stylePartSummary(p, picks, apps: apps),
                        last: p == StylePart.values.last,
                        onTap: () => context.push('/style/${p.name}'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One part of the style, edited with the very controls onboarding uses.
/// Nothing reaches the account until Save; leaving with changes asks first,
/// and discarding puts every pick back as it was.
class StylePartScreen extends ConsumerStatefulWidget {
  const StylePartScreen({super.key, required this.part});
  final StylePart part;

  @override
  ConsumerState<StylePartScreen> createState() => _StylePartScreenState();
}

class _StylePartScreenState extends ConsumerState<StylePartScreen> {
  late final OnboardingState _before = ref.read(onboardingProvider);
  bool _saving = false;

  static String _all(OnboardingState s) =>
      jsonEncode([s.toPrefs(), s.skinTone]);

  bool get _dirty => _all(ref.read(onboardingProvider)) != _all(_before);

  /// The feed can't do without a style: one pick at least.
  bool _missing(OnboardingState p) =>
      widget.part == StylePart.style && p.styleTags.isEmpty;

  Future<void> _leave() async {
    if (_saving) return;
    if (_dirty) {
      final discard = await showDripConfirm(
        context,
        title: 'DISCARD CHANGES?',
        message: 'This goes back to how it was.',
        confirmLabel: 'DISCARD',
      );
      if (!discard || !mounted) return;
      await ref
          .read(onboardingProvider.notifier)
          .restore(_before.toPrefs(), skinTone: _before.skinTone);
    }
    if (mounted) context.pop();
  }

  Future<void> _save() async {
    if (!_dirty) {
      context.pop();
      return;
    }
    Haptics.commit();
    setState(() => _saving = true);
    try {
      await ref.read(sessionProvider.notifier).savePicks();
      // The Scroll ranks on these: start it fresh.
      ref.invalidate(scrollFeedProvider);
      if (!mounted) return;
      showDripToast(context, 'Saved. Your feed is catching up');
      context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDripToast(
        context,
        'Couldn’t save. Check your connection and try again',
      );
    }
  }

  Widget _body() => switch (widget.part) {
    StylePart.who => const WhoStep(),
    StylePart.style => const StyleStep(),
    StylePart.colours => const ColoursStep(),
    StylePart.occasions => const OccasionsStep(),
    StylePart.brands => const BrandsStep(),
    StylePart.spend => const SpendStep(),
    StylePart.apps => const AppsStep(),
    StylePart.sizes => const SizesStep(),
    StylePart.skin => const SkinStep(),
    StylePart.closet => const ClosetStep(),
  };

  @override
  Widget build(BuildContext context) {
    final picks = ref.watch(onboardingProvider);
    final missing = _missing(picks);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  DripTopBar(
                    title: widget.part.label.toUpperCase(),
                    leading: BackGlyph(onTap: _leave),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.part.body,
                            style: AppText.manrope(
                              15,
                              color: AppColors.muted,
                              lineHeight: 21,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _body(),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 16),
                    child: BigButton(
                      missing ? 'Pick at least one' : 'Save',
                      loading: _saving,
                      onPressed: missing ? null : _save,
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

/// `/style/colours` → [StylePart.colours]; anything unknown → null.
StylePart? stylePartFrom(String? name) =>
    StylePart.values.where((p) => p.name == name).firstOrNull;
