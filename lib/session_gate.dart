import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'session_service.dart';
import 'main.dart';
import 'home_screen.dart';
import 'patient_onboarding_screen.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  late Future<SessionDestination> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture = _restoreSession();
  }

  Future<SessionDestination> _restoreSession() async {
    final user = await FirebaseAuth.instance.authStateChanges().first;

    debugPrint('SESSION DEBUG:');
    debugPrint('Auth state user exists: ${user != null}');
    debugPrint(
      'Current user exists: ${FirebaseAuth.instance.currentUser != null}',
    );

    final destination = await SessionService.restoreSession();

    debugPrint('Session destination: $destination');

    return destination;
  }

  void _retry() {
    setState(() {
      _sessionFuture = _restoreSession();
    });
  }

  Future<void> _logout() async {
    try {
      await SessionService.logout();

      if (!mounted) return;

      _retry();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not log out. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SessionDestination>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: AppColors.purple),
                  SizedBox(height: 20),
                  Text('Checking your session...'),
                ],
              ),
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 65,
                        color: AppColors.purple,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Unable to verify your session',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Please check your connection or sign in again.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _retry,
                        child: const Text('Try again'),
                      ),
                      TextButton(
                        onPressed: _logout,
                        child: const Text('Log out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        switch (snapshot.data!) {
          case SessionDestination.welcome:
            return const WelcomeScreen();

          case SessionDestination.patientOnboarding:
            return const PatientOnboardingScreen();

          case SessionDestination.home:
            return const HomeScreen();
        }
      },
    );
  }
}
