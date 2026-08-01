import 'dart:io';
import 'dart:typed_data';
import 'gemini_service.dart';
import 'package:http/http.dart' as http;

/// Service to handle AI-based image analysis for incident verification.
/// This service utilizes Gemini 3 Flash Preview to analyze incident authenticity.
class AIAnalysisService {
  late final GeminiService _geminiService;

  AIAnalysisService({http.Client? httpClient}) {
    _geminiService = GeminiService(httpClient: httpClient);
  }

  /// Analyzes the captured image using Gemini 3 Flash Preview.
  /// Evaluates image, category, and description together for public safety hazards.
  Future<Map<String, dynamic>> analyzeImage(Uint8List imageBytes, String category, String description) async {
    try {
      return await _geminiService.verifyReport(
        imageBytes: imageBytes,
        category: category,
        description: description,
      );
    } catch (e) {
      print("AI Analysis Service Error: $e");
      // Return structured error as per "ERROR HANDLING" requirements
      return {
        "status": "Verification Service Unavailable",
        "verificationStatus": "Verification Service Unavailable",
        "verificationReason": e.toString(),
        "confidence": 0,
        "reason": "The AI verification service is currently unavailable: ${e.toString()}"
      };
    }
  }
}
