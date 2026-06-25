import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> with SingleTickerProviderStateMixin {
  static const platform = MethodChannel('com.example.safewalk/sms');
  
  bool _isCountdownActive = false;
  bool _isAlertSent = false;
  
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  int _countdown = 5;
  Timer? _timer;
  Timer? _cloudTrackingTimer;
  List<Map<String, dynamic>> _trustedContacts = [];
  Position? _currentPosition;

  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _loadTrustedContacts();
    _requestInitialPermissions();
    _prefetchLocation();
  }

  Future<void> _requestInitialPermissions() async {
    try {
      await [
        Permission.location,
        Permission.microphone,
        Permission.sms,
        Permission.phone,
      ].request();
    } catch (e) {
      debugPrint("Permission error: $e");
    }
  }

  Future<void> _loadTrustedContacts() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('contacts')
          .get();
      
      if (mounted) {
        setState(() {
          _trustedContacts = snapshot.docs.map((doc) => doc.data()).toList();
        });
      }
    } catch (e) {
      debugPrint("Error loading contacts: $e");
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _timer?.cancel();
    _cloudTrackingTimer?.cancel();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _playSiren() async {
    Vibration.vibrate(pattern: [500, 200, 500, 200], intensities: [255, 255, 255, 255]);
    try {
      await _audioPlayer.play(AssetSource('siren.mp3'), volume: 1.0);
    } catch (e) {
      debugPrint("Audio error: $e");
    }
  }

  void _stopSiren() {
    Vibration.cancel();
    _audioPlayer.stop();
  }

  void _triggerSosProcess() {
    if (_isCountdownActive) return;
    
    _playSiren();
    _prefetchLocation();
    
    setState(() {
      _isCountdownActive = true;
      _countdown = 5;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        _executeFinalEmergencyAlert();
      }
    });
  }

  Future<void> _prefetchLocation() async {
    try {
      _currentPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (e) {
      debugPrint("Location prefetch error: $e");
    }
  }

  Future<void> _executeFinalEmergencyAlert() async {
    _stopSiren();
    
    if (mounted) {
      setState(() {
        _isCountdownActive = false;
        _isAlertSent = true;
      });
    }

    // Trigger actions simultaneously
    _sendSmsToAllContacts(); 
    _callPrimaryContact();
    
    _startRecording();
    _startCloudTracking();
  }

  Future<void> _sendSmsToAllContacts() async {
    if (_trustedContacts.isEmpty) return;
    try {
      Position pos = _currentPosition ?? await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      String mapLink = "https://www.google.com/maps/search/?api=1&query=${pos.latitude},${pos.longitude}";
      String message = "🆘 EMERGENCY! I need help. My live location: $mapLink";
      
      for (var contact in _trustedContacts) {
        String number = contact['phone']?.toString().replaceAll(' ', '') ?? "";
        if (number.isNotEmpty) {
          try {
            await platform.invokeMethod('sendSms', {
              "phone": number,
              "message": message,
            });
            debugPrint("SMS Sent to $number");
          } on PlatformException catch (e) {
            debugPrint("Failed to send SMS: '${e.message}'.");
          }
        }
      }
    } catch (e) {
      debugPrint("SMS Failed: $e");
    }
  }

  void _callPrimaryContact() async {
    String num = "100";
    if (_trustedContacts.isNotEmpty) {
      num = _trustedContacts.first['phone']?.toString().replaceAll(' ', '') ?? "100";
    }
    
    // Using flutter_phone_direct_caller for automatic dialing
    await FlutterPhoneDirectCaller.callNumber(num);
  }

  void _startCloudTracking() {
    _updateFirestoreLocation();
    _cloudTrackingTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_isAlertSent) {
        _updateFirestoreLocation();
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _updateFirestoreLocation() async {
    try {
      Position position = _currentPosition ?? await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('active_sos_alerts').doc(user.uid).set({
          'userName': user.displayName ?? "User",
          'latitude': position.latitude,
          'longitude': position.longitude,
          'timestamp': FieldValue.serverTimestamp(),
          'isActive': true,
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint("Tracking error: $e");
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await Permission.microphone.request().isGranted) {
        final directory = await getApplicationDocumentsDirectory();
        final String filePath = '${directory.path}/sos_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(const RecordConfig(), path: filePath);
      }
    } catch (e) {
      debugPrint("Mic error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isAlertSent) return _buildAlertSentScreen();

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        title: const Text("SOS", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), 
        backgroundColor: Colors.transparent, 
        elevation: 0,
        centerTitle: true,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!_isCountdownActive) ...[
              _buildMainSosButton(),
              const SizedBox(height: 25),
              const Text(
                "Click SOS button",
                style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.w500),
              ),
            ] else ...[
              _buildCountdownUI(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMainSosButton() {
    return GestureDetector(
      onTap: _triggerSosProcess,
      child: ScaleTransition(
        scale: _pulseAnimation,
        child: Container(
          width: 220, height: 220,
          decoration: BoxDecoration(
            shape: BoxShape.circle, 
            color: Colors.red.withValues(alpha: 0.1), 
            border: Border.all(color: Colors.red.withValues(alpha: 0.3), width: 2),
          ),
          child: Center(
            child: Container(
              width: 180, height: 180,
              decoration: const BoxDecoration(
                shape: BoxShape.circle, 
                gradient: RadialGradient(colors: [Color(0xFFFF5252), Color(0xFFD32F2F)]), 
                boxShadow: [BoxShadow(color: Colors.red, blurRadius: 40, spreadRadius: 5)],
              ),
              child: const Center(child: Text("SOS", style: TextStyle(color: Colors.white, fontSize: 50, fontWeight: FontWeight.w900))),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownUI() {
    return Column(
      children: [
        const Icon(Icons.warning_rounded, color: Colors.red, size: 80),
        const SizedBox(height: 20),
        const Text("ALERTING IN", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        Text("$_countdown", style: const TextStyle(color: Colors.red, fontSize: 140, fontWeight: FontWeight.bold)),
        const SizedBox(height: 40),
        ElevatedButton(
          onPressed: () { 
            _timer?.cancel(); 
            _stopSiren(); 
            setState(() => _isCountdownActive = false); 
          }, 
          style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15)), 
          child: const Text("CANCEL", style: TextStyle(fontWeight: FontWeight.bold))
        ),
      ],
    );
  }

  Widget _buildAlertSentScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 100),
            const SizedBox(height: 20),
            const Text("Alert Sent!", style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            const Padding(
              padding: EdgeInsets.all(25), 
              child: Text(
                "Emergency SMS sent and call initiated automatically.", 
                textAlign: TextAlign.center, 
                style: TextStyle(color: Colors.white70, fontSize: 16)
              )
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: () => setState(() => _isAlertSent = false),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white10,
                padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 15),
              ),
              child: const Text("Done", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
