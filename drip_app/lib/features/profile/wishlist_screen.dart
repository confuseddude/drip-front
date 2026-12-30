import 'package:flutter/material.dart';

import '../../routing/main_shell.dart';
import 'page_kit.dart';
import 'profile_view.dart';
import 'wishlist_section.dart';

/// The user's own wishlist on its own page (`/wishlist`), for links from
/// elsewhere in the app.
class WishlistScreen extends StatelessWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context) => ShellPage(
    child: LayoutBuilder(
      builder: (context, box) => CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: PageHead('Wishlist', back: true)),
          MyWishlist(side: profileSide(box.maxWidth)),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    ),
  );
}
