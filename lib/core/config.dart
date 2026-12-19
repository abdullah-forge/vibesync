import 'package:flutter/foundation.dart';

/// Build-time settings. Pass them with `--dart-define-from-file=env.json`
/// (see supabase/SETUP.md). Without a Supabase URL and key the app runs in
/// demo mode: sample data, no login.
abstract final class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');
  static const _appUrl = String.fromEnvironment('APP_URL');

  // Where coffee money goes. All optional. The app never handles money: it shows these
  // so people can pay you through their own wallet, bank or a link you made elsewhere.
  static const donateLink = String.fromEnvironment('DONATE_LINK');
  static const donateName = String.fromEnvironment(
    'DONATE_NAME',
  ); // name on the account
  static const donateJazzcash = String.fromEnvironment('DONATE_JAZZCASH');
  static const donateEasypaisa = String.fromEnvironment('DONATE_EASYPAISA');
  static const donateRaast = String.fromEnvironment('DONATE_RAAST');
  static const donateBank = String.fromEnvironment('DONATE_BANK');

  /// What one cup of coffee costs, in rupees. Only a suggestion: any amount works.
  static const coffeePrice = int.fromEnvironment('COFFEE_PRICE', defaultValue: 249);

  /// Optional monthly goal in cups, and what it pays for ("the domain and the server").
  /// Leave COFFEE_GOAL at 0 to show no goal at all: never a made-up target.
  static const coffeeGoal = int.fromEnvironment('COFFEE_GOAL');
  static const coffeeGoalFor = String.fromEnvironment('COFFEE_GOAL_FOR');

  static bool get donateConfigured => [
    donateLink,
    donateJazzcash,
    donateEasypaisa,
    donateRaast,
    donateBank,
  ].any((s) => s.isNotEmpty);

  /// Demo mode shows the button with a placeholder so you can see it. A live app hides
  /// it until you have added real details, so nobody is shown an empty donate sheet.
  static bool get showDonate => donateConfigured || !live;

  static bool get live => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// Where friends open the app. On the web, falls back to the page's own address.
  static String get appUrl {
    if (_appUrl.isNotEmpty) return _appUrl.replaceAll(RegExp(r'/+$'), '');
    return kIsWeb ? Uri.base.origin : '';
  }

  /// Link to one battle. Opening it on the web jumps straight to that battle.
  static String battleLink(String id) =>
      appUrl.isEmpty ? '' : '$appUrl/?battle=$id';
}
