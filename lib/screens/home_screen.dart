import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'login_screen.dart';
import 'profile_screen.dart';
import 'sos_screen.dart';
import 'route_analysis_screen.dart';
import 'awareness_screen.dart';
import 'report_screen.dart';
import 'rewards_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    const MainHomeScreen(),
    const ReportScreen(),
    const SosScreen(),
    const RewardsScreen(),
    const AwarenessScreen(),
    const ProfileScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF3271A5),
        unselectedItemColor: Colors.grey[400],
        selectedLabelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 10),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.assignment_outlined), label: 'Report'),
          BottomNavigationBarItem(icon: Icon(Icons.sos, color: Colors.redAccent), label: 'SOS'),
          BottomNavigationBarItem(icon: Icon(Icons.card_giftcard), label: 'Rewards'),
          BottomNavigationBarItem(icon: Icon(Icons.lightbulb_outline), label: 'Awareness'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  _MainHomeScreenState createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  final TextEditingController _fromController = TextEditingController();
  final TextEditingController _toController = TextEditingController();
  String _selectedMode = 'Walk';

  User? _currentUser;
  String _displayName = "Safe Walker";
  String? _photoUrl;

  @override
  void initState() {
    super.initState();
    _currentUser = FirebaseAuth.instance.currentUser;
    _loadUserData();
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted) {
        setState(() {
          _currentUser = user;
        });
        _loadUserData();
      }
    });
  }

  void _loadUserData() async {
    if (_currentUser == null) {
      setState(() {
        _displayName = "Safe Walker";
        _photoUrl = null;
      });
      return;
    }
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(_currentUser!.uid).get();
      if (doc.exists && doc.data() != null) {
        Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
        setState(() {
          _displayName = data['name'] ?? _currentUser?.displayName ?? "Safe Walker";
          _photoUrl = data['photoUrl'];
        });
      } else {
        setState(() {
          _displayName = _currentUser?.displayName ?? "Safe Walker";
          _photoUrl = null;
        });
      }
    } catch (e) {
      setState(() {
        _displayName = _currentUser?.displayName ?? "Safe Walker";
        _photoUrl = null;
      });
    }
  }

  Future<void> _handleUseCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Location services are disabled.")));
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    _fromController.text = "My Location";
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Using your current position as start point.")));
  }

  void _handlePlanRoute() {
    if (FirebaseAuth.instance.currentUser != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => RouteAnalysisScreen(
            from: _fromController.text,
            to: _toController.text,
            mode: _selectedMode,
          ),
        ),
      );
    } else {
      _showLoginPrompt();
    }
  }

  void _showLoginPrompt() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        child: LoginScreen(onLoginSuccess: () {
          _loadUserData();
          setState((){});
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F8),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.only(top: 60, left: 25, right: 25, bottom: 50),
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF3271A5), Color(0xFF2CB9C8)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(30),
                  bottomRight: Radius.circular(30),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Welcome back, $_displayName",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          "Your safety, our priority.",
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _buildProfileAvatar(),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Planning Card
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.near_me, color: Color(0xFF3271A5), size: 20),
                      SizedBox(width: 10),
                      Text(
                        "Where are you heading?",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF3271A5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _buildInputField(_fromController, "Starting point", Icons.radio_button_checked, const Color(0xFF3271A5), onSuffixTap: _handleUseCurrentLocation),
                  const SizedBox(height: 12),
                  _buildInputField(_toController, "Destination", Icons.location_on, const Color(0xFF67B26F)),
                  const SizedBox(height: 25),
                  Row(
                    children: [
                      Expanded(child: _modeOption('Walk', Icons.directions_walk)),
                      const SizedBox(width: 10),
                      Expanded(child: _modeOption('Car', Icons.directions_car)),
                      const SizedBox(width: 10),
                      Expanded(child: _modeOption('Bus', Icons.directions_bus)),
                    ],
                  ),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: _handlePlanRoute,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3271A5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        elevation: 0,
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.auto_awesome, size: 18, color: Colors.white),
                          SizedBox(width: 10),
                          Text(
                            "Plan Safe Route",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // AI Status Box
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2F1),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: const Color(0xFF67B26F).withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.security, color: Color(0xFF67B26F)),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "AI Protection Active",
                          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3271A5), fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Real-time safety monitoring is ready for your trip.",
                          style: TextStyle(color: Colors.grey[700], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAvatar() {
    if (_photoUrl != null && _photoUrl!.startsWith('data:image')) {
      return CircleAvatar(
        radius: 20,
        backgroundColor: Colors.white24,
        child: ClipOval(
          child: Image.memory(
            base64Decode(_photoUrl!.split(',').last),
            fit: BoxFit.cover,
            width: 40,
            height: 40,
            gaplessPlayback: true,
          ),
        ),
      );
    } else if (_photoUrl != null) {
      return CircleAvatar(
        radius: 20,
        backgroundColor: Colors.white24,
        backgroundImage: NetworkImage(_photoUrl!),
      );
    } else {
      return CircleAvatar(
        radius: 20,
        backgroundColor: Colors.white24,
        child: Text(
          (_displayName.isNotEmpty) ? _displayName[0].toUpperCase() : 'S',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      );
    }
  }

  Widget _buildInputField(TextEditingController controller, String hint, IconData icon, Color color, {VoidCallback? onSuffixTap}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: color, size: 20),
          suffixIcon: onSuffixTap != null ? IconButton(icon: const Icon(Icons.my_location, color: Color(0xFF2CB9C8), size: 20), onPressed: onSuffixTap) : null,
          hintText: hint,
          hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }

  Widget _modeOption(String mode, IconData icon) {
    bool isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _selectedMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF3271A5).withOpacity(0.05) : Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: isSelected ? const Color(0xFF3271A5) : Colors.grey[200]!,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? const Color(0xFF3271A5) : Colors.grey[400]),
            const SizedBox(height: 5),
            Text(
              mode,
              style: TextStyle(
                color: isSelected ? const Color(0xFF3271A5) : Colors.grey[600],
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
