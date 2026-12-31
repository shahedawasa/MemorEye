import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'signup_screen.dart';

import 'package:flutter/foundation.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';

import 'language_service.dart';
import 'session_gate.dart';

import 'package:firebase_core/firebase_core.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'firebase_options.dart';

import 'legacy_auth_cleanup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await LegacyAuthCleanup.run();
  debugPrint('Legacy authentication cleanup completed');

  const useEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
    defaultValue: true,
  );

  if (useEmulators) {
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: isAndroid
            ? '1:123456789:android:0000000000000000'
            : '1:123456789:web:memoreye',
        messagingSenderId: '123456789',
        projectId: 'demo-memoreye',
        storageBucket: 'demo-memoreye.appspot.com',
      ),
    );

    if (Firebase.app().options.projectId != 'demo-memoreye') {
      throw StateError('Unexpected emulator Firebase project.');
    }

    await FirebaseAuth.instance.useAuthEmulator(
      '127.0.0.1',
      9099,
      automaticHostMapping: false,
    );

    FirebaseFirestore.instance.useFirestoreEmulator(
      '127.0.0.1',
      8080,
      automaticHostMapping: false,
    );

    await FirebaseStorage.instance.useStorageEmulator(
      '127.0.0.1',
      9199,
      automaticHostMapping: false,
    );

    FirebaseFunctions.instanceFor(region: 'us-central1')
        .useFunctionsEmulator('127.0.0.1', 5001, automaticHostMapping: false);
  } else {
    final options = DefaultFirebaseOptions.currentPlatform;

    if (options.projectId != 'memoreye-a2047') {
      throw StateError('Unexpected Firebase project.');
    }

    await Firebase.initializeApp(options: options);
  }

  debugPrint('==============================');
  debugPrint(
    useEmulators ? 'MemorEye: EMULATOR MODE' : 'MemorEye: PRODUCTION MODE',
  );
  debugPrint('Firebase project: ${Firebase.app().options.projectId}');
  debugPrint('==============================');

  await LanguageService.loadLanguage();

  runApp(const MemorEyeApp());
}

class AppColors {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF302044);
  static const lavender = Color(0xFFF0EAF9);
  static const background = Color(0xFFFFFFFF);
  static const text = Color(0xFF28223A);
  static const subtitle = Color(0xFF77718B);
}

class MemorEyeApp extends StatefulWidget {
  const MemorEyeApp({super.key});

  @override
  State<MemorEyeApp> createState() => _MemorEyeAppState();
}

class _MemorEyeAppState extends State<MemorEyeApp> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LanguageService.currentLocale,
      builder: (context, currentLocale, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          title: 'MemorEye',
          locale: currentLocale,
          theme: ThemeData(
            scaffoldBackgroundColor: AppColors.background,
            fontFamily: 'Roboto',
            colorScheme: ColorScheme.fromSeed(seedColor: AppColors.purple),
          ),
          home: const SessionGate(),
        );
      },
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void showNextPageMessage(BuildContext context, String page) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$page screen will be added next!'),
        backgroundColor: AppColors.purple,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Stack(
                  children: [
                    // Decorative background circles
                    Positioned(
                      top: -85,
                      right: -65,
                      child: _decorationCircle(190),
                    ),
                    Positioned(
                      bottom: 45,
                      left: -95,
                      child: _decorationCircle(190),
                    ),

                    // Main content
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 25),
                      child: Column(
                        children: [
                          const SizedBox(height: 55),

                          // Small original MemorEye logo and app name
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 55,
                                height: 55,
                                child: Image.asset(
                                  'assets/images/memoreye_logo.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Icon(
                                      Icons.image_not_supported,
                                      color: AppColors.purple,
                                      size: 35,
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                'MemorEye',
                                style: TextStyle(
                                  fontSize: 25,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.darkPurple,
                                  letterSpacing: -0.8,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 55),

                          // Main logo with floating badge
                          Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Image.asset(
                                'assets/images/memoreye_logo.png',
                                width: 220,
                                height: 220,
                                fit: BoxFit.contain,
                              ),

                              Positioned(
                                right: -65,
                                bottom: 5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(25),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.10,
                                        ),
                                        blurRadius: 15,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.favorite_border,
                                        color: AppColors.purple,
                                        size: 17,
                                      ),
                                      SizedBox(width: 7),
                                      Text(
                                        'Care, connected.',
                                        style: TextStyle(
                                          color: AppColors.darkPurple,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 45),

                          // Main heading
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'A little more\npeace of mind.',
                              style: TextStyle(
                                fontSize: 32,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.darkPurple,
                                letterSpacing: -1,
                              ),
                            ),
                          ),

                          const SizedBox(height: 15),

                          // Description
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Stay close to the people who matter most '
                              'with thoughtful support for every day.',
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.55,
                                color: AppColors.subtitle,
                              ),
                            ),
                          ),

                          const SizedBox(height: 25),

                          // Get started button
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const SignupScreen(),
                                  ),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.purple,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.arrow_forward, size: 19),
                                  SizedBox(width: 12),
                                  Text(
                                    'Get started',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 22),

                          // Login button
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const LoginScreen(),
                                ),
                              );
                            },
                            child: const Text(
                              'I already have an account',
                              style: TextStyle(
                                color: AppColors.purple,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          const SizedBox(height: 30),

                          // Footer
                          const Text(
                            'A safe space for families and caregivers',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.subtitle,
                              fontSize: 11,
                            ),
                          ),

                          const SizedBox(height: 30),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _decorationCircle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.lavender,
        shape: BoxShape.circle,
      ),
    );
  }
}
