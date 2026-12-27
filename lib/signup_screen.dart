import 'package:flutter/material.dart';

import 'login_screen.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'firebase_auth_service.dart';
import 'registration_service.dart';
import 'session_service.dart';
import 'patient_onboarding_screen.dart';
import 'home_screen.dart';
import 'caregiver_session.dart';

import 'package:intl_phone_field/intl_phone_field.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF302044);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF77718B);

  bool isPrimary = true;
  bool isArabic = false;
  bool showPassword = false;
  bool showConfirmPassword = false;
  bool showDeviceIdError = false;
  bool isLoading = false;

  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  String completePhoneNumber = '';
  final phoneFieldKey = GlobalKey<FormState>();
  String selectedDialCode = '+962';
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final deviceIdController = TextEditingController();
  final activationCodeController = TextEditingController();
  final invitationCodeController = TextEditingController();

  String getText(String english, String arabic) {
    return isArabic ? arabic : english;
  }

  Future<void> createAccount() async {
    if (isLoading) return;

    final name = nameController.text.trim();
    final email = emailController.text.trim().toLowerCase();
    final phone = completePhoneNumber.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPasswordController.text;
    final deviceId = deviceIdController.text.trim();
    final activationCode = activationCodeController.text.trim();
    final invitationCode = invitationCodeController.text.trim();
    final registeringAsPrimary = isPrimary;

    String? errorMessage;

    if (name.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty ||
        (registeringAsPrimary &&
            (deviceId.isEmpty || activationCode.isEmpty)) ||
        (!registeringAsPrimary && invitationCode.isEmpty)) {
      errorMessage = getText(
        'Please fill in all fields.',
        'يرجى تعبئة جميع الحقول.',
      );
    } else if (name.length > 150) {
      errorMessage = getText(
        'Full name is too long.',
        'الاسم الكامل طويل جداً.',
      );
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      errorMessage = getText(
        'Please enter a valid email address.',
        'يرجى إدخال بريد إلكتروني صحيح.',
      );
    } else if (phoneController.text.trim().isEmpty ||
        !RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(phone) ||
        phoneFieldKey.currentState?.validate() != true) {
      errorMessage = getText(
        'Please enter a valid phone number.',
        'يرجى إدخال رقم هاتف صحيح.',
      );
    } else if (password.length < 6) {
      errorMessage = getText(
        'Password must be at least 6 characters.',
        'يجب أن تكون كلمة المرور 6 أحرف على الأقل.',
      );
    } else if (password != confirmPassword) {
      errorMessage = getText(
        'Passwords do not match.',
        'كلمتا المرور غير متطابقتين.',
      );
    } else if (registeringAsPrimary &&
        !RegExp(r'^[A-Za-z0-9_-]{1,100}$').hasMatch(deviceId)) {
      errorMessage = getText('Invalid Device ID.', 'معرّف الجهاز غير صالح.');
    } else if (registeringAsPrimary &&
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(activationCode)) {
      errorMessage = getText(
        'Invalid activation code format.',
        'صيغة رمز التفعيل غير صحيحة.',
      );
    } else if (!registeringAsPrimary &&
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(invitationCode)) {
      errorMessage = getText(
        'Invalid invitation code format.',
        'صيغة كود الدعوة غير صحيحة.',
      );
    }

    if (errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorMessage)));
      return;
    }

    setState(() => isLoading = true);

    bool keepSession = false;

    try {
      await SessionService.logout();

      UserCredential credential;

      try {
        credential = await FirebaseAuthService.createAccount(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') {
          rethrow;
        }

        credential = await FirebaseAuthService.login(
          email: email,
          password: password,
        );
      }

      final user = credential.user;

      if (user == null || FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw StateError('Authentication failed.');
      }

      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);

      final userDoc = await userRef.get(
        const GetOptions(source: Source.server),
      );

      if (!userDoc.exists) {
        await user.reload();

        final refreshedUser = FirebaseAuth.instance.currentUser;

        if (refreshedUser == null || refreshedUser.uid != user.uid) {
          throw StateError('Authentication failed.');
        }

        if (!refreshedUser.emailVerified) {
          await refreshedUser.sendEmailVerification();

          if (!mounted) return;

          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) {
              return AlertDialog(
                title: Text(
                  getText('Verify your email', 'تأكيد البريد الإلكتروني'),
                ),
                content: Text(
                  getText(
                    'We sent a verification link to your email. '
                        'Open the link, then return and press Create account again.',
                    'أرسلنا رابط تأكيد إلى بريدك الإلكتروني. '
                        'افتح الرابط ثم ارجع واضغط على إنشاء الحساب مرة أخرى.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(getText('OK', 'حسناً')),
                  ),
                ],
              );
            },
          );

          return;
        }

        await refreshedUser.getIdToken(true);

        if (registeringAsPrimary) {
          final result = await RegistrationService.registerPrimaryCaregiver(
            fullName: name,
            phoneE164: phone,
            deviceId: deviceId,
            activationCode: activationCode,
          );

          if (result['success'] != true ||
              result['uid'] != user.uid ||
              result['profileCompleted'] != false ||
              result['nextStep'] != 'completePatientProfile') {
            throw StateError('Unexpected caregiver registration response.');
          }
        } else {
          final result = await RegistrationService.registerFamilyMember(
            fullName: name,
            phoneE164: phone,
            invitationCode: invitationCode,
          );

          if (result['success'] != true ||
              result['uid'] != user.uid ||
              result['role'] != 'family' ||
              result['patientId'] is! String ||
              (result['patientId'] as String).isEmpty ||
              result['nextStep'] != 'home') {
            throw StateError('Unexpected family registration response.');
          }
        }
      } else {
        final existingRole = userDoc.data()?['role'];

        final expectedRole = registeringAsPrimary ? 'caregiver' : 'family';

        if (existingRole != expectedRole) {
          throw StateError('Account role mismatch.');
        }
      }

      final destination = await SessionService.restoreSession();

      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw StateError('Authentication session changed.');
      }

      if (!mounted) return;

      if (registeringAsPrimary &&
          destination == SessionDestination.patientOnboarding) {
        activationCodeController.clear();
        passwordController.clear();
        confirmPasswordController.clear();

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const PatientOnboardingScreen()),
          (route) => false,
        );

        keepSession = true;
        return;
      }

      if (!registeringAsPrimary &&
          !userDoc.exists &&
          destination == SessionDestination.home &&
          CaregiverSession.isFamilyMember &&
          CaregiverSession.caregiverId == user.uid) {
        invitationCodeController.clear();
        passwordController.clear();
        confirmPasswordController.clear();

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );

        keepSession = true;
        return;
      }
      if (destination == SessionDestination.home && userDoc.exists) {
        await SessionService.logout();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              getText(
                'Account already registered. Please log in.',
                'الحساب مسجل بالفعل. يرجى تسجيل الدخول.',
              ),
            ),
          ),
        );

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );

        return;
      }

      throw StateError('Invalid registration state.');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            getText(
              'Authentication failed: ${e.code}',
              'فشلت المصادقة: ${e.code}',
            ),
          ),
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            getText('Registration failed: ${e.code}', 'فشل التسجيل: ${e.code}'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            getText(
              'Registration could not be confirmed. Please try again.',
              'تعذر تأكيد التسجيل. يرجى المحاولة مرة أخرى.',
            ),
          ),
        ),
      );
    } finally {
      try {
        if (!keepSession) {
          await SessionService.logout();
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not clear the session. Please try again.'),
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => isLoading = false);
        }
      }
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    deviceIdController.dispose();
    activationCodeController.dispose();
    invitationCodeController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !isLoading,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(25, 25, 25, 35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back button and language selector
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_backButton(), _languageSelector()],
                ),

                const SizedBox(height: 35),

                // Logo
                Center(
                  child: Image.asset(
                    'assets/images/memoreye_logo.png',
                    width: 115,
                    height: 115,
                    fit: BoxFit.contain,
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  getText('Create your account', 'أنشئ حسابك'),
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w800,
                    color: darkPurple,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  getText(
                    'Set up your caregiver space in a few seconds.',
                    'جهّز مساحة الرعاية الخاصة بك خلال ثوانٍ.',
                  ),
                  style: const TextStyle(fontSize: 16, color: subtitle),
                ),

                const SizedBox(height: 42),

                Text(
                  getText('I am signing up as', 'أنا أسجل بصفتي'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: darkPurple,
                  ),
                ),

                const SizedBox(height: 12),

                // Account type selector
                Row(
                  children: [
                    Expanded(
                      child: _roleButton(
                        title: getText(
                          'Primary Caregiver',
                          'مقدم الرعاية الأساسي',
                        ),
                        icon: Icons.shield_outlined,
                        selected: isPrimary,
                        onTap: () {
                          setState(() => isPrimary = true);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _roleButton(
                        title: getText('Family member', 'فرد من العائلة'),
                        icon: Icons.people_outline,
                        selected: !isPrimary,
                        onTap: () {
                          setState(() => isPrimary = false);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                const SizedBox(height: 28),

                // Full name
                _fieldLabel(getText('Full name', 'الاسم الكامل')),
                _inputField(
                  controller: nameController,
                  hint: getText('Full name', 'الاسم الكامل'),
                  icon: Icons.person_outline,
                ),

                const SizedBox(height: 22),

                // Email
                _fieldLabel(getText('Email address', 'البريد الإلكتروني')),
                _inputField(
                  controller: emailController,
                  hint: getText('Email address', 'البريد الإلكتروني'),
                  icon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 18),

                _fieldLabel(getText('Phone Number', 'رقم الهاتف')),

                Form(
                  key: phoneFieldKey,
                  child: IntlPhoneField(
                    enabled: !isLoading,
                    controller: phoneController,
                    initialCountryCode: 'JO',
                    languageCode: getText('en', 'ar'),
                    decoration: InputDecoration(
                      hintText: getText('Phone number', 'رقم الهاتف'),
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: const BorderSide(color: Color(0xFFE5DDF0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: const BorderSide(color: Color(0xFFE5DDF0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide(color: purple, width: 1.5),
                      ),
                    ),
                    onChanged: (phone) {
                      selectedDialCode = phone.countryCode;
                      completePhoneNumber = phone.completeNumber;
                    },
                    onCountryChanged: (country) {
                      selectedDialCode = '+${country.dialCode}';
                      completePhoneNumber =
                          '$selectedDialCode${phoneController.text.trim()}';
                    },
                  ),
                ),

                const SizedBox(height: 22),

                // Password
                _fieldLabel(getText('Password', 'كلمة المرور')),
                _inputField(
                  controller: passwordController,
                  hint: getText('Password', 'كلمة المرور'),
                  icon: Icons.lock_outline,
                  obscureText: !showPassword,
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() => showPassword = !showPassword);
                    },
                    icon: Icon(
                      showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: subtitle,
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // Confirm password
                _fieldLabel(getText('Confirm password', 'تأكيد كلمة المرور')),
                _inputField(
                  controller: confirmPasswordController,
                  hint: getText('Confirm password', 'تأكيد كلمة المرور'),
                  icon: Icons.lock_outline,
                  obscureText: !showConfirmPassword,
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        showConfirmPassword = !showConfirmPassword;
                      });
                    },
                    icon: Icon(
                      showConfirmPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: subtitle,
                    ),
                  ),
                ),

                // Registration credentials based on account type
                if (isPrimary) ...[
                  const SizedBox(height: 22),

                  _fieldLabel(getText('Enter Device ID', 'أدخل Device ID')),

                  _inputField(
                    controller: deviceIdController,
                    hint: getText('Enter Device ID', 'أدخل Device ID'),
                    icon: Icons.memory_outlined,
                    errorText: showDeviceIdError
                        ? getText('Device ID is required', 'معرّف الجهاز مطلوب')
                        : null,
                  ),

                  const SizedBox(height: 22),

                  _fieldLabel(getText('Activation Code', 'رمز التفعيل')),

                  _inputField(
                    controller: activationCodeController,
                    hint: getText('Enter Activation Code', 'أدخل رمز التفعيل'),
                    icon: Icons.vpn_key_outlined,
                    obscureText: true,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    getText(
                      'Use the activation code provided with your device.',
                      'استخدم رمز التفعيل المرفق مع جهازك.',
                    ),
                    style: const TextStyle(fontSize: 12, color: subtitle),
                  ),
                ] else ...[
                  const SizedBox(height: 22),

                  _fieldLabel(getText('Invitation Code', 'كود الدعوة')),

                  _inputField(
                    controller: invitationCodeController,
                    hint: getText('Enter Invitation Code', 'أدخل كود الدعوة'),
                    icon: Icons.vpn_key_outlined,
                    obscureText: true,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    getText(
                      'Enter the invitation code shared by your primary caregiver.',
                      'أدخل كود الدعوة الذي شاركه معك مقدم الرعاية الأساسي.',
                    ),
                    style: const TextStyle(fontSize: 12, color: subtitle),
                  ),
                ],
                const SizedBox(height: 28),

                // Create account button

                // Create account button
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : createAccount,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: isLoading
                        ? const SizedBox(
                            width: 23,
                            height: 23,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.arrow_forward, size: 19),
                              const SizedBox(width: 12),
                              Text(
                                getText('Create account', 'إنشاء الحساب'),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),

                const SizedBox(height: 22),

                // Login link
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      Text(
                        getText(
                          'Already have an account? ',
                          'لديك حساب بالفعل؟ ',
                        ),
                        style: const TextStyle(color: subtitle, fontSize: 13),
                      ),
                      GestureDetector(
                        onTap: () {
                          if (isLoading) return;
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const LoginScreen(),
                            ),
                          );
                        },
                        child: Text(
                          getText('Log in', 'تسجيل الدخول'),
                          style: const TextStyle(
                            color: purple,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 25),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Back button
  Widget _backButton() {
    return InkWell(
      onTap: isLoading ? null : () => Navigator.pop(context),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: 1.5),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.arrow_back, color: purple, size: 27),
      ),
    );
  }

  // Language selector
  Widget _languageSelector() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          _languageOption('EN', !isArabic, () {
            setState(() => isArabic = false);
          }),
          _languageOption('ع', isArabic, () {
            setState(() => isArabic = true);
          }),
        ],
      ),
    );
  }

  Widget _languageOption(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 65,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? purple : Colors.transparent,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : purple,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // Account type button
  Widget _roleButton({
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 105,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? lavender : Colors.white,
          border: Border.all(
            color: selected ? purple : borderColor,
            width: selected ? 1.7 : 1.5,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: purple, size: 25),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: darkPurple,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Field label
  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        label,
        style: const TextStyle(
          color: darkPurple,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // Input field
  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    Widget? suffixIcon,
    String? errorText,
  }) {
    return SizedBox(
      height: errorText == null ? 70 : 90,
      child: TextField(
        controller: controller,
        enabled: !isLoading,
        keyboardType: keyboardType,
        obscureText: obscureText,
        style: const TextStyle(color: darkPurple, fontSize: 16),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: subtitle),
          errorText: errorText,
          prefixIcon: Icon(icon, color: subtitle, size: 24),
          suffixIcon: suffixIcon,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: borderColor, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: purple, width: 1.7),
          ),
        ),
      ),
    );
  }
}
