import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'habit.dart';
import 'session.dart';

/// One city's confirmed total.
typedef CityDonation = ({String city, int total, int donors});

/// One line of the supporters wall. [name] is "Anonymous" unless the donor allowed their name.
typedef WallEntry = ({String name, String city, int amount, DateTime? at});

/// A pledge the person made: "I paid Rs 500". Pending until the developer confirms it.
@immutable
class MyDonation {
  const MyDonation({
    required this.id,
    required this.amount,
    required this.method,
    required this.status,
    required this.showName,
    required this.city,
    required this.at,
  });

  final String id, method, status;
  final int amount;
  final bool showName;
  final String? city;
  final DateTime at;

  bool get confirmed => status == 'confirmed';
  bool get pending => status == 'pending';

  factory MyDonation.fromRow(Map<String, dynamic> r) => MyDonation(
        id: r['id'] as String,
        amount: (r['amount'] as num).toInt(),
        method: r['method'] as String,
        status: r['status'] as String,
        showName: r['show_name'] as bool? ?? false,
        city: r['city'] as String?,
        at: DateTime.parse(r['created_at'] as String).toLocal(),
      );
}

const kPledgeMethods = {
  'jazzcash': 'JazzCash',
  'easypaisa': 'Easypaisa',
  'raast': 'Raast',
  'bank': 'Bank',
  'link': 'Payment link',
  'other': 'Other',
};

/// How many cups of coffee an amount is worth at [Config.coffeePrice], at least one.
int cupsFor(int rupees) => rupees <= 0 ? 0 : (rupees / Config.coffeePrice).round().clamp(1, 1 << 30);

/// "1 cup", "15 cups"
String cupsLabel(int n) => '$n ${n == 1 ? 'cup' : 'cups'}';

/// "Rs 4,500"
String rupees(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'Rs $b';
}

// ---------------------------------------------------------------- demo data

const _demoCities = <CityDonation>[
  (city: 'Lahore', total: 4500, donors: 9),
  (city: 'Karachi', total: 3300, donors: 7),
  (city: 'Islamabad', total: 1800, donors: 4),
  (city: 'Faisalabad', total: 600, donors: 2),
  (city: 'Multan', total: 250, donors: 1),
];

final _demoWall = <WallEntry>[
  (name: 'Hira', city: 'Lahore', amount: 1000, at: DateTime.now().subtract(const Duration(days: 1))),
  (name: 'Anonymous', city: 'Karachi', amount: 1000, at: DateTime.now().subtract(const Duration(days: 2))),
  (name: 'Zain', city: 'Karachi', amount: 500, at: DateTime.now().subtract(const Duration(days: 2))),
  (name: 'Anonymous', city: 'Lahore', amount: 500, at: DateTime.now().subtract(const Duration(days: 3))),
  (name: 'Mahnoor', city: 'Islamabad', amount: 300, at: DateTime.now().subtract(const Duration(days: 4))),
];

/// In demo mode a pledge just sits in memory so you can see the flow.
final demoPledgesProvider =
    NotifierProvider<_DemoPledges, List<MyDonation>>(_DemoPledges.new);

class _DemoPledges extends Notifier<List<MyDonation>> {
  @override
  List<MyDonation> build() => const [];
  void add(MyDonation d) => state = [d, ...state];
  void remove(String id) => state = [for (final d in state) if (d.id != id) d];
}

// ---------------------------------------------------------------- providers

final cityDonationsProvider = FutureProvider.autoDispose<List<CityDonation>>((ref) async {
  if (!Config.live) return _demoCities;
  final rows = await sb.from('city_donations').select();
  return [
    for (final r in rows)
      (
        city: r['city'] as String,
        total: (r['total'] as num).toInt(),
        donors: (r['donors'] as num).toInt(),
      ),
  ]..sort((a, b) => b.total.compareTo(a.total));
});

final donationWallProvider = FutureProvider.autoDispose<List<WallEntry>>((ref) async {
  if (!Config.live) return _demoWall;
  final rows = await sb.from('donation_wall').select();
  return [
    for (final r in rows)
      (
        name: r['name'] as String,
        city: r['city'] as String? ?? '',
        amount: (r['amount'] as num).toInt(),
        at: r['confirmed_at'] == null ? null : DateTime.parse(r['confirmed_at'] as String).toLocal(),
      ),
  ];
});

