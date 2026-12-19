import 'package:flutter/foundation.dart';

@immutable
class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.name,
    required this.city,
    this.bio,
    this.avatarV = 0,
    this.avatar,
    this.supporter = false,
  });
  final String id, username, name, city;
  final String? bio;

  /// Goes up every time the person changes their picture, so a phone only downloads it when it is new.
  final int avatarV;

  /// The picture itself (base64 JPEG), filled in from the phone's own cache. Never part of the saved list.
  final String? avatar;

  /// Bought a coffee (confirmed) and agreed to be named: a lime ring around their picture.
  final bool supporter;

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        username: j['username'] as String? ?? '',
        name: j['name'] as String? ?? '',
        city: j['city'] as String? ?? 'Other',
        bio: j['bio'] as String?,
        avatarV: (j['avatar_v'] as num?)?.toInt() ?? 0,
        supporter: j['supporter'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'name': name,
        'city': city,
        if (bio != null) 'bio': bio,
        'avatar_v': avatarV,
        if (supporter) 'supporter': true,
      };

  Profile withAvatar(String? data) => Profile(
        id: id,
        username: username,
        name: name,
        city: city,
        bio: bio,
        avatarV: avatarV,
        avatar: data,
        supporter: supporter,
      );
}

enum LinkState { friend, incoming, outgoing }

/// One row of "people I am connected to": a friend, a request waiting for me, or one I sent.
@immutable
class FriendLink {
  const FriendLink({required this.linkId, required this.who, required this.state});
  final String linkId;
  final Profile who;
  final LinkState state;

  factory FriendLink.fromJson(Map<String, dynamic> j) => FriendLink(
        linkId: j['linkId'] as String,
        who: Profile.fromJson(Map<String, dynamic>.from(j['who'] as Map)),
        state: LinkState.values.firstWhere((s) => s.name == j['state'], orElse: () => LinkState.friend),
      );

  Map<String, dynamic> toJson() => {'linkId': linkId, 'who': who.toJson(), 'state': state.name};
}

/// One chat message, as kept on the phone.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.from,
    required this.to,
    required this.body,
    required this.at,
    this.battleId,
  });

  final String id, from, to, body;
  final DateTime at;
  final String? battleId;

  bool isMine(String me) => from == me;

  /// A row of the `messages` table.
  factory ChatMessage.fromRow(Map<String, dynamic> r) => ChatMessage(
        id: r['id'] as String,
        from: r['sender'] as String,
        to: r['recipient'] as String,
        body: r['body'] as String,
        at: DateTime.parse(r['created_at'] as String).toLocal(),
        battleId: r['battle_id'] as String?,
      );

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String,
        from: j['from'] as String,
        to: j['to'] as String,
        body: j['body'] as String,
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
        battleId: j['battle'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'from': from,
        'to': to,
        'body': body,
        'at': at.millisecondsSinceEpoch,
        if (battleId != null) 'battle': battleId,
      };
}
