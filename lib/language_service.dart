import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageService {
  static final ValueNotifier<Locale> currentLocale = ValueNotifier<Locale>(
    const Locale('en'),
  );

  static Future<void> loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();

    final savedLanguage = prefs.getString('app_language') ?? 'en';

    currentLocale.value = Locale(savedLanguage);
  }

  static Future<void> changeLanguage(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('app_language', languageCode);

    currentLocale.value = Locale(languageCode);
  }
}
