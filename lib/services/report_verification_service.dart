import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_keys.dart';
import 'ai_analysis_service.dart';
import 'duplicate_detection_service.dart';
import 'reward_service.dart';

/// Orchestrates the verification process for new incident reports with maximum performance.
class ReportVerificationService {
  late final AIAnalysisService _aiService;
  final DuplicateDetectionService _duplicateService = DuplicateDetectionService();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  // Reuse HTTP client for multiple requests
  final http.Client _httpClient = http.Client();

  ReportVerificationService() {
    _aiService = AIAnalysisService(httpClient: _httpClient);
  }

  /// Performs full verification flow in parallel: Upload, Duplicate check, and AI Analysis.
  Future<Map<String, dynamic>> verifyReport({
    required String reportId,
    required String userId,
    required String locationText,
    required List<File> images,
    required String category,
    required String description,
    required double lat,
    required double lng,
    required RewardService rewardService,
  }) async {
    try {
      if (images.isEmpty) {
        return {
          'status': 'Error',
          'reason': 'No images provided for verification.'
        };
      }

      // Pre-read image bytes in parallel to avoid repeated disk I/O and facilitate parallel service calls
      final imageBytesList = await Future.wait(images.map((img) => img.readAsBytes()));

      // START PARALLEL OPERATIONS
      // We run Image Upload, Duplicate Detection, and AI Analysis simultaneously
      final uploadFuture = _uploadAllImages(imageBytesList);
      final duplicateFuture = _duplicateService.isDuplicate(lat, lng, category);
      final aiFuture = _aiService.analyzeImage(imageBytesList.first, category, description);

      // Wait for the essential verification tasks to complete first
      final results = await Future.wait([
        uploadFuture,
        duplicateFuture,
        aiFuture,
      ]);

      final List<String> mediaUrls = results[0] as List<String>;
      final bool isDuplicate = results[1] as bool;
      final Map<String, dynamic> aiResults = results[2] as Map<String, dynamic>;

      if (mediaUrls.isEmpty) {
        return {
          'status': 'Verification Service Unavailable',
          'reason': 'Failed to upload images to Cloudinary.'
        };
      }

      // 1. Duplicate Detection Check
      if (isDuplicate) {
        return {
          'status': 'Fake',
          'reason': 'A similar report was recently submitted in this area.'
        };
      }

      // 2. AI Analysis Result
      String aiStatus = aiResults['status'] ?? 'Fake';
      double confidence = (aiResults['confidence'] ?? 0.0).toDouble();
      String reason = aiResults['reason'] ?? 'AI could not verify the authenticity of the report.';

      // 3. Final Firestore Sync and Reward Processing
      if (aiStatus == 'Verified') {
        final reportData = {
          "id": reportId,
          "userId": userId,
          "type": category,
          "location": locationText,
          "description": description,
          "mediaUrls": mediaUrls,
          "status": "Approved",
          "timestamp": FieldValue.serverTimestamp(),
          "lat": lat,
          "lng": lng,
          "deviceId": "Detected_Mobile_Device",
          "isGenuine": true,
          'verificationStatus': 'Verified',
          'verificationReason': reason,
          'confidence': confidence,
          'verifiedAt': FieldValue.serverTimestamp(),
        };

        // Parallelize Firestore write and Reward update
        await Future.wait([
          _firestore.collection('reports').doc(reportId).set(reportData),
          rewardService.addReport(true),
        ]);
        
        return {'status': 'Verified', 'reason': reason};

      } else if (aiStatus == 'Fake') {
        debugPrint("AI returned Fake. Report NOT saved to Firestore.");
        return {'status': 'Fake', 'reason': reason};

      } else {
        // Handle Service Unavailable - Save as Pending Manual Review
        await _firestore.collection('reports').doc(reportId).set({
          "id": reportId,
          "userId": userId,
          "type": category,
          "location": locationText,
          "description": description,
          "mediaUrls": mediaUrls,
          "status": "Pending Manual Review",
          "timestamp": FieldValue.serverTimestamp(),
          "lat": lat,
          "lng": lng,
          "deviceId": "Detected_Mobile_Device",
          "isGenuine": false,
          'verificationStatus': 'Verification Service Unavailable',
          'verificationReason': reason,
          'confidence': 0,
        });

        return {
          'status': 'Verification Service Unavailable',
          'reason': reason
        };
      }
    } catch (e) {
      debugPrint("Error in optimized report verification flow: $e");
      return {
        'status': 'Verification Service Unavailable',
        'reason': 'An internal error occurred: ${e.toString()}'
      };
    }
  }

  /// Uploads all images in parallel using pre-read bytes
  Future<List<String>> _uploadAllImages(List<Uint8List> imageBytesList) async {
    try {
      final uploadTasks = imageBytesList.map((bytes) => _uploadToCloudinary(bytes)).toList();
      final results = await Future.wait(uploadTasks);
      return results.where((url) => url != null).cast<String>().toList();
    } catch (e) {
      debugPrint("Parallel Upload Error: $e");
      return [];
    }
  }

  Future<String?> _uploadToCloudinary(Uint8List imageBytes) async {
    try {
      final url = Uri.parse('https://api.cloudinary.com/v1_1/${ApiKeys.cloudinaryCloudName}/image/upload');
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = ApiKeys.cloudinaryUploadPreset
        ..files.add(http.MultipartFile.fromBytes('file', imageBytes, filename: 'report_image.jpg'));
      
      final streamedResponse = await _httpClient.send(request);
      if (streamedResponse.statusCode == 200) {
        final responseData = await streamedResponse.stream.bytesToString();
        return jsonDecode(responseData)['secure_url'];
      }
    } catch (e) {
      debugPrint("Individual Cloudinary Upload Error: $e");
    }
    return null;
  }

  /// Only used for explicit user deletion requests.
  Future<void> cleanupReportData(String reportId) async {
    try {
      await _firestore.collection('reports').doc(reportId).delete();
    } catch (e) {
      debugPrint("Cleanup error for report $reportId: $e");
    }
  }
  
  void dispose() {
    _httpClient.close();
  }
}
