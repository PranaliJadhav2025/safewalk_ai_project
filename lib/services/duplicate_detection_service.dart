import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

/// Service to detect duplicate reports based on location, category, and time.
class DuplicateDetectionService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Checks if a similar report exists within a 100m radius and 1 hour window.
  /// Optimized with a result limit and specific field filtering.
  Future<bool> isDuplicate(double lat, double lng, String category) async {
    final DateTime oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));

    try {
      // Query recent reports of the same type, limited to 10 for performance
      final QuerySnapshot query = await _firestore
          .collection('reports')
          .where('type', isEqualTo: category)
          .where('timestamp', isGreaterThan: oneHourAgo)
          .limit(10)
          .get();

      for (var doc in query.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final double? existingLat = data['lat']?.toDouble();
        final double? existingLng = data['lng']?.toDouble();

        if (existingLat != null && existingLng != null) {
          // Compare physical distance using Haversine formula
          double distance = Geolocator.distanceBetween(lat, lng, existingLat, existingLng);
          
          // If within 100 meters, flag as potential duplicate
          if (distance < 100) {
            return true;
          }
        }
      }
    } catch (e) {
      print("Duplicate detection error: $e");
    }

    return false;
  }
}
