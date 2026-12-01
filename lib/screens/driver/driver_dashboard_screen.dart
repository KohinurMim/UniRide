import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/constants/app_colors.dart';

class DriverDashboardScreen extends StatefulWidget {
  final VoidCallback onLogout;

  const DriverDashboardScreen({
    super.key,
    required this.onLogout,
  });

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  bool isTripActive = false;
  bool _isStartingTrip = false;
  bool _hasShownLocationError = false;
  String _activeBusNumber = 'Bus 03';
  String driverName = 'Rafiq Ahmed';
  String bookingTabFilter = 'Pending'; // 'Pending', 'Accepted', 'Rejected'
  StreamSubscription<Position>? _positionSubscription;
  DocumentReference<Map<String, dynamic>>? _activeRideRef;

  @override
  void initState() {
    super.initState();
    _fetchDriverName();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _fetchDriverName() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        if (user.displayName != null && user.displayName!.isNotEmpty) {
          setState(() {
            driverName = user.displayName!;
          });
        }

        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        if (doc.exists && doc.data() != null && doc.data()!['fullName'] != null) {
          final String name = doc.data()!['fullName'].toString().trim();
          if (name.isNotEmpty && mounted) {
            setState(() {
              driverName = name;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching driver name: $e');
    }
  }

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enable device location services.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission is required to share the bus location.',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<DocumentReference<Map<String, dynamic>>> _getOrCreateActiveRide(
    String driverId,
  ) async {
    final rides = FirebaseFirestore.instance.collection('rides');
    final travelDate = DateTime.now().toString().split(' ').first;
    final departureTime = TimeOfDay.now().format(context);
    final existingRides = await rides
        .where('driverId', isEqualTo: driverId)
        .get();
    for (final ride in existingRides.docs) {
      if (ride.data()['status'] == 'active') {
        return ride.reference;
      }
    }

    return rides.add({
      'driverId': driverId,
      'driverName': driverName,
      'startLocation': 'Farmgate',
      'destination': 'University',
      'travelDate': travelDate,
      'departureTime': departureTime,
      'availableSeats': 40,
      'fare': 25.0,
      'busNumber': 'Bus 03',
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Map<String, dynamic> _liveLocationData(Position position, String busNumber) {
    return {
      'isActive': true,
      'busNumber': busNumber,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'speed': position.speed,
      'heading': position.heading,
      'accuracy': position.accuracy,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  void _reportLocationError(String message) {
    if (!mounted || _hasShownLocationError) return;
    _hasShownLocationError = true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.danger),
    );
  }

  Future<void> _publishPosition(
    DocumentReference<Map<String, dynamic>> rideRef,
    String busNumber,
    Position position,
  ) async {
    try {
      await rideRef.update({
        'liveLocation': _liveLocationData(position, busNumber),
      });
      _hasShownLocationError = false;
    } catch (error) {
      debugPrint('Live GPS Firestore update error: $error');
      _reportLocationError('Unable to publish the latest GPS location.');
    }
  }

  Future<void> _startTrip() async {
    if (isTripActive || _isStartingTrip) return;
    setState(() => _isStartingTrip = true);

    try {
      if (!await _ensureLocationPermission() || !mounted) return;

      final initialPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final user = FirebaseAuth.instance.currentUser;
      final rideRef = await _getOrCreateActiveRide(user?.uid ?? 'driver_demo');
      final rideData = (await rideRef.get()).data() ?? {};
      final storedBusNumber = rideData['busNumber']?.toString().trim();
      final busNumber = storedBusNumber == null || storedBusNumber.isEmpty
          ? 'Bus 03'
          : storedBusNumber;

      await rideRef.update({
        'status': 'active',
        'tripStartedAt': FieldValue.serverTimestamp(),
        'liveLocation': _liveLocationData(initialPosition, busNumber),
      });
      _activeRideRef = rideRef;

      await _positionSubscription?.cancel();
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen(
        (position) {
          unawaited(_publishPosition(rideRef, busNumber, position));
        },
        onError: (Object error) {
          debugPrint('Live GPS update error: $error');
          _reportLocationError('Phone GPS tracking stopped: $error');
        },
      );

      // Also store in driver_locations collection for compatibility
      final String uid = user?.uid ?? 'driver_demo';
      await FirebaseFirestore.instance
          .collection('driver_locations')
          .doc(uid)
          .set({
        'driverId': uid,
        'driverName': driverName,
        'latitude': initialPosition.latitude,
        'longitude': initialPosition.longitude,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      setState(() {
        isTripActive = true;
        _activeBusNumber = busNumber;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Trip started! Live GPS sharing ON'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (error) {
      debugPrint('Unable to start live GPS sharing: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to start trip: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isStartingTrip = false);
    }
  }

  Future<void> _endTrip() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    try {
      if (_activeRideRef != null) {
        await _activeRideRef!.update({
          'liveLocation.isActive': false,
          'liveLocation.updatedAt': FieldValue.serverTimestamp(),
          'tripEndedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('Error updating trip ended status: $e');
    }

    setState(() {
      isTripActive = false;
      _activeRideRef = null;
    });

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Trip ended! Stopped GPS sharing'),
        backgroundColor: AppColors.danger,
      ),
    );
  }

  Future<void> _updateBookingStatus(
    String bookingId,
    String rideId,
    String newStatus,
    String currentStatus,
  ) async {
    final messenger = ScaffoldMessenger.of(context);

    try {
      final bookingRef = FirebaseFirestore.instance.collection('bookings').doc(bookingId);
      final rideRef = rideId.isNotEmpty
          ? FirebaseFirestore.instance.collection('rides').doc(rideId)
          : null;

      if (newStatus == 'Accepted') {
        if (rideRef != null) {
          final rideDoc = await rideRef.get();
          if (rideDoc.exists && rideDoc.data() != null) {
            final seats = rideDoc.data()!['availableSeats'] ?? 0;
            if (seats <= 0 && currentStatus != 'Accepted') {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Cannot accept booking: No seats available on this ride.'),
                  backgroundColor: AppColors.danger,
                ),
              );
              return;
            }
          }
        }

        await bookingRef.update({
          'bookingStatus': 'Accepted',
          'updatedAt': FieldValue.serverTimestamp(),
        });

        messenger.showSnackBar(
          const SnackBar(
            content: Text('Student booking request ACCEPTED!'),
            backgroundColor: AppColors.success,
          ),
        );
      } else if (newStatus == 'Rejected') {
        if (currentStatus == 'Accepted' && rideRef != null) {
          final rideDoc = await rideRef.get();
          if (rideDoc.exists && rideDoc.data() != null) {
            final seats = rideDoc.data()!['availableSeats'] ?? 0;
            await rideRef.update({'availableSeats': seats + 1});
          }
        }

        await bookingRef.update({
          'bookingStatus': 'Rejected',
          'updatedAt': FieldValue.serverTimestamp(),
        });

        messenger.showSnackBar(
          const SnackBar(
            content: Text('Student booking request REJECTED.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error updating status: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  void _showCreateRideDialog() {
    final startCtrl = TextEditingController(text: 'Farmgate');
    final destCtrl = TextEditingController(text: 'Main Campus');
    final dateCtrl = TextEditingController(
        text: DateTime.now().toString().split(' ').first);
    final timeCtrl = TextEditingController(text: '08:30 AM');
    final seatsCtrl = TextEditingController(text: '40');
    final fareCtrl = TextEditingController(text: '25');
    final busCtrl = TextEditingController(text: 'Bus 03');

    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) {
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Container(
              width: 480,
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Create New Ride',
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

                      // Starting Location
                      TextFormField(
                        controller: startCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Starting Location',
                          prefixIcon: Icon(Icons.location_on_outlined,
                              color: AppColors.primary),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter starting location'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // Destination
                      TextFormField(
                        controller: destCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Destination',
                          prefixIcon: Icon(Icons.flag_outlined,
                              color: AppColors.success),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter destination'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // Date & Time Row
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: dateCtrl,
                              readOnly: true,
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: DateTime.now(),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 30)),
                                );
                                if (picked != null) {
                                  setModalState(() {
                                    dateCtrl.text =
                                        picked.toString().split(' ').first;
                                  });
                                }
                              },
                              decoration: const InputDecoration(
                                labelText: 'Travel Date',
                                prefixIcon: Icon(Icons.calendar_today_outlined,
                                    color: AppColors.textMuted),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: timeCtrl,
                              readOnly: true,
                              onTap: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay.now(),
                                );
                                if (picked != null) {
                                  setModalState(() {
                                    timeCtrl.text = picked.format(context);
                                  });
                                }
                              },
                              decoration: const InputDecoration(
                                labelText: 'Departure Time',
                                prefixIcon: Icon(Icons.access_time_outlined,
                                    color: AppColors.textMuted),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Seats & Fare Row
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: seatsCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Available Seats',
                                prefixIcon: Icon(Icons.airline_seat_recline_normal,
                                    color: AppColors.textMuted),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Enter seats'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: fareCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Fare (৳)',
                                prefixIcon: Icon(Icons.attach_money,
                                    color: AppColors.textMuted),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Enter fare'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Bus Number
                      TextFormField(
                        controller: busCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Bus Number / Identifier',
                          prefixIcon: Icon(Icons.directions_bus,
                              color: AppColors.textMuted),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter bus number'
                            : null,
                      ),

                      const SizedBox(height: 24),

                      // Submit Button
                      ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                if (!formKey.currentState!.validate()) return;

                                setModalState(() => isSaving = true);

                                final messenger = ScaffoldMessenger.of(context);
                                final nav = Navigator.of(dialogContext);

                                try {
                                  final User? user =
                                      FirebaseAuth.instance.currentUser;
                                  final String uid = user?.uid ?? 'driver_demo';

                                  await FirebaseFirestore.instance
                                      .collection('rides')
                                      .add({
                                    'driverId': uid,
                                    'driverName': driverName,
                                    'startLocation': startCtrl.text.trim(),
                                    'destination': destCtrl.text.trim(),
                                    'travelDate': dateCtrl.text.trim(),
                                    'departureTime': timeCtrl.text.trim(),
                                    'availableSeats':
                                        int.tryParse(seatsCtrl.text.trim()) ?? 40,
                                    'fare':
                                        double.tryParse(fareCtrl.text.trim()) ??
                                            25.0,
                                    'busNumber': busCtrl.text.trim(),
                                    'status': 'active',
                                    'createdAt': FieldValue.serverTimestamp(),
                                  });

                                  nav.pop();

                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Ride created & published successfully!'),
                                      backgroundColor: AppColors.success,
                                    ),
                                  );
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text('Error creating ride: $e'),
                                      backgroundColor: AppColors.danger,
                                    ),
                                  );
                                }
                              },
                        child: isSaving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Publish Ride'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? driverUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Driver Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Driver Profile Header Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.primaryLight,
                    child: Icon(Icons.person, color: AppColors.primary, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driverName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Bus Driver',
                          style: TextStyle(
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
                      color: AppColors.successLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      children: [
                        CircleAvatar(
                            radius: 4, backgroundColor: AppColors.success),
                        SizedBox(width: 4),
                        Text(
                          'Online',
                          style: TextStyle(
                            fontSize: 12,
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

            // Create Ride Primary Action Button
            ElevatedButton.icon(
              onPressed: _showCreateRideDialog,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
              label: const Text('Create & Publish New Ride'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(double.infinity, 52),
              ),
            ),

            const SizedBox(height: 24),

            // STUDENT BOOKING REQUESTS MANAGEMENT SECTION
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                Text(
                  'Student Booking Requests',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Live Requests',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Filter Tabs: Pending, Accepted, Rejected
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  _buildTabButton('Pending'),
                  _buildTabButton('Accepted'),
                  _buildTabButton('Rejected'),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Booking Requests StreamBuilder
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('bookings')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return _buildEmptyBookingCard('No student booking requests found.');
                }

                final allDocs = List<QueryDocumentSnapshot>.from(snapshot.data!.docs);

                // Sort docs in client-side memory
                allDocs.sort((a, b) {
                  final aData = a.data() as Map<String, dynamic>;
                  final bData = b.data() as Map<String, dynamic>;
                  final Timestamp? aTime = aData['createdAt'] as Timestamp?;
                  final Timestamp? bTime = bData['createdAt'] as Timestamp?;
                  if (aTime == null && bTime == null) return 0;
                  if (aTime == null) return 1;
                  if (bTime == null) return -1;
                  return bTime.compareTo(aTime);
                });

                // Filter by driver identity AND selected tab status
                final filteredDocs = allDocs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final status = data['bookingStatus'] ?? 'Pending';
                  final bDriverId = (data['driverId'] ?? '').toString();
                  final bDriverName = (data['driverName'] ?? '').toString();

                  final isMyBooking = (driverUid == null || driverUid.isEmpty) ||
                      (bDriverId == driverUid) ||
                      (bDriverName.toLowerCase() == driverName.toLowerCase()) ||
                      (bDriverId == 'driver_demo');

                  return isMyBooking && status == bookingTabFilter;
                }).toList();

                if (filteredDocs.isEmpty) {
                  return _buildEmptyBookingCard('No $bookingTabFilter booking requests.');
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredDocs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final bookingDoc = filteredDocs[index];
                    final data = bookingDoc.data() as Map<String, dynamic>;

                    final bookingId = bookingDoc.id;
                    final rideId = data['rideId'] ?? '';
                    final studentName = data['studentName'] ?? 'Student User';
                    final studentEmail = data['studentEmail'] ?? '';
                    final busNumber = data['busNumber'] ?? 'Bus';
                    final startLocation = data['startLocation'] ?? 'Origin';
                    final destination = data['destination'] ?? 'Destination';
                    final travelDate = data['travelDate'] ?? 'Today';
                    final departureTime = data['departureTime'] ?? '';
                    final fare = data['fare'] ?? 0;
                    final currentStatus = data['bookingStatus'] ?? 'Pending';

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                radius: 20,
                                backgroundColor: AppColors.primaryLight,
                                child: Icon(Icons.person, color: AppColors.primary, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      studentName,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    if (studentEmail.isNotEmpty)
                                      Text(
                                        studentEmail,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              _buildStatusTag(currentStatus),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$busNumber • $startLocation → $destination',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Date: $travelDate at $departureTime | Fare: ৳$fare',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Approval Action Buttons (Accept / Reject)
                          if (currentStatus == 'Pending') ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _updateBookingStatus(
                                      bookingId,
                                      rideId,
                                      'Rejected',
                                      currentStatus,
                                    ),
                                    icon: const Icon(Icons.close_rounded,
                                        size: 18, color: AppColors.danger),
                                    label: const Text(
                                      'Reject',
                                      style: TextStyle(
                                        color: AppColors.danger,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: AppColors.danger),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _updateBookingStatus(
                                      bookingId,
                                      rideId,
                                      'Accepted',
                                      currentStatus,
                                    ),
                                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                                    label: const Text('Accept'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 28),

            // Active Trip Card Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.directions_bus,
                      color: AppColors.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _activeBusNumber,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Route: Farmgate → University',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isStartingTrip
                            ? 'Getting phone GPS...'
                            : isTripActive
                                ? 'Live GPS sharing is active'
                                : 'Phone GPS is off',
                        style: TextStyle(
                          fontSize: 11,
                          color: isTripActive
                              ? AppColors.success
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: isTripActive || _isStartingTrip ? null : _startTrip,
              icon: _isStartingTrip
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.play_circle_fill_rounded, size: 22),
              label: const Text('Start Trip'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                minimumSize: const Size(double.infinity, 52),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: !isTripActive ? null : _endTrip,
              icon: const Icon(Icons.stop_circle_rounded, size: 22),
              label: const Text('End Trip'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: const Size(double.infinity, 52),
              ),
            ),

            const SizedBox(height: 28),

            // Published Rides List
            const Text(
              'My Published Rides',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),

            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('rides')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'No published rides yet. Click "Create & Publish New Ride" above to add one!',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  );
                }

                final docs = snapshot.data!.docs;
                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final start = data['startLocation'] ?? 'Origin';
                    final dest = data['destination'] ?? 'Destination';
                    final bus = data['busNumber'] ?? 'Bus';
                    final time = data['departureTime'] ?? '';
                    final date = data['travelDate'] ?? '';
                    final seats = data['availableSeats'] ?? 0;
                    final fare = data['fare'] ?? 0;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.directions_bus_rounded,
                              color: AppColors.primary, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$bus • $start → $dest',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$date at $time | Seats: $seats | ৳$fare',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.successLight,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Active',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 28),
            const Text(
              'Trip History',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            _buildTripHistoryTile('Today', '8:00 AM - 10:20 AM', 'Completed'),
            const SizedBox(height: 10),
            _buildTripHistoryTile('Yesterday', '7:45 AM - 9:15 AM', 'Completed'),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(String tabName) {
    final isSelected = bookingTabFilter == tabName;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            bookingTabFilter = tabName;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            tabName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyBookingCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
      ),
    );
  }

  Widget _buildStatusTag(String status) {
    Color bg = AppColors.warningLight;
    Color fg = AppColors.warning;

    if (status == 'Accepted') {
      bg = AppColors.successLight;
      fg = AppColors.success;
    } else if (status == 'Rejected') {
      bg = AppColors.dangerLight;
      fg = AppColors.danger;
    } else if (status == 'Cancelled') {
      bg = const Color(0xFFF1F5F9);
      fg = AppColors.textMuted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildTripHistoryTile(String date, String time, String status) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.history_toggle_off_rounded,
            color: AppColors.textMuted,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.successLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              status,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.success,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
