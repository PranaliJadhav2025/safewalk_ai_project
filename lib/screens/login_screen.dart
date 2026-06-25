import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool isLogin = true;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _aadharController = TextEditingController();
  bool _isLoading = false;

  // ✅ पासवर्ड रिसेट करण्याचे सक्रिय फंक्शन (ईमेलवर लिंक जाईल)
  Future<void> _handleForgotPassword() async {
    String email = _emailController.text.trim();

    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter your email first to reset password"),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Password reset link sent to your email! Please check your inbox and SPAM folder."),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 5),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: ${e.message}"), backgroundColor: Colors.redAccent),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to send email: $e"), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _handleSubmit() async {
    String email = _emailController.text.trim();
    String password = _passwordController.text.trim();
    String name = _nameController.text.trim();
    String aadhar = _aadharController.text.trim();

    if (email.isEmpty || password.isEmpty || (!isLogin && (name.isEmpty || aadhar.isEmpty))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please fill all fields")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
      } else {
        UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        await userCredential.user?.updateDisplayName(name);

        await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
          'name': name,
          'email': email,
          'aadhar': aadhar,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      widget.onLoginSuccess();
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? "Authentication failed")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.black),
            onPressed: () => Navigator.pop(context)
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: Column(
            children: [
              const Icon(Icons.shield_rounded, size: 100, color: Color(0xFF3271A5)),
              const SizedBox(height: 20),
              Text(
                  isLogin ? "Welcome Back" : "Join SafeWalk",
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))
              ),
              const SizedBox(height: 40),

              if (!isLogin) _buildTextField(_nameController, "Full Name", Icons.person),

              _buildTextField(_emailController, "Email", Icons.email),

              if (!isLogin) _buildTextField(_aadharController, "Adhar ID", Icons.badge_outlined),

              _buildTextField(_passwordController, "Password", Icons.lock, isPassword: true),

              // ✅ Forgot Password (सक्रिय लिंक)
              if (isLogin)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20, right: 5),
                    child: InkWell(
                      onTap: _handleForgotPassword,
                      child: const Text(
                        "Forgot Password?",
                        style: TextStyle(
                            color: Color(0xFF67B26F),
                            fontSize: 13,
                            fontWeight: FontWeight.bold
                        ),
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3271A5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(isLogin ? "LOGIN" : "REGISTER", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                  onPressed: () => setState(() {
                    isLogin = !isLogin;
                    _emailController.clear();
                    _passwordController.clear();
                    _nameController.clear();
                    _aadharController.clear();
                  }),
                  child: Text(
                      isLogin ? "New user? Sign up" : "Already have an account? Login",
                      style: const TextStyle(color: Color(0xFF67B26F), fontWeight: FontWeight.bold)
                  )
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint, IconData icon, {bool isPassword = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(15)),
      child: TextField(
        controller: controller,
        obscureText: isPassword,
        decoration: InputDecoration(
            prefixIcon: Icon(icon, color: const Color(0xFF3271A5)),
            hintText: hint,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15)
        ),
      ),
    );
  }
}