import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/push.dart';

void main() {
  test('push stays off and out of sight when the build has no Supabase or Firebase', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    expect(await c.read(pushAvailableProvider.future), isFalse);
    expect(c.read(pushProvider), isFalse);
  });
}
