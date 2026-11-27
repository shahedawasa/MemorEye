import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'home_screen.dart';
import 'signup_screen.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'caregiver_session.dart';

import 'package:firebase_core/firebase_core.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF77718B);

  bool isArabic = false;
  bool showPassword = false;
  String selectedAccount = 'Sarah';

  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final deviceIdController = TextEditingController();

  String t(String en, String ar) => isArabic ? ar : en;
  bool isLoading = false;

  Future<void> login() async {
    if (emailController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'Please enter email and password',
              'يرجى إدخال البريد الإلكتروني وكلمة المرور',
            ),
          ),
        ),
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // 1. Authenticate user
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      final firebaseUser = credential.user;

      if (firebaseUser == null) {
        throw Exception('authentication-failed');
      }

      final uid = firebaseUser.uid;

      // 2. Get user profile
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      if (!userDoc.exists) {
        throw Exception('profile-not-found');
      }

      final userData = userDoc.data()!;

      if (userData['isActive'] != true) {
        throw Exception('inactive-user');
      }

      // 3. Get account role and patient ID
      final accountRole = userData['role']?.toString();
      final patientId = userData['patientId']?.toString();

      if (accountRole != 'caregiver' && accountRole != 'family') {
        throw Exception('invalid-role');
      }

      if (patientId == null || patientId.isEmpty) {
        throw Exception('patient-not-linked');
      }

      final patientRef = FirebaseFirestore.instance
          .collection('patients')
          .doc(patientId);

      String sessionRole;

      // 4. Verify membership according to account role
      if (accountRole == 'caregiver') {
        final assignmentDoc = await patientRef
            .collection('caregiverAssignments')
            .doc(uid)
            .get();

        if (!assignmentDoc.exists) {
          throw Exception('assignment-not-found');
        }

        final assignmentData = assignmentDoc.data()!;

        if (assignmentData['isActive'] != true ||
            assignmentData['caregiverId'] != uid) {
          throw Exception('inactive-assignment');
        }

        if (assignmentData['role'] != 'primary') {
          throw Exception('invalid-assignment-role');
        }

        sessionRole = 'primary';
      } else {
        debugPrint('FIREBASE PROJECT: ${Firebase.app().options.projectId}');
        final familyDoc = await patientRef
            .collection('familyMembers')
            .doc(uid)
            .get();

        debugPrint('========== FAMILY DEBUG ==========');
        debugPrint('AUTH UID: $uid');
        debugPrint('PATIENT ID: ${patientRef.id}');
        debugPrint('DOCUMENT PATH: ${familyDoc.reference.path}');
        debugPrint('DOCUMENT EXISTS: ${familyDoc.exists}');

        if (!familyDoc.exists) {
          throw Exception('family-membership-not-found');
        }

        final familyData = familyDoc.data()!;

        debugPrint('DOCUMENT USER ID: ${familyData['userId']}');
        debugPrint('IS ACTIVE: ${familyData['isActive']}');

        if (familyData['isActive'] != true || familyData['userId'] != uid) {
          throw Exception('inactive-family-member');
        }

        debugPrint('FAMILY MEMBERSHIP VERIFIED');
        sessionRole = 'family';
      }

      // 5. Get patient information
      final patientDoc = await patientRef.get();

      if (!patientDoc.exists) {
        throw Exception('patient-not-found');
      }

      final patientData = patientDoc.data()!;

      if (patientData['isActive'] == false) {
        throw Exception('inactive-patient');
      }

      // 6. Save current session
      CaregiverSession.caregiverId = uid;
      CaregiverSession.caregiverName =
          userData['fullName'] ?? firebaseUser.displayName ?? 'Caregiver';
      CaregiverSession.caregiverEmail =
          userData['email'] ?? firebaseUser.email ?? '';
      CaregiverSession.patientId = patientId;
      CaregiverSession.patientData = patientData;
      CaregiverSession.caregiverRole = sessionRole;

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const HomeScreen()),
      );
    } on FirebaseAuthException catch (e) {
      await FirebaseAuth.instance.signOut();
      CaregiverSession.clear();

      if (!mounted) return;

      String message;

      switch (e.code) {
        case 'user-not-found':
          message = t(
            'No account found with this email',
            'لا يوجد حساب بهذا البريد الإلكتروني',
          );
          break;

        case 'wrong-password':
        case 'invalid-credential':
          message = t(
            'Incorrect email or password',
            'البريد الإلكتروني أو كلمة المرور غير صحيحة',
          );
          break;

        case 'invalid-email':
          message = t('Invalid email address', 'البريد الإلكتروني غير صالح');
          break;

        case 'too-many-requests':
          message = t(
            'Too many attempts. Try again later',
            'محاولات كثيرة، حاولي مرة أخرى لاحقًا',
          );
          break;

        default:
          message = t(
            'Login failed. Please try again',
            'فشل تسجيل الدخول، حاولي مرة أخرى',
          );
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      await FirebaseAuth.instance.signOut();
      CaregiverSession.clear();

      if (!mounted) return;

      String message;

      switch (e.toString()) {
        case 'Exception: profile-not-found':
          message = t(
            'User profile was not found',
            'لم يتم العثور على ملف المستخدم',
          );
          break;

        case 'Exception: inactive-user':
          message = t('This account is inactive', 'هذا الحساب غير مفعل');
          break;

        case 'Exception: invalid-role':
          message = t('Invalid account role', 'نوع الحساب غير صحيح');
          break;

        case 'Exception: patient-not-linked':
          message = t(
            'No patient is linked to this account',
            'لا يوجد مريض مرتبط بهذا الحساب',
          );
          break;

        case 'Exception: assignment-not-found':
        case 'Exception: inactive-assignment':
        case 'Exception: family-membership-not-found':
        case 'Exception: inactive-family-member':
          message = t(
            'You are not actively linked to this patient',
            'حسابك غير مرتبط بهذا المريض حالياً',
          );
          break;

        case 'Exception: invalid-assignment-role':
          message = t(
            'Invalid caregiver role',
            'صلاحية مقدم الرعاية غير صحيحة',
          );
          break;

        case 'Exception: patient-not-found':
          message = t(
            'Patient profile was not found',
            'لم يتم العثور على ملف المريض',
          );
          break;

        case 'Exception: inactive-patient':
          message = t(
            'This patient profile is inactive',
            'ملف المريض غير مفعل',
          );
          break;

        default:
          message = e is FirebaseException && e.code == 'permission-denied'
              ? t(
                  'Permission denied. Please check your account access.',
                  'ليس لديك صلاحية الوصول. يرجى التحقق من صلاحيات حسابك.',
                )
              : t(
                  'Something went wrong. Please try again.',
                  'حدث خطأ غير متوقع، حاولي مرة أخرى.',
                );
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    deviceIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(25, 25, 25, 35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Back and language
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [_backButton(), _languageSelector()],
              ),

              const SizedBox(height: 35),

              // Logo
              Center(
                child: Image.asset(
                  'assets/images/memoreye_logo.png',
                  width: 125,
                  height: 125,
                  fit: BoxFit.contain,
                ),
              ),

              const SizedBox(height: 20),

              Text(
                t('Welcome back', 'مرحباً بعودتك'),
                style: const TextStyle(
                  fontSize: 31,
                  fontWeight: FontWeight.w800,
                  color: darkPurple,
                ),
              ),

              const SizedBox(height: 15),

              Text(
                t(
                  'Sign in to check on your family member',
                  'سجّل الدخول للاطمئنان على فرد عائلتك',
                ),
                style: const TextStyle(fontSize: 17, color: subtitle),
              ),

              const SizedBox(height: 28),

              _label(t('Email address', 'البريد الإلكتروني')),

              _inputField(
                controller: emailController,
                hint: 'Email address',
                icon: Icons.mail_outline,
                keyboardType: TextInputType.emailAddress,
              ),

              const SizedBox(height: 25),

              _label(t('Password', 'كلمة المرور')),

              _inputField(
                controller: passwordController,
                hint: 'Password',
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

              const SizedBox(height: 25),

              _label(t('Device ID (optional)', 'معرّف الجهاز (اختياري)')),

              _inputField(
                controller: deviceIdController,
                hint: 'Device ID (optional)',
                icon: Icons.memory_outlined,
              ),

              const SizedBox(height: 15),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      t(
                        'Only needed if you were asked to confirm the glasses you are linked to.',
                        'مطلوب فقط إذا طُلب منك تأكيد النظارة المرتبطة بحسابك.',
                      ),
                      style: const TextStyle(
                        color: subtitle,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const SignupScreen(),
                        ),
                      );
                    },
                    child: Text(
                      t('Use demo ID', 'استخدم المعرّف التجريبي'),
                      style: const TextStyle(
                        color: purple,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Login button
              SizedBox(
                width: double.infinity,
                height: 70,
                child: ElevatedButton(
                  onPressed: isLoading ? null : login,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: purple,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.arrow_forward, size: 25),
                      const SizedBox(width: 15),
                      Text(
                        t('Log in', 'تسجيل الدخول'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 30),

              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text(
                      t('New to MemorEye? ', 'جديد في MemorEye؟ '),
                      style: const TextStyle(color: subtitle, fontSize: 16),
                    ),
                    GestureDetector(
                      onTap: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const SignupScreen(),
                          ),
                        );
                      },
                      child: Text(
                        t('Create account', 'إنشاء حساب'),
                        style: const TextStyle(
                          color: purple,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _backButton() {
    return InkWell(
      onTap: () => Navigator.pop(context),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 65,
        height: 65,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: 1.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Icon(Icons.arrow_back, color: purple, size: 30),
      ),
    );
  }

  Widget _languageSelector() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(23),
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
        height: 65,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? purple : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : purple,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _label(String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        value,
        style: const TextStyle(
          color: darkPurple,
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return SizedBox(
      height: 75,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscureText,
        style: const TextStyle(color: darkPurple, fontSize: 17),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: subtitle),
          prefixIcon: Icon(icon, color: subtitle, size: 27),
          suffixIcon: suffixIcon,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 20,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: const BorderSide(color: borderColor, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: const BorderSide(color: purple, width: 1.8),
          ),
        ),
      ),
    );
  }
}
