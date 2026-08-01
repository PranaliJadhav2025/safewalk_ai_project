import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/reward_service.dart';

class RewardsScreen extends StatelessWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Consumer<RewardService>(
      builder: (context, rewardService, child) {
        double nextLevelGoal = 100;
        if (rewardService.totalPoints >= 100) nextLevelGoal = 500;
        if (rewardService.totalPoints >= 500) nextLevelGoal = 1500;
        if (rewardService.totalPoints >= 1500) nextLevelGoal = 3000;

        double progress = (rewardService.totalPoints / nextLevelGoal).clamp(0.0, 1.0);

        int reportsToNextBadge = 0;
        String nextReportBadgeName = "";
        if (rewardService.totalReports < 1) {
          reportsToNextBadge = 1 - rewardService.totalReports;
          nextReportBadgeName = "First Responder";
        } else if (rewardService.totalReports < 5) {
          reportsToNextBadge = 5 - rewardService.totalReports;
          nextReportBadgeName = "Genuine Reporter";
        } else if (rewardService.totalReports < 10) {
          reportsToNextBadge = 10 - rewardService.totalReports;
          nextReportBadgeName = "Safety Elite";
        } else if (rewardService.totalReports < 15) {
          reportsToNextBadge = 15 - rewardService.totalReports;
          nextReportBadgeName = "Safety Guardian";
        }

        return Scaffold(
          backgroundColor: const Color(0xFFF0F4F8),
          appBar: AppBar(
            title: const Text("Rewards & Achievements",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white, fontFamily: 'ProductSans')),
            backgroundColor: const Color(0xFF3271A5),
            foregroundColor: Colors.white,
            elevation: 0,
            centerTitle: true,
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 16, top: 12, bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.monetization_on, color: Colors.amber, size: 20),
                    const SizedBox(width: 5),
                    Text("${rewardService.totalCoins}",
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'ProductSans')),
                  ],
                ),
              )
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async => rewardService.notifyListeners(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  Container(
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
                    padding: const EdgeInsets.fromLTRB(25, 10, 25, 40),
                    child: Column(
                      children: [
                        StreamBuilder<DocumentSnapshot>(
                            stream: FirebaseFirestore.instance.collection('users').doc(user?.uid).snapshots(),
                            builder: (context, snapshot) {
                              String? photoUrl;
                              if (snapshot.hasData && snapshot.data!.exists) {
                                try {
                                  photoUrl = snapshot.data!.get('photoUrl');
                                } catch (e) {
                                  photoUrl = null;
                                }
                              }

                              return Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                                child: CircleAvatar(
                                  radius: 45,
                                  backgroundColor: Colors.white,
                                  backgroundImage: (photoUrl != null && !photoUrl.startsWith('data:image')) ? NetworkImage(photoUrl) : null,
                                  child: (photoUrl != null && photoUrl.startsWith('data:image'))
                                      ? ClipOval(child: Image.memory(base64Decode(photoUrl.split(',').last), fit: BoxFit.cover, width: 90, height: 90))
                                      : (photoUrl == null ? const Icon(Icons.person, size: 50, color: Color(0xFF3271A5)) : null),
                                ),
                              );
                            }
                        ),
                        const SizedBox(height: 15),
                        Text(
                          rewardService.level,
                          style: const TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1.2, fontFamily: 'ProductSans'),
                        ),
                        const Text(
                          "Safety Champion",
                          style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, fontFamily: 'ProductSans'),
                        ),
                        const SizedBox(height: 25),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("LVL XP", style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'ProductSans')),
                            Text("${rewardService.totalPoints} / ${nextLevelGoal.toInt()} pts",
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'ProductSans')),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 10,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Transform.translate(
                    offset: const Offset(0, -25),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(25),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 20, offset: const Offset(0, 10))],
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 25, horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _summaryItem(context, rewardService.totalDistance.toStringAsFixed(2), "KM WALKED", Icons.directions_walk, const Color(0xFF3271A5)),
                            Container(width: 1, height: 40, color: Colors.grey[200]),
                            _summaryItem(context, "${rewardService.totalReports}", "REPORTS", Icons.verified_user, const Color(0xFF67B26F)),
                            Container(width: 1, height: 40, color: Colors.grey[200]),
                            _summaryItem(context, "${rewardService.totalCoins}", "COINS", Icons.toll, Colors.orange),
                          ],
                        ),
                      ),
                    ),
                  ),

                  if (reportsToNextBadge > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.orange.withOpacity(0.1)),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10)],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.orange.withOpacity(0.1), shape: BoxShape.circle),
                              child: const Icon(Icons.auto_awesome, color: Colors.orange),
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text("Next: $nextReportBadgeName",
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1A1A1A), fontFamily: 'ProductSans')),
                                  const SizedBox(height: 4),
                                  Text("Submit $reportsToNextBadge more reports to unlock this badge.",
                                      style: TextStyle(color: Colors.grey[600], fontSize: 12, fontFamily: 'ProductSans')),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  const SizedBox(height: 30),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 25),
                    child: Row(
                      children: [
                        Text("Achievement Gallery",
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1A1A1A), fontFamily: 'ProductSans')),
                        Spacer(),
                        Icon(Icons.stars, color: Colors.amber, size: 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 3,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    mainAxisSpacing: 25,
                    crossAxisSpacing: 15,
                    childAspectRatio: 0.85,
                    children: [
                      _badgeIcon("1KM Journey", Icons.hiking, Colors.blue, rewardService.earnedBadges.contains('dist_1km')),
                      _badgeIcon("Safe 5KM", Icons.directions_run, Colors.indigo, rewardService.earnedBadges.contains('dist_5km')),
                      _badgeIcon("Elite 20KM", Icons.workspace_premium, Colors.purple, rewardService.earnedBadges.contains('dist_20km')),
                      _badgeIcon("Responder", Icons.campaign, Colors.teal, rewardService.earnedBadges.contains('rep_1')),
                      _badgeIcon("Genuine", Icons.verified, Colors.green, rewardService.earnedBadges.contains('rep_5')),
                      _badgeIcon("Safety Elite", Icons.military_tech, Colors.orange, rewardService.earnedBadges.contains('rep_10')),
                      _badgeIcon("Guardian", Icons.security, Colors.deepOrange, rewardService.earnedBadges.contains('rep_15')),
                    ],
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _summaryItem(BuildContext context, String value, String label, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 26),
        const SizedBox(height: 8),
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1A1A1A), fontFamily: 'ProductSans')),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey[500], letterSpacing: 0.5, fontFamily: 'ProductSans')),
      ],
    );
  }

  Widget _badgeIcon(String name, IconData icon, Color color, bool earned) {
    return Column(
      children: [
        Container(
          height: 70,
          width: 70,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: earned ? color.withOpacity(0.1) : Colors.grey[100],
            border: Border.all(
              color: earned ? color.withOpacity(0.5) : Colors.grey[300]!,
              width: 2,
            ),
            boxShadow: earned ? [BoxShadow(color: color.withOpacity(0.15), blurRadius: 10, offset: const Offset(0, 4))] : [],
          ),
          child: Icon(
              icon,
              color: earned ? color : Colors.grey[400],
              size: 32
          ),
        ),
        const SizedBox(height: 10),
        Text(
          name,
          style: TextStyle(
              fontSize: 11,
              fontWeight: earned ? FontWeight.bold : FontWeight.normal,
              color: earned ? const Color(0xFF1A1A1A) : Colors.grey[500],
              fontFamily: 'ProductSans'
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