/// Confirmed coffee money this calendar month, in rupees. Demo mode shows a sample.
final coffeeMonthProvider = FutureProvider.autoDispose<int>((ref) async {
  if (!Config.live) return 7 * Config.coffeePrice;
  final row = await sb.from('coffee_month').select('total').single();
  return (row['total'] as num).toInt();
});

/// Whether this is a good moment to mention coffee after a vote: a happy moment
/// (the 5th vote ever, every 20th after that, or the first vote on day 3 or 7 of a streak),
/// at most once a day, and never before someone has used the app a bit.
bool coffeeMomentDue(Habit h, SharedPreferences prefs, DateTime now) {
  if (!Config.showDonate || h.total < 5) return false;
  if (prefs.getString(_askedKey) == dayKey(now)) return false;
  final milestone = h.total == 5 || h.total % 20 == 0;
  final streakDay = h.today == 1 && (h.streak == 3 || h.streak == 7);
  return milestone || streakDay;
}

Future<void> markCoffeeAsked(SharedPreferences prefs, DateTime now) => prefs.setString(_askedKey, dayKey(now));

const _askedKey = 'coffee.asked';

final myDonationsProvider = FutureProvider.autoDispose<List<MyDonation>>((ref) async {
  if (!Config.live) return ref.watch(demoPledgesProvider);
  final rows = await sb.from('donations').select().order('created_at', ascending: false);
  return [for (final r in rows) MyDonation.fromRow(r)];
});

/// Adds a pledge. Returns null on success, or a short reason to show the person.
Future<String?> addPledge(
  WidgetRef ref, {
  required int amount,
  required String method,
  String? reference,
  required bool showName,
  required String? city,
}) async {
  if (!Config.live) {
    ref.read(demoPledgesProvider.notifier).add(MyDonation(
          id: 'demo-${DateTime.now().microsecondsSinceEpoch}',
          amount: amount,
          method: method,
          status: 'pending',
          showName: showName,
          city: city,
          at: DateTime.now(),
        ));
    return null;
  }
  try {
    await sb.from('donations').insert({
      'amount': amount,
      'method': method,
      if (reference != null && reference.trim().isNotEmpty) 'reference': reference.trim(),
      'show_name': showName,
    });
    ref.invalidate(myDonationsProvider);
    return null;
  } on PostgrestException catch (e) {
    if (e.code == 'P0001') return e.message; // a rate limit, worded by the database
    // 42501 is the row level security refusal: too many pledges waiting.
    return e.code == '42501'
        ? 'You already have 5 pledges waiting. Wait until they are confirmed.'
        : 'Could not save that. Check the amount and try again.';
  } catch (_) {
    return 'Could not save that. Check your connection.';
  }
}

Future<bool> withdrawPledge(WidgetRef ref, MyDonation d) async {
  if (!Config.live) {
    ref.read(demoPledgesProvider.notifier).remove(d.id);
    return true;
  }
  try {
    await sb.from('donations').delete().eq('id', d.id);
    ref.invalidate(myDonationsProvider);
    return true;
  } catch (_) {
    return false;
  }
}

// ---------------------------------------------------------------- share text

String _tail() {
  final link = Config.appUrl;
  return link.isEmpty ? '' : ' $link';
}

/// "Lahore leads the VibeSync coffee board with 15 cups. Karachi is next with 11 cups. Which city buys the next round?"
String rankingShareText(List<CityDonation> rows) {
  if (rows.isEmpty) return 'Which city will be first on the VibeSync coffee board?${_tail()}';
  final top = rows.first;
  final next = rows.length > 1 ? ' ${rows[1].city} is next with ${cupsLabel(cupsFor(rows[1].total))}.' : '';
  return '${top.city} leads the VibeSync coffee board with ${cupsLabel(cupsFor(top.total))}.$next Which city buys the next round?${_tail()}';
}

/// "I bought the VibeSync developer a coffee from Lahore. Lahore is #1 on the board."
String donationShareText(MyDonation d, List<CityDonation> rows) {
  final rank = d.city == null ? -1 : rows.indexWhere((r) => r.city == d.city);
  final where = d.city == null ? '' : ' from ${d.city}';
  final standing = rank == -1 ? '' : ' ${d.city} is #${rank + 1} on the board.';
  final n = cupsFor(d.amount);
  final what = n <= 1 ? 'a coffee' : '$n coffees';
  return 'I bought the VibeSync developer $what$where.$standing Put your city on the coffee board.${_tail()}';
}
