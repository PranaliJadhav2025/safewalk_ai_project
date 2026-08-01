import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RewardService with ChangeNotifier {
  int _totalPoints = 0;
  int _totalCoins = 0;
  int _totalReports = 0;
  int _weeklyReports = 0;
  double _totalDistance = 0.0;

  int get totalPoints => _totalPoints;
  int get totalCoins => _totalCoins;
  int get totalReports => _totalReports;
  int get weeklyReports => _weeklyReports;
  double get totalDistance => _totalDistance;

  List<String> get earnedBadges {
    List<String> badges = [];
    // Distance Badges
    if (_totalDistance >= 1.0) badges.add('dist_1km');
    if (_totalDistance >= 5.0) badges.add('dist_5km');
    if (_totalDistance >= 20.0) badges.add('dist_20km');
    
    // Report Badges
    if (_totalReports >= 1) badges.add('rep_1');
    if (_totalReports >= 5) badges.add('rep_5');
    if (_totalReports >= 10) badges.add('rep_10'); // New milestone for 10 reports
    if (_totalReports >= 15) badges.add('rep_15');
    
    return badges;
  }

  String get level {
    if (_totalPoints >= 3000) return "Master Guardian";
    if (_totalPoints >= 1500) return "Elite Guardian";
    if (_totalPoints >= 500) return "Advanced Walker";
    if (_totalPoints >= 100) return "Active Walker";
    return "Newbie";
  }

  RewardService() {
    _loadUserRewards();
  }

  Future<void> _loadUserRewards() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data();
        if (data != null) {
          _totalPoints = data['points'] ?? 0;
          _totalCoins = data['coins'] ?? 0;
          _totalReports = data['reportsCount'] ?? 0;
          _totalDistance = (data['distance'] ?? 0.0).toDouble();
        }
      }
      
      // Load weekly count
      await _fetchWeeklyCount();
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading rewards: $e");
    }
  }

  Future<void> _fetchWeeklyCount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final now = DateTime.now();
    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
    final startOfDay = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);

    try {
      final query = await FirebaseFirestore.instance
          .collection('reports')
          .where('userId', isEqualTo: user.uid)
          .where('timestamp', isGreaterThan: Timestamp.fromDate(startOfDay))
          .where('verificationStatus', isEqualTo: 'Verified')
          .get();

      _weeklyReports = query.docs.length;
    } catch (e) {
      debugPrint("Error fetching weekly count: $e");
    }
  }

  Future<void> addReport(bool isGenuine) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Standard points for verified report: 50 points, 25 coins
    int pointsToAdd = isGenuine ? 50 : 10;
    int coinsToAdd = isGenuine ? 25 : 5;

    _totalPoints += pointsToAdd;
    _totalCoins += coinsToAdd;
    if (isGenuine) {
      _totalReports += 1;
      _weeklyReports += 1;
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'points': FieldValue.increment(pointsToAdd),
        'coins': FieldValue.increment(coinsToAdd),
        if (isGenuine) 'reportsCount': FieldValue.increment(1),
      });
      notifyListeners();
    } catch (e) {
      debugPrint("Error updating rewards: $e");
    }
  }

  Future<void> addDistance(double km) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _totalDistance += km;
    _totalPoints += (km * 10).toInt(); // 10 points per KM

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'distance': FieldValue.increment(km),
        'points': FieldValue.increment((km * 10).toInt()),
      });
      notifyListeners();
    } catch (e) {
      debugPrint("Error updating distance: $e");
    }
  }
}
