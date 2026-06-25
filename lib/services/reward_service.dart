import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RewardService with ChangeNotifier {
  int _totalPoints = 0;
  int _totalCoins = 0;
  int _totalReports = 0;
  double _totalDistance = 0.0;

  int get totalPoints => _totalPoints;
  int get totalCoins => _totalCoins;
  int get totalReports => _totalReports;
  double get totalDistance => _totalDistance;

  List<String> get earnedBadges {
    List<String> badges = [];
    if (_totalDistance >= 1.0) badges.add("1KM Journey");
    if (_totalDistance >= 10.0) badges.add("10KM Hero");
    if (_totalReports >= 1) badges.add("First Responder");
    if (_totalReports >= 5) badges.add("Genuine Reporter");
    if (_totalPoints >= 500) badges.add("Safety Guardian");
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
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint("Error loading rewards: $e");
    }
  }

  Future<void> addReport(bool isGenuine) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    int pointsToAdd = isGenuine ? 50 : 10;
    int coinsToAdd = isGenuine ? 25 : 5;

    _totalPoints += pointsToAdd;
    _totalCoins += coinsToAdd;
    _totalReports += 1;

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'points': FieldValue.increment(pointsToAdd),
        'coins': FieldValue.increment(coinsToAdd),
        'reportsCount': FieldValue.increment(1),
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
