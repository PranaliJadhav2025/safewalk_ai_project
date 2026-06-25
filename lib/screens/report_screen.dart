import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:uuid/uuid.dart';
import 'package:provider/provider.dart';
import '../services/reward_service.dart';
import 'package:path/path.dart' as p;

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
  Position? _currentPosition;
  int _reportsThisWeek = 0;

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
  void initState() {
    super.initState();
    _fetchWeeklyReportCount();
  }

  Future<void> _fetchWeeklyReportCount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final now = DateTime.now();
    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));

    try {
      final query = await FirebaseFirestore.instance
          .collection('reports')
          .where('userId', isEqualTo: user.uid)
          .get();

      if (mounted) {
        final weeklyDocs = query.docs.where((doc) {
          final data = doc.data();
          if (data['timestamp'] == null) return false;
          final date = (data['timestamp'] as Timestamp).toDate();
          return date.isAfter(startOfWeek);
        }).toList();

        setState(() {
          _reportsThisWeek = weeklyDocs.length;
        });
      }
    } catch (e) {
      debugPrint("Error fetching weekly count: $e");
    }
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
                leading: const Icon(Icons.photo_library, color: Color(0xFF3271A5)),
                title: const Text('Upload Multiple Photos', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(context);
                  _pickMultipleImages();
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam, color: Color(0xFF3271A5)),
                title: const Text('Upload Video', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(context);
                  _pickVideo();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMultipleImages() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(imageQuality: 70);
      if (images.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(images.map((img) => File(img.path)));
        });
      }
    } catch (e) {
      debugPrint("Error picking images: $e");
    }
  }

  Future<void> _pickVideo() async {
    try {
      final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
      if (video != null) {
        setState(() {
          _selectedFiles.add(File(video.path));
        });
      }
    } catch (e) {
      debugPrint("Error picking video: $e");
    }
  }

  Future<void> _detectLocation() async {
    setState(() => _isLocating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw 'Location services are disabled.';

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw 'Location permissions are denied';
      }

      Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high)
      );
      _currentPosition = position;

      List<Placemark> placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        setState(() {
          _locationController.text = "${place.street ?? ""}, ${place.subLocality ?? ""}, ${place.locality ?? ""}".replaceAll(", ,", ",").trim();
          if (_locationController.text.startsWith(",")) _locationController.text = _locationController.text.substring(1).trim();
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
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
    });
  }

  Future<void> _submitReport() async {
    if (_locationController.text.isEmpty || _descController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all details"), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isUploading = true);

    try {
      double finalLat = _currentPosition?.latitude ?? 0.0;
      double finalLng = _currentPosition?.longitude ?? 0.0;

      if (_currentPosition == null && _locationController.text.isNotEmpty) {
        try {
          List<Location> locations = await locationFromAddress(_locationController.text);
          if (locations.isNotEmpty) {
            finalLat = locations.first.latitude;
            finalLng = locations.first.longitude;
          }
        } catch (e) {
          debugPrint("Geocoding failed: $e");
        }
      }

      bool hasCoordinates = finalLat != 0.0 && finalLng != 0.0;
      bool hasDescription = _descController.text.trim().length >= 10;
      bool isGenuine = hasCoordinates && hasDescription;

      String reportId = const Uuid().v4();
      List<String> mediaUrls = [];

      if (_selectedFiles.isNotEmpty) {
        for (var file in _selectedFiles) {
          try {
            String ext = p.extension(file.path).toLowerCase();
            String fileName = "${const Uuid().v4()}$ext";
            Reference ref = FirebaseStorage.instance.ref().child("reports").child(reportId).child(fileName);
            UploadTask uploadTask = ref.putFile(file);
            TaskSnapshot snapshot = await uploadTask;
            String downloadUrl = await snapshot.ref.getDownloadURL();
            mediaUrls.add(downloadUrl);
          } catch (storageError) {
            debugPrint("Individual File Storage Error: $storageError");
          }
        }
      }

      final reportData = {
        "id": reportId,
        "userId": user.uid,
        "type": _selectedType,
        "location": _locationController.text,
        "description": _descController.text,
        "mediaUrls": mediaUrls,
        "isGenuine": isGenuine,
        "timestamp": FieldValue.serverTimestamp(),
        "lat": finalLat,
        "lng": finalLng,
      };

      await FirebaseFirestore.instance.collection("reports").doc(reportId).set(reportData);

      if (mounted) {
        final rewardService = Provider.of<RewardService>(context, listen: false);
        await rewardService.addReport(isGenuine);

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(children: [Icon(Icons.check_circle, color: Colors.green), SizedBox(width: 10), Text("Success", style: TextStyle(fontSize: 18))]),
            content: const Text("Verified report submitted! You've earned reward points and coins.", style: TextStyle(fontSize: 14)),
            actions: [
              TextButton(onPressed: () { Navigator.pop(context); _resetForm(); _fetchWeeklyReportCount(); }, child: const Text("GREAT!", style: TextStyle(fontSize: 14))),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  Text("Your identity is protected • Reports are encrypted", style: TextStyle(color: Colors.white70, fontSize: 12)),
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
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8)]),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on, color: Color(0xFFE5533D), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _locationController,
                            style: const TextStyle(fontSize: 14),
                            onChanged: (val) { if (_currentPosition != null) setState(() => _currentPosition = null); },
                            decoration: const InputDecoration(hintText: "Enter location address", border: InputBorder.none, hintStyle: TextStyle(fontSize: 14)),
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
                  _label("Evidence (Photos or Video Required)"),
                  const SizedBox(height: 12),
                  _buildMediaSelector(),

                  const SizedBox(height: 35),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isUploading ? null : _submitReport,
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3271A5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      child: _isUploading ? const CircularProgressIndicator(color: Colors.white) : const Text("SUBMIT SECURE REPORT", style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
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
                                "$_reportsThisWeek / 10 reports this week", 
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
                            value: (_reportsThisWeek / 10).clamp(0.0, 1.0),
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
            decoration: BoxDecoration(color: isSelected ? const Color(0xFFE5533D) : Colors.white, borderRadius: BorderRadius.circular(10), boxShadow: [if (!isSelected) BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 4)]),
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
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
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
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.cloud_upload_outlined, color: Colors.grey.shade400, size: 30),
                  const SizedBox(height: 8),
                  const Text("Add more photos or video", style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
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
