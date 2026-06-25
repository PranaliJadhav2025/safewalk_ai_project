import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'screens/home_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/reward_service.dart';

void main() async {
  // 1. Ensure Flutter is ready
  WidgetsFlutterBinding.ensureInitialized();
  
  // 2. Initialize Firebase
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
    debugPrint("Firebase initialized successfully");
  } catch (e) {
    debugPrint("Firebase initialization timed out or failed: $e");
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => RewardService()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SafeWalk AI',
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF3271A5),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3271A5)),
      ),
      // Set WelcomeScreen as the initial landing page
      home: const WelcomeScreen(),
    );
  }
}
