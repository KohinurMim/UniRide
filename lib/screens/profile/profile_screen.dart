import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final Function(String screenName)? onNavigate;

  const ProfileScreen({
    super.key,
    required this.onLogout,
    this.onNavigate,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String userName = 'Sumaiya Aiman';
  String userEmail = 'aimansumaiya196@gmail.com';
  String userPhone = '+1 555-0192';
  String userRole = 'Student';
  String userIdNumber = '2024-98421';
  bool notificationsEnabled = true;

  bool isEditingPersonalInfo = false;
  final _inlineFormKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _idController;
  bool isSavingInline = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: userName);
    _phoneController = TextEditingController(text: userPhone);
    _idController = TextEditingController(text: userIdNumber);
    _loadUserProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _idController.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      setState(() {
        if (user.displayName != null && user.displayName!.isNotEmpty) {
          userName = user.displayName!;
          _nameController.text = user.displayName!;
        }
        if (user.email != null && user.email!.isNotEmpty) {
          userEmail = user.email!;
        }
      });

      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          setState(() {
            if (data['fullName'] != null && data['fullName'].toString().isNotEmpty) {
              userName = data['fullName'];
              _nameController.text = data['fullName'];
            }
            if (data['email'] != null && data['email'].toString().isNotEmpty) {
              userEmail = data['email'];
            }
            if (data['phone'] != null && data['phone'].toString().isNotEmpty) {
              userPhone = data['phone'];
              _phoneController.text = data['phone'];
            }
            if (data['idNumber'] != null && data['idNumber'].toString().isNotEmpty) {
              userIdNumber = data['idNumber'];
              _idController.text = data['idNumber'];
            }
            if (data['role'] != null) {
              final String rawRole = data['role'].toString();
              userRole = rawRole[0].toUpperCase() + rawRole.substring(1);
            }
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _handleLogout() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    widget.onLogout();
  }

  Future<void> _saveInlineProfile() async {
    if (!_inlineFormKey.currentState!.validate()) return;

    setState(() {
      isSavingInline = true;
    });

    final newName = _nameController.text.trim();
    final newPhone = _phoneController.text.trim();
    final newId = _idController.text.trim();

    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await user.updateDisplayName(newName);

        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
          'fullName': newName,
          'phone': newPhone,
          'idNumber': newId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {}

    if (!mounted) return;

    setState(() {
      userName = newName;
      userPhone = newPhone;
      userIdNumber = newId;
      isEditingPersonalInfo = false;
      isSavingInline = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Personal Information updated successfully!'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  void _togglePersonalInfoEdit() {
    setState(() {
      isEditingPersonalInfo = !isEditingPersonalInfo;
      if (isEditingPersonalInfo) {
        _nameController.text = userName;
        _phoneController.text = userPhone;
        _idController.text = userIdNumber;
      }
    });
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) {
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Container(
              width: 400,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'App Settings',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bus Arrival Notifications'),
                    subtitle: const Text('Get real-time alerts when your bus is near'),
                    activeTrackColor: AppColors.primary,
                    value: notificationsEnabled,
                    onChanged: (val) {
                      setModalState(() => notificationsEnabled = val);
                      setState(() => notificationsEnabled = val);
                    },
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Save Settings'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Profile'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // User Header Profile Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primaryLight,
                    child: Icon(Icons.person, color: AppColors.primary, size: 32),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          userEmail,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                userRole,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.successLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      children: [
                        CircleAvatar(
                            radius: 3, backgroundColor: AppColors.success),
                        SizedBox(width: 4),
                        Text(
                          'Online',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _showDigitalPassDialog(context),
              icon: const Icon(Icons.qr_code_2_rounded, size: 22),
              label: const Text('View Digital Bus Pass (QR Code)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(double.infinity, 50),
              ),
            ),
            const SizedBox(height: 20),

            // Profile Actions List
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Material(
                      color: Colors.transparent,
                      child: ListTile(
                        onTap: _togglePersonalInfoEdit,
                        leading: const Icon(Icons.person_outline,
                            color: AppColors.textSecondary, size: 22),
                        title: const Text(
                          'Personal Information',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        trailing: Icon(
                          isEditingPersonalInfo
                              ? Icons.keyboard_arrow_up
                              : Icons.chevron_right,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                      ),
                    ),
                  ),

                  // Inline Edit Form Expansion Panel
                  if (isEditingPersonalInfo) ...[
                    const Divider(height: 1, color: AppColors.divider),
                    Container(
                      padding: const EdgeInsets.all(20),
                      color: const Color(0xFFF8FAFC),
                      child: Form(
                        key: _inlineFormKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Edit Personal Information',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Full Name
                            TextFormField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                prefixIcon: Icon(Icons.person_outline,
                                    color: AppColors.textMuted),
                                fillColor: Colors.white,
                                filled: true,
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter your name'
                                  : null,
                            ),
                            const SizedBox(height: 12),

                            // Phone Number
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                                prefixIcon: Icon(Icons.phone_outlined,
                                    color: AppColors.textMuted),
                                fillColor: Colors.white,
                                filled: true,
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter your phone number'
                                  : null,
                            ),
                            const SizedBox(height: 12),

                            // Student ID Number
                            TextFormField(
                              controller: _idController,
                              decoration: InputDecoration(
                                labelText: '$userRole ID Number',
                                prefixIcon: const Icon(Icons.badge_outlined,
                                    color: AppColors.textMuted),
                                fillColor: Colors.white,
                                filled: true,
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter your ID number'
                                  : null,
                            ),
                            const SizedBox(height: 16),

                            // Inline Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: isSavingInline
                                        ? null
                                        : () {
                                            setState(() {
                                              isEditingPersonalInfo = false;
                                            });
                                          },
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed:
                                        isSavingInline ? null : _saveInlineProfile,
                                    child: isSavingInline
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Text('Save Changes'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const Divider(height: 1, color: AppColors.divider),
                  _buildMenuItem(
                    icon: Icons.alt_route,
                    title: 'My Routes & Stops',
                    onTap: () {
                      if (widget.onNavigate != null) {
                        widget.onNavigate!('Favorite Routes');
                      }
                    },
                  ),
                  const Divider(height: 1, color: AppColors.divider),
                  _buildMenuItem(
                    icon: Icons.notifications_none_rounded,
                    title: 'Notifications',
                    onTap: () {
                      if (widget.onNavigate != null) {
                        widget.onNavigate!('Notifications');
                      }
                    },
                  ),
                  const Divider(height: 1, color: AppColors.divider),
                  _buildMenuItem(
                    icon: Icons.settings_outlined,
                    title: 'App Settings',
                    onTap: _showSettingsDialog,
                  ),
                  const Divider(height: 1, color: AppColors.divider),
                  _buildMenuItem(
                    icon: Icons.help_outline_rounded,
                    title: 'Help & Support',
                    onTap: () {},
                  ),
                  const Divider(height: 1, color: AppColors.divider),
                  _buildMenuItem(
                    icon: Icons.logout,
                    title: 'Logout',
                    textColor: AppColors.danger,
                    iconColor: AppColors.danger,
                    showChevron: false,
                    onTap: _handleLogout,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color textColor = AppColors.textPrimary,
    Color iconColor = AppColors.textSecondary,
    bool showChevron = true,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon, color: iconColor, size: 22),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          trailing: showChevron
              ? const Icon(Icons.chevron_right, color: AppColors.textMuted, size: 20)
              : null,
        ),
      ),
    );
  }

  void _showDigitalPassDialog(BuildContext context) {
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.directions_bus_filled, color: AppColors.primary, size: 36),
            const SizedBox(height: 8),
            const Text(
              'UniRide Digital Bus Pass',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              '$userRole ID: $userIdNumber',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8),
                ],
              ),
              child: const Icon(
                Icons.qr_code_2,
                size: 160,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Show this QR code to the driver upon boarding',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}
