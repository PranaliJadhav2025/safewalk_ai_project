import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:uuid/uuid.dart';
import 'package:provider/provider.dart';
import '../services/reward_service.dart';
import '../services/report_verification_service.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  final List<File> _selectedFiles = [];
  String _selectedType = "Harassment";
  bool _isLocating = false;
  bool _isUploading = false;
  bool _isVerifying = false;
  String _verificationStatus = '';
  Position? _currentPosition;

  final ReportVerificationService _verificationService = ReportVerificationService();

  final List<Map<String, dynamic>> _incidentTypes = [
    {'name': 'Harassment', 'icon': Icons.person_off},
    {'name': 'Suspicious Activity', 'icon': Icons.visibility_off},
    {'name': 'Poor Lighting', 'icon': Icons.lightbulb_outline},
    {'name': 'Unsafe Area', 'icon': Icons.warning_amber_rounded},
    {'name': 'Other', 'icon': Icons.more_horiz},
  ];

  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  @override
  void dispose() {
    _locationController.dispose();
    _descController.dispose();
    _verificationService.dispose();
    super.dispose();
  }

  Future<void> _showMediaPicker() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF3271A5)),
                title: const Text('Capture Live Photo', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(context);
                  _captureFromCamera();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _captureFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera, imageQuality: 70);
      if (photo != null) {
        setState(() {
          _selectedFiles.add(File(photo.path));
        });
      }
    } catch (e) {
      debugPrint("Error capturing photo: $e");
    }
  }

  Future<void> _detectLocation() async {
    setState(() => _isLocating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location services are disabled.')));
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are denied.')));
          return;
        }
      }
      
      if (permission == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are permanently denied.')));
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          )
      ).catchError((e) async {
        Position? lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) return lastKnown;
        throw 'Could not determine location.';
      });

      _currentPosition = position;

      List<Placemark> placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        
        List<String> addressParts = [];
        if (place.name != null && place.name!.isNotEmpty && place.name != place.thoroughfare) addressParts.add(place.name!);
        if (place.subLocality != null && place.subLocality!.isNotEmpty) addressParts.add(place.subLocality!);
        if (place.thoroughfare != null && place.thoroughfare!.isNotEmpty) addressParts.add(place.thoroughfare!);
        if (place.locality != null && place.locality!.isNotEmpty) addressParts.add(place.locality!);
        if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) addressParts.add(place.administrativeArea!);
        if (place.postalCode != null && place.postalCode!.isNotEmpty) addressParts.add(place.postalCode!);

        setState(() {
          _locationController.text = addressParts.isEmpty 
              ? "Detected: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}" 
              : addressParts.join(", ");
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.redAccent));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _resetForm() {
    _locationController.clear();
    _descController.clear();
    setState(() {
      _selectedFiles.clear();
      _currentPosition = null;
      _verificationStatus = '';
      _isVerifying = false;
      _isUploading = false;
    });
  }

  Future<void> _submitReport() async {
    if (_currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please detect your current location first"), backgroundColor: Colors.orange, behavior: SnackBarBehavior.floating),
      );
      return;
    }

    if (_descController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please provide a description"), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
      return;
    }

    if (_selectedFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("A live photo capture is required for verification"), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() {
      _isUploading = true;
      _isVerifying = true;
      _verificationStatus = 'AI Verification in progress...';
    });

    try {
      double finalLat = _currentPosition!.latitude;
      double finalLng = _currentPosition!.longitude;
      String reportId = const Uuid().v4();

      if (mounted) {
        final rewardService = Provider.of<RewardService>(context, listen: false);
        
        final verificationResult = await _verificationService.verifyReport(
          reportId: reportId,
          userId: user.uid,
          locationText: _locationController.text,
          images: _selectedFiles,
          category: _selectedType,
          description: _descController.text,
          lat: finalLat,
          lng: finalLng,
          rewardService: rewardService,
        );

        String resultStatus = verificationResult['status'] ?? 'Error';
        String resultReason = verificationResult['reason'] ?? '';

        setState(() {
          _isUploading = false;
          _isVerifying = false;
          _verificationStatus = resultStatus;
        });

        String dialogTitle = '';
        String dialogContent = '';
        IconData dialogIcon = Icons.info_outline;
        Color iconColor = Colors.orange;

        if (resultStatus == 'Verified') {
          dialogTitle = "✅ Report Verified!";
          dialogContent = "Your report has been verified successfully and is now live on the map.\n\n$resultReason";
          dialogIcon = Icons.check_circle;
          iconColor = Colors.green;
        } else if (resultStatus == 'Fake') {
          dialogTitle = "❌ Fake Report";
          dialogContent = "$resultReason\n\nNo rewards have been credited, and this report has not been saved.";
          dialogIcon = Icons.cancel;
          iconColor = Colors.red;
        } else {
          dialogTitle = "Verification Pending";
          dialogContent = "Verification service unavailable.\n\n$resultReason";
          dialogIcon = Icons.error_outline;
          iconColor = Colors.grey;
        }

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(children: [
              Icon(dialogIcon, color: iconColor), 
              const SizedBox(width: 10), 
              Expanded(child: Text(dialogTitle, style: const TextStyle(fontSize: 18)))
            ]),
            content: Text(dialogContent, style: const TextStyle(fontSize: 14)),
            actions: [
              TextButton(
                onPressed: () { 
                  Navigator.pop(context); 
                  if (resultStatus == 'Verified' || resultStatus == 'Fake' || resultStatus == 'Verification Service Unavailable') {
                    _resetForm(); 
                  }
                }, 
                child: const Text("OK", style: TextStyle(fontSize: 14))
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      setState(() {
        _isUploading = false;
        _isVerifying = false;
        _verificationStatus = 'Error occurred';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watch RewardService for automatic UI updates on verification
    final rewardService = context.watch<RewardService>();
    final int weeklyCount = rewardService.weeklyReports;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FF),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 50, bottom: 30, left: 20, right: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF3271A5), Color(0xFF2CB9C8)], begin: Alignment.centerLeft, end: Alignment.centerRight),
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Report Incident", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                      Icon(Icons.shield_outlined, color: Colors.white, size: 24),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text("Your identity is protected • AI-Powered Verification", style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label("Location"),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on, color: Color(0xFFE5533D), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _locationController,
                            readOnly: true,
                            style: const TextStyle(fontSize: 14),
                            decoration: const InputDecoration(
                              hintText: "Click the button below to detect location", 
                              border: InputBorder.none, 
                              hintStyle: TextStyle(fontSize: 14)
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _detectLocation,
                    icon: _isLocating ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location, size: 16, color: Color(0xFF3271A5)),
                    label: const Text("Use My Current Location", style: TextStyle(color: Color(0xFF3271A5), fontWeight: FontWeight.bold, fontSize: 12)),
                  ),

                  const SizedBox(height: 20),
                  _label("Incident Type"),
                  const SizedBox(height: 8),
                  _buildTypeGrid(),

                  const SizedBox(height: 25),
                  _label("Description"),
                  const SizedBox(height: 8),
                  _buildDescField(),

                  const SizedBox(height: 25),
                  _label("Evidence (Live Photo Required)"),
                  const SizedBox(height: 12),
                  _buildMediaSelector(),

                  const SizedBox(height: 35),
                  
                  if (_verificationStatus.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Center(
                        child: Column(
                          children: [
                            if (_isUploading || _isVerifying)
                              const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(color: Color(0xFF3271A5), strokeWidth: 3),
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _verificationStatus, 
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3271A5), fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: (_isUploading || _isVerifying) ? null : _submitReport,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3271A5), 
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      child: const Text("SUBMIT SECURE REPORT", style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  
                  const SizedBox(height: 25),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.grey.shade200)),
                    child: Row(
                      children: [
                        const Icon(Icons.analytics_outlined, color: Color(0xFF3271A5), size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text("Weekly Activity", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              Text(
                                "$weeklyCount / 10 reports this week", 
                                style: const TextStyle(color: Colors.grey, fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 35,
                          height: 35,
                          child: CircularProgressIndicator(
                            value: (weeklyCount / 10).clamp(0.0, 1.0),
                            backgroundColor: Colors.grey.shade100,
                            color: const Color(0xFF2CB9C8),
                            strokeWidth: 4,
                          ),
                        ),
                      ],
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
  }

  Widget _label(String text) {
    return Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF263238)));
  }

  Widget _buildTypeGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 2.8, mainAxisSpacing: 8, crossAxisSpacing: 8),
      itemCount: _incidentTypes.length,
      itemBuilder: (context, index) {
        final type = _incidentTypes[index];
        bool isSelected = _selectedType == type['name'];
        return GestureDetector(
          onTap: () => setState(() => _selectedType = type['name']),
          child: Container(
            decoration: BoxDecoration(color: isSelected ? const Color(0xFFE5533D) : Colors.white, borderRadius: BorderRadius.circular(10), boxShadow: [if (!isSelected) BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 4)]),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Icon(type['icon'], color: isSelected ? Colors.white : Colors.grey[400], size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(type['name'], style: TextStyle(color: isSelected ? Colors.white : Colors.grey[600], fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, fontSize: 12))),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDescField() {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: TextField(
        controller: _descController,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: "Describe what happened in detail...",
          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.all(15),
        ),
      ),
    );
  }

  Widget _buildMediaSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: _showMediaPicker,
            child: Container(
              width: 150,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.grey.shade300),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt_outlined, color: Colors.grey.shade400, size: 30),
                  const SizedBox(height: 8),
                  const Text("Capture Live Photo", style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          ..._selectedFiles.asMap().entries.map((entry) {
            int index = entry.key;
            File file = entry.value;
            return Padding(
              padding: const EdgeInsets.only(left: 15),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(file, width: 100, height: 100, fit: BoxFit.cover)),
                  Positioned(
                    right: -5,
                    top: -5,
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedFiles.removeAt(index)),
                      child: Container(
                        decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                        padding: const EdgeInsets.all(4),
                        child: const Icon(Icons.close, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
