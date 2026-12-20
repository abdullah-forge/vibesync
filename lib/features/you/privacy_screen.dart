import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../ui/bits.dart';

/// Plain words on what VibeSync keeps, the rules, and what you can do about it.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = <(String, List<String>)>[
    (
      'What we keep',
      [
        'Your name, username, city, email, optional photo and one-line bio.',
        'Your votes. Other people only ever see totals, never who voted for what.',
        'Your friend links and blocks.',
        'Battles you start, and coffee entries you add.',
        'Your liked songs and playlists. Only you can see them in the app.',
        'The developer can see all of this in the database, including each vote and messages still '
            'waiting for delivery, and looks only to handle reports and coffees.',
      ],
    ),
    (
      'Chats',
      [
        'Chat history lives on your phone. The server holds a message only until the other phone collects it, then deletes it.',
        'Messages are not end-to-end encrypted, so do not send passwords or anything private.',
        'Notifications are off until you switch them on in You. Then Google\'s Firebase gets an address for your phone '
            'and sends a ping that a message or request arrived. The ping never says who from or what it says.',
        'On iPhone, add VibeSync to your Home Screen (Share, Add to Home Screen). Safari wipes a website\'s data after 7 days without use.',
      ],
    ),
    (
      'Rules',
      [
        'No spam or ads, no bullying, hate or threats, no sexual content, and no pretending to be someone else.',
        'Battle names come from real songs and albums. Keep the rest friendly.',
      ],
    ),
    (
      'Reporting',
      [
        'Use the "⋯" on a battle, the menu in a chat, or press and hold a message.',
        'Reports go only to the developer. The person is never told who reported them.',
        'A battle someone started is hidden straight away once three people with accounts older than three days report it, until the developer looks at it.',
      ],
    ),
    (
      'Your choices',
      [
        'Block anyone from their chat or their friend request. Unblock them under You, Blocked people.',
        'Sending a friend request shows them your profile. You see their photo and bio only once they accept.',
        'Remove a battle you started within its first hour.',
        'Delete your account under You at any time. Your login, profile, friends, waiting messages, votes, likes, playlists and unconfirmed coffees go, and this phone forgets your chats and recently played songs. Vote totals keep their numbers without your name, and confirmed coffees stay on the board as Anonymous.',
      ],
    ),
    (
      'Music',
      [
        'Search, 30 second previews and some artwork come from Apple Music. Other covers come from the Cover Art Archive.',
        'Full songs come from Audius, Jamendo and the Internet Archive (only music its artists released under a Creative Commons licence). Your phone asks those sites directly, so they see your address and what you searched for, as any website would. Each song shows who made it and under which licence.',
        'Coffee money goes to the developer. It is not a registered charity, and the app never touches your money.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(S.pad, 6, S.pad, 40),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                dim: true,
                onTap: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(0, 10, 18, 10),
                  child: Icon(Icons.arrow_back_ios_new, size: 20, color: C.ink),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text('Privacy and rules', style: T.display(30)),
            const SizedBox(height: 8),
            Text('Short version: we keep what the app needs, and nothing is sold.', style: T.body(15, color: C.muted)),
            for (final (title, lines) in _sections) ...[
              const SizedBox(height: 26),
              Text(title, style: T.display(20, w: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 10),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle),
                        ),
                      ),
                      Expanded(
                        child: Text(line, style: T.body(15, color: C.ink, h: 1.45)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
