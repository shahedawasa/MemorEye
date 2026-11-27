import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class LocalAuthService {
  static const String _accountsKey = 'local_accounts';
  static const String _currentUserKey = 'local_current_user';

  // Create a new local account
  static Future<String?> register({
    required String fullName,
    required String email,
    required String password,
    required String accountType,
    required String deviceId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final accountsJson = prefs.getString(_accountsKey);
    final List<dynamic> accounts = accountsJson == null
        ? []
        : jsonDecode(accountsJson);

    final normalizedEmail = email.trim().toLowerCase();

    final existingAccount = accounts.any(
      (account) => account['email'] == normalizedEmail,
    );

    if (existingAccount) {
      return 'email-already-exists';
    }

    final newAccount = {
      'fullName': fullName.trim(),
      'email': normalizedEmail,
      'password': password,
      'accountType': accountType,
      'deviceId': deviceId.trim(),
    };

    accounts.add(newAccount);

    await prefs.setString(_accountsKey, jsonEncode(accounts));

    return null;
  }

  // Login using a locally saved account
  static Future<Map<String, dynamic>?> login({
    required String email,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final accountsJson = prefs.getString(_accountsKey);

    if (accountsJson == null) return null;

    final List<dynamic> accounts = jsonDecode(accountsJson);

    for (final account in accounts) {
      if (account['email'] == email.trim().toLowerCase() &&
          account['password'] == password) {
        final user = Map<String, dynamic>.from(account);

        await prefs.setString(_currentUserKey, jsonEncode(user));

        return user;
      }
    }

    return null;
  }

  // Get the currently logged-in user
  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();

    final userJson = prefs.getString(_currentUserKey);

    if (userJson == null) return null;

    return Map<String, dynamic>.from(jsonDecode(userJson));
  }

  // Logout
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserKey);
  }
}
