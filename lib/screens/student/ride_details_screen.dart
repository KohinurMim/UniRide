import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';

class RideDetailsScreen extends StatefulWidget {
  final String rideId;
  final Map<String, dynamic> rideData;
  final VoidCallback onBack;

  const RideDetailsScreen({
    super.key,
    required this.rideId,
    required this.rideData,
    required this.onBack,
  });

  @override
  State<RideDetailsScreen> createState() => _RideDetailsScreenState();
}

class _RideDetailsScreenState extends State<RideDetailsScreen> {
  bool isBooking = false;
  bool isAlreadyBooked = false;
  String bookingStatus = '';

  @override
  void initState() {
    super.initState();
    _checkExistingBooking();
  }

  Future<void> _checkExistingBooking() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final query = await FirebaseFirestore.instance
            .collection('bookings')
            .where('rideId', isEqualTo: widget.rideId)
            .where('studentId', isEqualTo: user.uid)
            .get();

        if (query.docs.isNotEmpty) {
          if (mounted) {
            setState(() {
              isAlreadyBooked = true;
              bookingStatus = query.docs.first.data()['bookingStatus'] ?? 'Pending';
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error checking booking: $e');
    }
  }

  Future<void> _handleBookRide() async {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to book a ride.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final int availableSeats = widget.rideData['availableSeats'] ?? 0;
    if (availableSeats <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No seats available for this ride.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    if (isAlreadyBooked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('You have already booked this ride (Status: $bookingStatus).'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() {
      isBooking = true;
    });

    try {
      // 1. Fetch Student Profile Name
      String studentName = user.displayName ?? 'Student User';
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (userDoc.exists && userDoc.data() != null) {
          studentName = userDoc.data()!['fullName'] ?? studentName;
        }
      } catch (_) {}

      // 2. Save Booking in Firestore
      await FirebaseFirestore.instance.collection('bookings').add({
        'rideId': widget.rideId,
        'studentId': user.uid,
        'studentName': studentName,
        'studentEmail': user.email ?? '',
        'driverId': widget.rideData['driverId'] ?? '',
        'driverName': widget.rideData['driverName'] ?? 'Driver',
        'busNumber': widget.rideData['busNumber'] ?? 'Bus',
        'startLocation': widget.rideData['startLocation'] ?? '',
        'destination': widget.rideData['destination'] ?? '',
        'travelDate': widget.rideData['travelDate'] ?? '',
        'departureTime': widget.rideData['departureTime'] ?? '',
        'fare': widget.rideData['fare'] ?? 0,
        'bookingStatus': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. Decrement Available Seats in Firestore Ride Document
      if (availableSeats > 0) {
        await FirebaseFirestore.instance
            .collection('rides')
            .doc(widget.rideId)
            .update({
          'availableSeats': availableSeats - 1,
        });
      }

      if (!mounted) return;

      setState(() {
        isAlreadyBooked = true;
        bookingStatus = 'Pending';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ride booked successfully! Status: Pending'),
          backgroundColor: AppColors.success,
          duration: Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Booking error: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isBooking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final driverName = widget.rideData['driverName'] ?? 'Driver';
    final busNumber = widget.rideData['busNumber'] ?? 'Bus';
    final startLocation = widget.rideData['startLocation'] ?? 'Origin';
    final destination = widget.rideData['destination'] ?? 'Destination';
    final travelDate = widget.rideData['travelDate'] ?? 'Today';
    final departureTime = widget.rideData['departureTime'] ?? '08:30 AM';
    final availableSeats = widget.rideData['availableSeats'] ?? 0;
    final fare = widget.rideData['fare'] ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack,
        ),
        title: const Text('Ride Details'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Driver & Bus Header Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.directions_bus_rounded,
                      color: AppColors.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          busNumber,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Driver: $driverName',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: availableSeats > 0
                          ? AppColors.successLight
                          : AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      availableSeats > 0 ? 'Available' : 'Full',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: availableSeats > 0
                            ? AppColors.success
                            : AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Route Details Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Route & Timing',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildDetailRow(
                    icon: Icons.my_location_rounded,
                    iconColor: AppColors.primary,
                    label: 'Starting Location',
                    value: startLocation,
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 11),
                    child: SizedBox(
                      height: 16,
                      child: VerticalDivider(
                          color: AppColors.border, thickness: 1.5),
                    ),
                  ),
                  _buildDetailRow(
                    icon: Icons.location_on_rounded,
                    iconColor: AppColors.danger,
                    label: 'Destination',
                    value: destination,
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: AppColors.divider),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildDetailRow(
                          icon: Icons.calendar_today_outlined,
                          iconColor: AppColors.textMuted,
                          label: 'Travel Date',
                          value: travelDate,
                        ),
                      ),
                      Expanded(
                        child: _buildDetailRow(
                          icon: Icons.access_time_rounded,
                          iconColor: AppColors.textMuted,
                          label: 'Departure Time',
                          value: departureTime,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Seats & Fare Summary Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Available Seats',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$availableSeats seats',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 40,
                    width: 1,
                    color: AppColors.divider,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ticket Fare',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '৳$fare',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // Book Ride Button
            ElevatedButton(
              onPressed: (isBooking || availableSeats <= 0 || isAlreadyBooked)
                  ? null
                  : _handleBookRide,
              style: ElevatedButton.styleFrom(
                backgroundColor: isAlreadyBooked
                    ? AppColors.textMuted
                    : AppColors.primary,
                minimumSize: const Size(double.infinity, 54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: isBooking
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      isAlreadyBooked
                          ? 'Already Booked ($bookingStatus)'
                          : (availableSeats <= 0 ? 'No Seats Available' : 'Book Ride'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
