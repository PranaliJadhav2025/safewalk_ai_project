import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  User? currentUser = FirebaseAuth.instance.currentUser;
  final TextEditingController _contactNameController = TextEditingController();
  final TextEditingController _contactPhoneController = TextEditingController();
  final TextEditingController _userNameController = TextEditingController();

  bool _isUploading = false;
  String? _localPhotoUrl;
  Stream<QuerySnapshot>? _contactsStream;
  String? _userName;

  bool _voiceTrigger = false;
  bool _autoShare = false;
  bool _smartwatchConnected = false;

  @override
  void initState() {
    super.initState();
    _loadUserSettings();
    _initializeContactsStream();
    
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted) {
        setState(() {
          currentUser = user;
          _initializeContactsStream();
          if (user != null) _loadUserSettings();
        });
      }
    });
  }

  void _initializeContactsStream() {
    if (currentUser != null) {
      _contactsStream = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser!.uid)
          .collection('contacts')
          .orderBy('createdAt', descending: true)
          .snapshots();
    } else {
      _contactsStream = null;
    }
  }

  void _loadUserSettings() async {
    if (currentUser != null) {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
      if (doc.exists && doc.data() != null) {
        Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
        setState(() {
          _userName = data['name'] ?? currentUser?.displayName ?? "User";
          _voiceTrigger = data['voiceTrigger'] ?? false;
          _autoShare = data['autoShare'] ?? false;
          _smartwatchConnected = data['smartwatchConnected'] ?? false;
          _localPhotoUrl = data['photoUrl'];
        });
      }
    }
  }

  void _showExpandImage() {
    if (_localPhotoUrl == null) return;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                color: Colors.black.withOpacity(0.9),
                width: double.infinity,
                height: double.infinity,
                child: Center(
                  child: Hero(
                    tag: 'profile_pic',
                    child: _localPhotoUrl!.startsWith('data:image') 
                        ? Image.memory(base64Decode(_localPhotoUrl!.split(',').last), fit: BoxFit.contain)
                        : Image.network(_localPhotoUrl!, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 40, right: 20,
              child: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 30), onPressed: () => Navigator.pop(context)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source, imageQuality: 25);

    if (pickedFile != null) {
      setState(() => _isUploading = true);
      try {
        File file = File(pickedFile.path);
        List<int> imageBytes = await file.readAsBytes();
        String base64Image = base64Encode(imageBytes);
        String dataUrl = "data:image/jpeg;base64,$base64Image";

        await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).set({'photoUrl': dataUrl}, SetOptions(merge: true));

        if (mounted) {
          setState(() {
            _localPhotoUrl = dataUrl;
            _isUploading = false;
          });
        }
      } catch (e) {
        if (mounted) setState(() => _isUploading = false);
      }
    }
  }

  void _showEditNameDialog() {
    _userNameController.text = _userName ?? "";
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Update Name"),
        content: TextField(
          controller: _userNameController,
          decoration: const InputDecoration(hintText: "Enter your name"),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () async {
              if (_userNameController.text.trim().isNotEmpty) {
                await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).update({'name': _userNameController.text.trim()});
                setState(() => _userName = _userNameController.text.trim());
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text("SAVE", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
          ),
        ],
      ),
    );
  }

  void _updateSetting(String key, bool value) async {
    if (currentUser != null) {
      setState(() {
        if (key == 'voiceTrigger') _voiceTrigger = value;
        if (key == 'autoShare') _autoShare = value;
        if (key == 'smartwatchConnected') _smartwatchConnected = value;
      });
      await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).set({key: value}, SetOptions(merge: true));
    }
  }

  void _showReportsSubmitted() {
    if (currentUser == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("My Reports", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('reports')
                    .where('userId', isEqualTo: currentUser!.uid)
                    // REMOVED orderBy('timestamp') from query to prevent flickering of new reports with null timestamps
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: Color(0xFF3271A5)));
                  }
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.assignment_late_outlined, size: 70, color: Colors.grey),
                          SizedBox(height: 15),
                          Text("No reports submitted yet.", style: TextStyle(color: Colors.grey, fontSize: 16)),
                        ],
                      ),
                    );
                  }
                  
                  // SORT MANUALLY in memory to handle new items with null timestamps correctly
                  var docs = snapshot.data!.docs.toList();
                  docs.sort((a, b) {
                    final aData = a.data() as Map<String, dynamic>;
                    final bData = b.data() as Map<String, dynamic>;
                    final Timestamp? t1 = aData['timestamp'] as Timestamp?;
                    final Timestamp? t2 = bData['timestamp'] as Timestamp?;
                    if (t1 == null) return -1; // Treat null as the newest
                    if (t2 == null) return 1;
                    return t2.compareTo(t1);
                  });

                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 30),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      var doc = docs[index];
                      var data = doc.data() as Map<String, dynamic>;
                      
                      return ReportCard(
                        data: data, 
                        docId: doc.id, 
                        onDelete: (id) => _confirmDeleteReport(id)
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteReport(String reportId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete Report"),
        content: const Text("Are you sure you want to delete this report? This will remove it from the community map permanently."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL", style: TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('reports').doc(reportId).delete();
              if (mounted) Navigator.pop(context);
            },
            child: const Text("DELETE", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FE),
      appBar: AppBar(
        title: const Text("My Profile", style: TextStyle(color: Color(0xFF3271A5), fontWeight: FontWeight.bold, fontSize: 24)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (currentUser != null)
            IconButton(
              icon: const Icon(Icons.logout_outlined, color: Color(0xFF3271A5)),
              onPressed: () => _confirmLogout(),
            ),
        ],
      ),
      body: currentUser == null ? _buildLoginPrompt() : _buildProfileContent(),
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to log out?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (mounted) Navigator.pop(context);
            },
            child: const Text("Logout", style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginPrompt() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock_person_outlined, size: 80, color: Colors.grey),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              builder: (context) => LoginScreen(onLoginSuccess: () {
                if (mounted) {
                  setState(() => currentUser = FirebaseAuth.instance.currentUser);
                  _loadUserSettings();
                  _initializeContactsStream();
                }
              }),
            ),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3271A5)),
            child: const Text("LOGIN TO SEE PROFILE", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          _buildProfileHeaderCard(),
          const SizedBox(height: 20),
          _buildBadgesRow(),
          const SizedBox(height: 30),
          _buildSecurityBanner(),
          const SizedBox(height: 30),
          _buildReportsButton(),
          const SizedBox(height: 30),
          _buildTrustedContactsSection(),
          const SizedBox(height: 30),
          _buildSettingsSection(),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildProfileHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 15)],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: _showExpandImage,
                child: Hero(
                  tag: 'profile_pic',
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: const Color(0xFFF0F2FA),
                    backgroundImage: _localPhotoUrl != null 
                        ? (_localPhotoUrl!.startsWith('data:image') 
                            ? MemoryImage(base64Decode(_localPhotoUrl!.split(',').last)) 
                            : NetworkImage(_localPhotoUrl!) as ImageProvider)
                    : null,
                    child: _localPhotoUrl == null 
                        ? Text((_userName ?? "S")[0].toUpperCase(), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))) 
                        : null,
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: GestureDetector(
                  onTap: () => _pickAndUploadImage(ImageSource.gallery),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Color(0xFF2CB9C8), shape: BoxShape.circle),
                    child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                  ),
                ),
              ),
              if (_isUploading) const Positioned.fill(child: Center(child: CircularProgressIndicator(color: Color(0xFF2CB9C8), strokeWidth: 2))),
            ],
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _userName ?? "Safe Walker",
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.grey),
                      onPressed: _showEditNameDialog,
                    ),
                  ],
                ),
                Text(
                  currentUser?.email ?? "",
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgesRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _badgeItem("Guardian", Icons.security, Colors.orange),
        _badgeItem("Elite", Icons.stars, Colors.blue),
        _badgeItem("Reporter", Icons.verified_user, Colors.green),
      ],
    );
  }

  Widget _badgeItem(String label, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black54)),
      ],
    );
  }

  Widget _buildSecurityBanner() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF3271A5), Color(0xFF2CB9C8)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        children: [
          Icon(Icons.shield, color: Colors.white, size: 40),
          SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Safety Mode Active", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                Text("Your location is protected by SafeWalk AI.", style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsButton() {
    return ListTile(
      onTap: _showReportsSubmitted,
      tileColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      leading: const Icon(Icons.assignment_outlined, color: Color(0xFF3271A5)),
      title: const Text("Reports Submitted", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
    );
  }

  Widget _buildTrustedContactsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Trusted Contacts", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
            TextButton.icon(
              onPressed: _showAddContactDialog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text("Add New"),
              style: TextButton.styleFrom(foregroundColor: const Color(0xFF2CB9C8)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _contactsStream == null 
          ? const Center(child: Text("Login to manage contacts"))
          : StreamBuilder<QuerySnapshot>(
              stream: _contactsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.grey.shade100)),
                    child: const Column(
                      children: [
                        Icon(Icons.people_outline, color: Colors.grey, size: 40),
                        SizedBox(height: 10),
                        Text("No contacts added yet", style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: snapshot.data!.docs.length,
                  itemBuilder: (context, index) {
                    var doc = snapshot.data!.docs[index];
                    var data = doc.data() as Map<String, dynamic>;
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15), side: BorderSide(color: Colors.grey.shade100)),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: const Color(0xFFF0F2FA), child: Text(data['name'][0].toUpperCase(), style: const TextStyle(color: Color(0xFF3271A5)))),
                        title: Text(data['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(data['phone']),
                        trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () => doc.reference.delete()),
                      ),
                    );
                  },
                );
              },
            ),
      ],
    );
  }

  void _showAddContactDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Add Trusted Contact"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _contactNameController, decoration: const InputDecoration(hintText: "Name")),
            const SizedBox(height: 10),
            TextField(controller: _contactPhoneController, decoration: const InputDecoration(hintText: "Phone Number"), keyboardType: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () async {
              if (_contactNameController.text.isNotEmpty && _contactPhoneController.text.isNotEmpty) {
                await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).collection('contacts').add({
                  'name': _contactNameController.text,
                  'phone': _contactPhoneController.text,
                  'createdAt': FieldValue.serverTimestamp(),
                });
                _contactNameController.clear();
                _contactPhoneController.clear();
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text("ADD", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Safety Settings", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
        const SizedBox(height: 15),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10)]),
          child: Column(
            children: [
              _settingsTile("Voice Trigger (SOS)", "Activate SOS by shouting", Icons.mic, _voiceTrigger, (v) => _updateSetting('voiceTrigger', v)),
              const Divider(height: 1, indent: 60),
              _settingsTile("Auto-share Location", "Share route with contacts", Icons.location_on, _autoShare, (v) => _updateSetting('autoShare', v)),
              const Divider(height: 1, indent: 60),
              _settingsTile("Smartwatch Link", "Connect wearable device", Icons.watch, _smartwatchConnected, (v) => _updateSetting('smartwatchConnected', v)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _settingsTile(String title, String subtitle, IconData icon, bool value, Function(bool) onChanged) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      secondary: Icon(icon, color: const Color(0xFF3271A5)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      activeThumbColor: const Color(0xFF2CB9C8),
    );
  }
}

/// Dedicated widget for displaying incident reports in the profile list.
/// Handles readability, "Show More" expansion, and proper imagery.
class ReportCard extends StatefulWidget {
  final Map<String, dynamic> data;
  final String docId;
  final Function(String) onDelete;

  const ReportCard({
    super.key,
    required this.data,
    required this.docId,
    required this.onDelete,
  });

  @override
  State<ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<ReportCard> {
  bool _isExpanded = false;

  void _showFullScreenImage(String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 40, right: 20,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String? imageUrl = (widget.data['mediaUrls'] as List?)?.isNotEmpty == true ? widget.data['mediaUrls'][0] : null;
    String description = widget.data['description'] ?? "No description provided.";
    bool isLong = description.length > 100;
    
    DateTime? dt = widget.data['timestamp'] != null ? (widget.data['timestamp'] as Timestamp).toDate() : null;
    String formattedDate = dt != null ? DateFormat('MMM dd, yyyy • hh:mm a').format(dt) : "Just now";

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Image Header - Clickable
          GestureDetector(
            onTap: imageUrl != null ? () => _showFullScreenImage(imageUrl) : null,
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: imageUrl != null 
                ? Stack(
                    children: [
                      Image.network(
                        imageUrl, 
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                        },
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: Colors.grey[100],
                          child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                        ),
                      ),
                      Positioned(
                        bottom: 10, right: 10,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.zoom_out_map, color: Colors.white, size: 16),
                        ),
                      )
                    ],
                  )
                : Container(
                    color: const Color(0xFFF0F2FA),
                    child: const Icon(Icons.image_not_supported_outlined, size: 40, color: Colors.grey),
                  ),
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2. Incident Type, Status & Action
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3271A5).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.data['type'] ?? "Incident",
                        style: const TextStyle(color: Color(0xFF3271A5), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 22),
                      onPressed: () => widget.onDelete(widget.docId),
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3. Location Display
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 16, color: Colors.redAccent),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        widget.data['location'] ?? "Unknown location",
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // 4. Timing & Date
                Row(
                  children: [
                    const Icon(Icons.access_time, size: 14, color: Colors.grey),
                    const SizedBox(width: 5),
                    Text(
                      formattedDate,
                      style: TextStyle(fontSize: 12, color: Colors.grey[600], fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 15),

                // 5. Description Header
                const Text(
                  "Description",
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black45, letterSpacing: 0.5),
                ),
                const SizedBox(height: 6),
                
                // 6. Description with Readable Line Height and "Show More"
                Text(
                  description,
                  style: const TextStyle(fontSize: 14, height: 1.5, color: Colors.black87, fontWeight: FontWeight.w400),
                  maxLines: _isExpanded ? null : 3,
                  overflow: _isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                ),
                
                if (isLong)
                  InkWell(
                    onTap: () => setState(() => _isExpanded = !_isExpanded),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(
                        _isExpanded ? "Show Less" : "Show More",
                        style: const TextStyle(color: Color(0xFF2CB9C8), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
