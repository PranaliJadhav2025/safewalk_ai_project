import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
                color: Colors.black.withValues(alpha: 0.9),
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
        height: MediaQuery.of(context).size.height * 0.75,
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
                  var docs = snapshot.data!.docs;
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 30),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      var doc = docs[index];
                      var data = doc.data() as Map<String, dynamic>;
                      String? imageUrl = (data['mediaUrls'] as List?)?.isNotEmpty == true ? data['mediaUrls'][0] : null;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: Colors.grey.shade100),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10)],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: imageUrl != null 
                              ? Image.network(imageUrl, width: 55, height: 55, fit: BoxFit.cover)
                              : Container(width: 55, height: 55, color: const Color(0xFFF0F2FA), child: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent)),
                          ),
                          title: Text(data['type'] ?? "Incident", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(data['location'] ?? "No location", maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                const SizedBox(height: 4),
                                Text(
                                  data['timestamp'] != null ? (data['timestamp'] as Timestamp).toDate().toString().substring(0, 16) : "Just now",
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 28),
                            onPressed: () => _confirmDeleteReport(doc.id),
                          ),
                        ),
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
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15)],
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
                Text(
                  _userName ?? "User Name",
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        currentUser?.email ?? "email@example.com",
                        style: const TextStyle(color: Colors.grey, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF2CB9C8)),
                      onPressed: _showEditNameDialog,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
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
      children: [
        Expanded(child: _buildBadge("Verified User", Icons.check_circle, const Color(0xFF67B26F))),
        const SizedBox(width: 12),
        Expanded(child: _buildBadge("Trusted Reporter", Icons.public, const Color(0xFF3271A5))),
      ],
    );
  }

  Widget _buildBadge(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildSecurityBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F5FF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: Colors.purple, size: 20),
              SizedBox(width: 10),
              Text("Your Data is Secure", style: TextStyle(color: Colors.purple, fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "End-to-end encrypted & anonymized. You control your data - export or delete anytime.",
            style: TextStyle(color: Colors.purple.withValues(alpha: 0.7), fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              "View Privacy Policy",
              style: TextStyle(color: Colors.purple, fontWeight: FontWeight.bold, fontSize: 14, decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsButton() {
    return InkWell(
      onTap: _showReportsSubmitted,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10)],
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: const Row(
          children: [
            Icon(Icons.assignment_turned_in_outlined, color: Color(0xFF3271A5)),
            SizedBox(width: 15),
            Text("Reports Submitted", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
            Spacer(),
            Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildTrustedContactsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Trusted Contacts", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            TextButton(
              onPressed: _addContactDialog,
              child: const Text("Add", style: TextStyle(color: Color(0xFF2CB9C8), fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        StreamBuilder<QuerySnapshot>(
          stream: _contactsStream,
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
              return Column(
                children: snapshot.data!.docs.map((doc) => _buildContactTile(doc)).toList(),
              );
            }
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Center(
                child: Text("No trusted contacts added yet.", style: TextStyle(color: Colors.grey)),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildContactTile(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          const CircleAvatar(backgroundColor: Color(0xFFF0F2FA), child: Icon(Icons.person, color: Color(0xFF3271A5))),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(data['name'] ?? "Unknown", style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(data['phone'] ?? "", style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            onPressed: () => _deleteContact(doc.id),
          ),
        ],
      ),
    );
  }

  void _addContactDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Add Contact"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _contactNameController, decoration: const InputDecoration(hintText: "Name")),
            TextField(controller: _contactPhoneController, decoration: const InputDecoration(hintText: "Phone Number"), keyboardType: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(onPressed: _saveContact, child: const Text("Add", style: TextStyle(color: Color(0xFF2CB9C8)))),
        ],
      ),
    );
  }

  void _saveContact() async {
    if (_contactNameController.text.isNotEmpty && _contactPhoneController.text.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser!.uid)
          .collection('contacts')
          .add({
        'name': _contactNameController.text,
        'phone': _contactPhoneController.text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _contactNameController.clear();
      _contactPhoneController.clear();
      if (mounted) Navigator.pop(context);
    }
  }

  void _deleteContact(String contactId) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser!.uid)
        .collection('contacts')
        .doc(contactId)
        .delete();
  }

  Widget _buildSettingsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Safety Settings", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25),
          ),
          child: Column(
            children: [
              _buildSettingSwitch("Voice Trigger", "Activate SOS by voice command", _voiceTrigger, (v) => _updateSetting('voiceTrigger', v)),
              const Divider(indent: 20, endIndent: 20),
              _buildSettingSwitch("Smartwatch/Band", "Pair wearable device", _smartwatchConnected, (v) => _updateSetting('smartwatchConnected', v)),
              const Divider(indent: 20, endIndent: 20),
              _buildSettingSwitch("Auto Share Location", "Share with trusted contacts on trip", _autoShare, (v) => _updateSetting('autoShare', v)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingSwitch(String title, String subtitle, bool value, Function(bool) onChanged) {
    return SwitchListTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      value: value,
      onChanged: onChanged,
      activeColor: const Color(0xFF2CB9C8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    );
  }
}
