import 'package:shared_preferences/shared_preferences.dart';

class LegacyAuthCleanup {
  static Future<void> run() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove('local_accounts');
    await prefs.remove('local_current_user');

    if (prefs.containsKey('local_accounts') ||
        prefs.containsKey('local_current_user')) {
      throw StateError('Legacy authentication cleanup failed.');
    }
  }
}
