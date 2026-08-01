import 'dart:convert';
import 'dart:typed_data';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import '../config/api_keys.dart';

/// Consolidated Gemini Service for SafeWalk AI.
/// Handles intelligent incident verification using Gemini 3 Flash Preview.
class GeminiService {
  final GenerativeModel _model;

  GeminiService({http.Client? httpClient})
      : _model = GenerativeModel(
          model: 'gemini-3-flash-preview',
          apiKey: ApiKeys.geminiApiKey,
          httpClient: httpClient,
          // Safety settings are disabled to ensure real-world hazards (which can be graphic)
          // are not blocked by the AI during the verification process.
          safetySettings: [
            SafetySetting(HarmCategory.harassment, HarmBlockThreshold.none),
            SafetySetting(HarmCategory.hateSpeech, HarmBlockThreshold.none),
            SafetySetting(HarmCategory.sexuallyExplicit, HarmBlockThreshold.none),
            SafetySetting(HarmCategory.dangerousContent, HarmBlockThreshold.none),
          ],
        );

  /// Performs an intelligent safety and authenticity analysis on the uploaded image.
  /// PRIORITIZES detecting any real-world hazard or danger over exact category matching.
  Future<Map<String, dynamic>> verifyReport({
    required Uint8List imageBytes,
    required String category,
    required String description,
  }) async {
    try {
      final prompt = """
You are the SafeWalk AI Verification Expert. Your task is to analyze an incident report (image, category, description) and determine if it represents a genuine public safety hazard.

### MISSION:
Determine if the uploaded image depicts a genuine real-world dangerous, unsafe, suspicious, harmful, or emergency situation.

### INTELLIGENT VERIFICATION MANDATE:
1. **HAZARD DETECTION PRIORITY**: Your primary mission is to identify if the image contains ANY genuine threat to public safety.
2. **PRIORITY RULE**: If the image clearly shows ANY genuine unsafe, harmful, suspicious, or dangerous situation, you MUST classify it as VERIFIED, even if the user-selected category is not an exact match.
   - Genuine hazards include: Fire, smoke, flooding, waterlogging, fallen trees, road accidents, damaged vehicles, broken roads, potholes, landslides, broken streetlights, exposed electrical wires, damaged public property, unsafe construction, building collapse, road blockages, oil spills, gas leakage, dangerous animals, suspicious abandoned objects, crowd violence, public fights, harassment contexts, theft situations, or any hazardous object.
3. **SPECIAL HANDLING FOR "OTHER"**: If the user selected the category "Other", independently analyze the image for any genuine safety risk. Never reject a genuine unsafe image simply because it belongs to "Other".
4. **INTELLIGENT ANALYSIS**: Compare the uploaded image with the selected incident category and user description. Accept reasonable real-world matches. Avoid being overly strict.
5. **FAKE REPORT DETECTION**: Only classify as FAKE if the image is clearly unrelated to any public safety concern.
   - Examples of FAKE: Blank images, random household objects, memes, screenshots, cartoons, logos, selfies unrelated to an incident, or normal landscapes with no hazard.

### REWARD NOTIFICATION:
If the final status is "Verified", also include a user notification confirming that the report has been accepted and reward points have been granted.

Add this field to the JSON:

"reward": {
  "points": 25,
  "message": "✅ Report verified successfully! Thank you for helping keep the community safe. You have earned 25 reward points."
}

If the status is "Fake", return:

"reward": {
  "points": 0,
  "message": "❌ Report could not be verified. No reward points have been awarded."
}

### OUTPUT REQUIREMENTS:
- Return ONLY a structured JSON object.
- Status MUST be either "Verified" or "Fake". No other status is allowed.
- Include a confidence score (0-100) and a brief reason.

JSON format:
{
  "status": "Verified" | "Fake",
  "confidence": number,
  "reason": "string",
  "reward": {
    "points": number,
    "message": "string"
  }
}
""";

      final content = [
        Content.multi([
          TextPart(prompt),
          DataPart('image/jpeg', imageBytes),
        ])
      ];

      final response = await _model.generateContent(content);
      final text = response.text;

      if (text == null || text.isEmpty) {
        throw Exception("Gemini returned an empty response.");
      }

      // Extract JSON if AI wrapped it in markdown
      String cleanJson = text.trim();
      if (cleanJson.contains("```json")) {
        cleanJson = cleanJson.split("```json")[1].split("```")[0].trim();
      } else if (cleanJson.contains("```")) {
        cleanJson = cleanJson.split("```")[1].split("```")[0].trim();
      }

      final Map<String, dynamic> result = jsonDecode(cleanJson);
      
      // Normalize status and return
      String rawStatus = result['status']?.toString().toLowerCase() ?? 'fake';
      String normalizedStatus = (rawStatus == 'verified') ? 'Verified' : 'Fake';
      
      return {
        'status': normalizedStatus,
        'confidence': result['confidence'] ?? 0,
        'reason': result['reason'] ?? 'Verification completed.',
        'reward': result['reward'] ?? {
          'points': normalizedStatus == 'Verified' ? 25 : 0,
          'message': normalizedStatus == 'Verified' 
              ? '✅ Report verified successfully! Thank you for helping keep the community safe. You have earned 25 reward points.' 
              : '❌ Report could not be verified. No reward points have been awarded.'
        }
      };
    } catch (e) {
      print("Gemini API Error: $e");
      // Return specific structure for API failures as requested to avoid false "Fake" classification
      return {
        'status': 'Verification Service Unavailable',
        'confidence': 0,
        'reason': e.toString(),
        'reward': {
          'points': 0,
          'message': 'Unable to process reward at this time.'
        }
      };
    }
  }
}
