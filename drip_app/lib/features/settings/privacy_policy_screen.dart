import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/top_bar.dart';

/// Drip's privacy policy, in plain words: what the app and the service behind
/// it collect, why, who helps run it, what stays on the phone, and the
/// choices the user has. Kept in step with what the code actually does
/// (Backend_app and this app); update [PrivacyPolicy.updated] with any change.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                DripTopBar(
                  title: 'PRIVACY',
                  height: 56,
                  leading: BackGlyph(
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      8,
                      20,
                      32 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      Text(
                        PrivacyPolicy.intro,
                        style: AppText.manrope(
                          17,
                          weight: FontWeight.w600,
                          lineHeight: 25,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Last updated ${PrivacyPolicy.updated}',
                        style: AppText.manrope(13, color: AppColors.muted),
                      ),
                      for (final section in PrivacyPolicy.sections)
                        _Section(section),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.section);
  final PolicySection section;

  @override
  Widget build(BuildContext context) {
    TextStyle body([Color color = AppColors.muted]) =>
        AppText.manrope(15, color: color, lineHeight: 23);
    return Padding(
      padding: const EdgeInsets.only(top: 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              section.title,
              style: AppText.manrope(
                20,
                weight: FontWeight.w800,
                lineHeight: 26,
              ),
            ),
          ),
          if (section.body != null) ...[
            const SizedBox(height: 8),
            Text(section.body!, style: body()),
          ],
          for (final (label, text) in section.points)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$label ',
                      style: AppText.manrope(
                        15,
                        weight: FontWeight.w700,
                        lineHeight: 23,
                      ),
                    ),
                    TextSpan(text: text, style: body()),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One part of the policy: a title, an optional lead, and labelled points.
class PolicySection {
  const PolicySection(this.title, {this.body, this.points = const []});
  final String title;
  final String? body;
  final List<(String, String)> points;
}

/// The policy's words, apart from the screen so they're easy to review.
abstract final class PrivacyPolicy {
  static const updated = '28 December 2026';

  static const intro =
      'What Drip knows about you, what it does with it, who else touches it, '
      'and how to get rid of it. We don’t sell your data and there are no '
      'ads in Drip.';

  static const sections = [
    PolicySection(
      'Photos of you',
      body:
          'Two different things in Drip use photos of you, and they work '
          'differently.',
      points: [
        (
          'Try-on photos are uploaded.',
          'If you choose to use try-on, the photos you add for it go to '
              'Drip’s private storage. Google Cloud’s AI (Vertex AI) uses '
              'them, with your height and sizes if you gave them, to make a '
              'full-body picture of you, your model, and then to show clothes '
              'on it.',
        ),
        (
          'Only you see them.',
          'Your photos, your model and your try-on pictures are visible to '
              'you and nobody else on Drip. If you share a try-on picture '
              'yourself, whoever you send it to can see it.',
        ),
        (
          'We keep them until you delete them.',
          'Settings, My photos and model, Delete removes the photos, the '
              'model and your permission to use them. Try-on pictures you’ve '
              'already made stay until you delete them, one by one. Deleting '
              'your account removes all of it.',
        ),
        (
          'Some are made overnight.',
          'If your plan includes new fits on you every morning, Drip makes '
              'those from your model without asking each time. Deleting your '
              'model stops them.',
        ),
        (
          'Try-on is for adults.',
          'You have to be 18 or older, and the photos have to be of you. We '
              'ask you to confirm both before anything is uploaded. Without '
              'your yes, there’s no try-on.',
        ),
        (
          'Selfie Coordinator shots stay on your phone.',
          'Selfies you take with the Selfie Coordinator are checked and '
              'kept on your phone, in the app’s own storage. Drip doesn’t '
              'upload them. You can delete them in Settings, and logging out '
              'deletes them all.',
        ),
      ],
    ),
    PolicySection(
      'What you give us',
      points: [
        (
          'Your account.',
          'You sign in with Google. Google gives us your email address, your '
              'name and your profile picture. You can set a different name, '
              'username, photo and bio in Drip.',
        ),
        (
          'Your style.',
          'What you answer when you set up Drip or change later: whose '
              'clothes you want to see, styles, colours you like and avoid, '
              'occasions, brands, what you usually spend, the style quiz, and '
              'the store apps you use. It picks and orders the fits you see.',
        ),
        (
          'Your sizes.',
          'Top, waist, shoe, height and shoulder width, if you add them. '
              'They’re stored with your account and used to make your model if '
              'you turn on try-on. Fits aren’t picked by size.',
        ),
        (
          'Your skin tone.',
          'Only if you add it, and only to work out which colours suit you. '
              'It’s stored with your account and nobody else sees it.',
        ),
        (
          'Your wardrobe.',
          'Photos of clothes you add, outfit photos you pick from your '
              'gallery and the day each was taken, pieces you save, and what '
              'you wore or plan to wear on which day. Drip only sees the '
              'photos you pick, never the rest of your gallery.',
        ),
        (
          'Your Studio fits and wishlist.',
          'The pieces you put together, the names and notes you give them, '
              'and the things you want.',
        ),
        (
          'Problems you report.',
          'What you write, the screen you were on, the app version, your '
              'phone’s system version, and the fit or piece it’s about if you '
              'leave that attached. Never your photos.',
        ),
      ],
    ),
    PolicySection(
      'What we collect as you use Drip',
      points: [
        (
          'What catches your eye.',
          'The fits you like, save, open or swipe past, and how long you '
              'look. That’s how your feed learns.',
        ),
        (
          'Usage.',
          'The names of things you do in Drip, such as loading a page of the '
              'feed, with a few rough details, tied to your account id. Not '
              'your photos, and not what you type.',
        ),
        (
          'Errors.',
          'When something breaks we record what went wrong and where in our '
              'code, the screen, the app version and your phone’s system '
              'version. We strip out emails, usernames, ids and anything you '
              'typed first, and never include screenshots or photos.',
        ),
        (
          'Which store apps you have.',
          'On Android, Drip checks your phone for a short list of store '
              'apps we link to (Myntra, AJIO, Amazon, Tata CLiQ and a few '
              'brands) so it can tick them for you. The check happens on your '
              'phone and looks for nothing else. Only the ones left ticked '
              'are saved.',
        ),
        (
          'Counters against abuse.',
          'How often your account calls our servers, kept for a short while.',
        ),
      ],
    ),
    PolicySection(
      'Who can see what',
      points: [
        (
          'Anyone on Drip.',
          'Your name, username, photo, bio, score, follower counts and the '
              'fits you publish. If you like someone’s fit, they can see it '
              'was you.',
        ),
        (
          'If your account is private.',
          'Only followers you’ve accepted see your fits. You can switch this '
              'in Settings.',
        ),
        (
          'Your wishlist: you decide.',
          '“Everyone” means anyone on Drip (or just your followers, if your '
              'account is private), “Followers” means people who follow you, '
              'and “Only me” means nobody else. '
              'It’s set to Followers until you change it. Your notes and '
              'sizes on wishlist items are shown with them.',
        ),
        (
          'Only you.',
          'Your photos, your model, your try-ons, your wardrobe, fits you '
              'haven’t published, your saves, your sizes, your skin tone and '
              'your style answers.',
        ),
      ],
    ),
    PolicySection(
      'What we do with your wardrobe photos',
      body:
          'Clothing photos are cut out on our own servers, then an AI model '
          'names the category, colour and season. For outfit photos from your '
          'gallery, your phone first sets aside ones that won’t work, and '
          'those never leave it. From the rest, our servers find each piece, '
          'cut it out and drop the faces and backgrounds. A cut-out piece, or '
          'the part of the photo around it, may be redrawn by an image model '
          'as a clean product picture. The outfit photos themselves are '
          'deleted from our servers within 24 hours of your pieces being '
          'ready.',
    ),
    PolicySection(
      'Who helps us run Drip',
      body: 'These services handle data for us, to do their job for Drip:',
      points: [
        (
          'Google Cloud.',
          'Runs our servers in Singapore, and makes your model and try-on '
              'pictures with Vertex AI, which may handle them on Google’s '
              'servers outside India while it works. The finished pictures '
              'are kept in private storage there, in Mumbai, or with '
              'Supabase.',
        ),
        (
          'Supabase.',
          'Sign-in, our database, and private storage for the photos you '
              'upload, in Singapore.',
        ),
        (
          'Google Gemini and Groq.',
          'Name what’s in your wardrobe photos, from the cut-out only, and '
              'write Taylor’s notes. Taylor gets the occasion and mood you '
              'choose and the details of the fit, not your wardrobe or photos.',
        ),
        (
          'Kaggle.',
          'A Google service where we run the image model that redraws '
              'wardrobe pieces.',
        ),
        (
          'Upstash and Inngest.',
          'A short-term cache, and the queue for work done in the background.',
        ),
        ('PostHog and Sentry.', 'Usage, and errors on our servers.'),
        ('GitHub.', 'Encrypted daily backups, kept for 14 days.'),
      ],
    ),
    PolicySection(
      'When you shop',
      body:
          'Buy links open the store’s own app or your browser, and the '
          'store’s privacy policy applies from there. Many go through '
          'Cuelinks, which tells the store you came from Drip and pays us a '
          'commission if you buy. The price you pay doesn’t change. The link '
          'carries the piece and the fit it came from, not who you are. '
          'Cuelinks tells us that a sale happened, not who bought.',
    ),
    PolicySection(
      'What stays on your phone',
      points: [
        ('Selfie Coordinator shots.', 'As above. They aren’t uploaded.'),
        (
          'Photos you haven’t sent yet.',
          'A try-on photo you pick stays on your phone until you agree and '
              'tap “Use these photos”.',
        ),
        (
          'Bits and pieces.',
          'Your theme, setup progress, unfinished Studio work, recent '
              'searches and reports waiting to be sent.',
        ),
      ],
    ),
    PolicySection(
      'How long we keep it',
      body:
          'As long as you have a Drip account, unless you delete it sooner. '
          'Deleting your account removes your data and files from our '
          'database and storage straight away, and from our encrypted backups '
          'within 14 days. Usage and error records are kept for a limited '
          'time by the services above.',
    ),
    PolicySection(
      'What you can do',
      points: [
        ('Change your answers.', 'Settings, Your style. Any time.'),
        ('Delete your photos and model.', 'Settings, My photos and model.'),
        (
          'Delete wardrobe pieces, fits, saves and wishlist items.',
          'From the thing itself.',
        ),
        ('Turn off notifications.', 'In your phone’s settings.'),
        (
          'Delete everything.',
          'Settings, Delete my account. It can’t be undone.',
        ),
        (
          'Ask us something.',
          'Settings, Report a problem, and pick “Something else”.',
        ),
      ],
    ),
    PolicySection(
      'If this changes',
      body:
          'We’ll update this page and its date. If it’s a change that '
          'matters, we’ll tell you in the app first.',
    ),
  ];
}
