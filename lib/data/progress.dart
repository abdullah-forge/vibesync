import 'package:flutter/foundation.dart';

/// One thing a profile can still do. [done] steps count toward the meter.
@immutable
class ProfileStep {
  const ProfileStep(this.id, this.label, this.done);
  final String id, label;
  final bool done;
}

/// The profile checklist. Signing up already did the first two, which is true, and which is
/// why the meter never starts at zero.
List<ProfileStep> profileSteps({
  required bool hasPhoto,
  required bool hasBio,
  required bool cityPicked,
  required int votes,
  required int friends,
}) =>
    [
      const ProfileStep('account', 'Create your account', true),
      ProfileStep('city', 'Pick your city', cityPicked),
      ProfileStep('photo', 'Add a photo', hasPhoto),
      ProfileStep('bio', 'Write your taste in one line', hasBio),
      ProfileStep('vote', 'Cast your first vote', votes > 0),
      ProfileStep('friend', 'Add a friend', friends > 0),
    ];

@immutable
class BadgeInfo {
  const BadgeInfo(this.name, this.how, this.have, this.need);
  final String name, how;
  final int have, need;
  bool get earned => have >= need;
}

/// Badges come only from things you really did. [bestStreak] is in days, [crowdAgree] is how
/// many of your picks ended with the majority.
List<BadgeInfo> badgesFor({
  required int votes,
  required int bestStreak,
  required int crowdAgree,
  required int started,
  required int friends,
  int coffees = 0,
  int likes = 0,
}) =>
    [
      BadgeInfo('First vote', 'Vote in a battle', votes, 1),
      BadgeInfo('On a roll', 'Vote 3 days in a row', bestStreak, 3),
      BadgeInfo('Week streak', 'Vote 7 days in a row', bestStreak, 7),
      BadgeInfo('Called it', 'Pick the winning side 5 times', crowdAgree, 5),
      BadgeInfo('Battle starter', 'Start a battle', started, 1),
      BadgeInfo('Connector', 'Make 3 friends', friends, 3),
      BadgeInfo('Ten favourites', 'Like 10 songs', likes, 10),
      BadgeInfo('Coffee buyer', 'Buy the developer a coffee', coffees, 1),
    ];
