import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';

class FeedbackScreen extends StatefulWidget {
  final VoidCallback onBack;

  const FeedbackScreen({
    super.key,
    required this.onBack,
  });

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  String selectedIssue = 'Late Bus';
  final TextEditingController messageController = TextEditingController();
  bool isSubmitting = false;

  final List<Map<String, dynamic>> issueTypes = [
    {
      'title': 'Late Bus',
      'icon': Icons.access_time_rounded,
    },
    {
      'title': 'Overcrowded',
      'icon': Icons.groups_rounded,
    },
    {
      'title': 'Route Issue',
      'icon': Icons.alt_route_rounded,
    },
    {
      'title': 'Other',
      'icon': Icons.more_horiz_rounded,
    },
  ];

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    setState(() {
      isSubmitting = true;
    });

    final messenger = ScaffoldMessenger.of(context);

    try {
      final User? user = FirebaseAuth.instance.currentUser;
      final String uid = user?.uid ?? 'anonymous_student';
      final String email = user?.email ?? '';
      String studentName = user?.displayName ?? 'Student User';

      // Fetch full name from Firestore user profile if available
      if (user != null) {
        try {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
          if (userDoc.exists && userDoc.data() != null) {
            final data = userDoc.data()!;
            if (data['fullName'] != null && data['fullName'].toString().isNotEmpty) {
              studentName = data['fullName'];
            }
          }
        } catch (_) {}
      }

      // Exact top-level collection path: 'feedback'
      await FirebaseFirestore.instance.collection('feedback').add({
        'studentId': uid,
        'studentName': studentName,
        'studentEmail': email,
        'issueType': selectedIssue,
        'message': messageController.text.trim(),
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Feedback submitted and saved to Cloud Firestore!'),
          backgroundColor: AppColors.success,
          duration: Duration(seconds: 3),
        ),
      );

      widget.onBack();
    } catch (e) {
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to submit feedback: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack,
        ),
        title: const Text('Feedback / Complaint'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What type of issue?',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.5,
              ),
              itemCount: issueTypes.length,
              itemBuilder: (context, index) {
                final issue = issueTypes[index];
                final isSelected = selectedIssue == issue['title'];

                return GestureDetector(
                  onTap: isSubmitting
                      ? null
                      : () {
                          setState(() {
                            selectedIssue = issue['title'];
                          });
                        },
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primaryLight : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : AppColors.border,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          issue['icon'] as IconData,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.textSecondary,
                          size: 26,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          issue['title'] as String,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Message (Optional)',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: messageController,
              enabled: !isSubmitting,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Please describe the issue...',
                fillColor: Colors.white,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _buildAttachmentButton(Icons.image_outlined),
                const SizedBox(width: 10),
                _buildAttachmentButton(Icons.camera_alt_outlined),
              ],
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: isSubmitting ? null : _submitFeedback,
              child: isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentButton(IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Icon(
        icon,
        color: AppColors.textSecondary,
        size: 20,
      ),
    );
  }
}
