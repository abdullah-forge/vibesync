import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/habit.dart';
import 'package:vibesync/core/config.dart';
import 'package:vibesync/data/donations.dart';

void main() {
  test('rupees groups thousands', () {
    expect(rupees(50), 'Rs 50');
    expect(rupees(4500), 'Rs 4,500');
    expect(rupees(1000000), 'Rs 1,000,000');
  });

  test('a donations row becomes a pledge', () {
    final d = MyDonation.fromRow({
      'id': 'd1',
      'amount': 500,
      'method': 'jazzcash',
      'status': 'confirmed',
      'show_name': true,
      'city': 'Lahore',
      'created_at': '2026-12-17T10:00:00+00:00',
    });
    expect(d.confirmed, isTrue);
    expect(d.pending, isFalse);
    expect(d.showName, isTrue);
    expect(d.city, 'Lahore');
  });

  test('ranking share text names the leader and the runner up', () {
    const rows = <CityDonation>[
      (city: 'Lahore', total: 4500, donors: 9),
      (city: 'Karachi', total: 3300, donors: 7),
    ];
    final text = rankingShareText(rows);
    // At the default Rs 249 a cup: 4500 is 18 cups, 3300 is 13 cups.
    expect(text, contains('Lahore leads the VibeSync coffee board with 18 cups.'));
    expect(text, contains('Karachi is next with 13 cups.'));
    expect(text, contains('Which city buys the next round?'));
  });

  test('ranking share text with nobody on the board invites the first city', () {
    expect(rankingShareText(const []), startsWith('Which city will be first'));
  });

  test('a donation share text says where the city stands', () {
    final d = MyDonation(
      id: 'd',
      amount: 500,
      method: 'raast',
      status: 'confirmed',
      showName: false,
      city: 'Karachi',
      at: DateTime(2026, 12, 17),
    );
    const rows = <CityDonation>[
      (city: 'Lahore', total: 4500, donors: 9),
      (city: 'Karachi', total: 3300, donors: 7),
    ];
    final text = donationShareText(d, rows);
    expect(text, contains('bought the VibeSync developer 2 coffees from Karachi.'));
    expect(text, contains('Karachi is #2 on the board.'));
  });

  test('cups round to the nearest and are never zero for a real amount', () {
    expect(cupsFor(0), 0);
    expect(cupsFor(50), 1); // a small amount still counts as one cup
    expect(cupsFor(249), 1);
    expect(cupsFor(450), 2);
    expect(Config.coffeePrice, 249);
    expect(cupsLabel(1), '1 cup');
    expect(cupsLabel(3), '3 cups');
  });

  group('the coffee moment', () {
    final now = DateTime(2027, 1, 10, 21);
    Habit h({int total = 5, int streak = 1, int today = 1}) =>
        Habit(total: total, streak: streak, best: streak, today: today, lastDay: dayKey(now));

    test('never before five votes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(coffeeMomentDue(h(total: 4), prefs, now), isFalse);
      expect(coffeeMomentDue(h(total: 5), prefs, now), isTrue);
    });

    test('only at happy moments: 5th vote, every 20th, first vote on streak day 3 or 7', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(coffeeMomentDue(h(total: 6), prefs, now), isFalse);
      expect(coffeeMomentDue(h(total: 40), prefs, now), isTrue);
      expect(coffeeMomentDue(h(total: 9, streak: 3, today: 1), prefs, now), isTrue);
      expect(coffeeMomentDue(h(total: 9, streak: 3, today: 2), prefs, now), isFalse);
    });

    test('at most once a day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await markCoffeeAsked(prefs, now);
      expect(coffeeMomentDue(h(total: 5), prefs, now), isFalse);
      expect(coffeeMomentDue(h(total: 40), prefs, now.add(const Duration(days: 1))), isTrue);
    });
  });
}
