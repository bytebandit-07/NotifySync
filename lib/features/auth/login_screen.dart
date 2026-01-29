import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import '../../services/auth_service.dart';
import '../sender/sender_dashboard.dart'; // Dashboard ka path

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();
  bool _isLoading = false;

  void _handleLogin() async {
    setState(() => _isLoading = true);
    
    // Login Try Karo
    final user = await _authService.signInWithGoogle();
    
    setState(() => _isLoading = false);

    if (user != null && mounted) {
      // ✅ Agar Login Kamyab, to Dashboard par jao
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const SenderDashboard()),
      );
    } else {
      // ❌ Agar Fail hua
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Login Failed! Please try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 🦇 Logo Area
              const Icon(Icons.shield, size: 100, color: Color(0xFF2979FF)),
              const Gap(20),
              const Text(
                "IDENTITY VERIFICATION",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 2),
              ),
              const Gap(10),
              const Text(
                "Access to the Bat-Network requires secure authentication.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const Gap(50),

              // 🦇 Login Button
              _isLoading
                  ? const CircularProgressIndicator()
                  : SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _handleLogin,
                        icon: const Icon(Icons.login, color: Colors.white),
                        label: const Text("Sign in with Google"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2979FF),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}