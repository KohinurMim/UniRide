import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/constants/app_colors.dart';

class LiveTrackingScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onBusCardTap;
  final String? rideId;
  final Map<String, dynamic>? rideData;

  const LiveTrackingScreen({
    super.key,
    required this.onBack,
    required this.onBusCardTap,
    this.rideId,
    this.rideData,
  });

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  GoogleMapController? _mapController;

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Map<String, dynamic> _readRideData(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (widget.rideId != null && widget.rideId!.isNotEmpty) {
      for (final doc in snapshot.docs) {
        if (doc.id == widget.rideId) {
          return doc.data();
        }
      }
    }
    for (final doc in snapshot.docs) {
      if (_readLivePosition(doc.data()) != null) {
        return doc.data();
      }
    }
    if (snapshot.docs.isNotEmpty) {
      return snapshot.docs.first.data();
    }
    return Map<String, dynamic>.from(widget.rideData ?? {});
  }

  LatLng? _readLivePosition(Map<String, dynamic> rideData) {
    final liveLocation = rideData['liveLocation'];
    if (liveLocation is! Map) return null;
    if (liveLocation['isActive'] != true) return null;

    final latitude = liveLocation['latitude'];
    final longitude = liveLocation['longitude'];
    if (latitude is num && longitude is num) {
      return LatLng(latitude.toDouble(), longitude.toDouble());
    }
    return null;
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
        title: const Text('Live Tracking'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('rides')
            .where('status', isEqualTo: 'active')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _errorState('Unable to load live ride data.');
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          if (!snapshot.hasData) {
            return _errorState('No active bus is available.');
          }
          if (snapshot.data!.docs.isEmpty &&
              (widget.rideId == null || widget.rideId!.isEmpty) &&
              (widget.rideData == null || widget.rideData!.isEmpty)) {
            return _errorState('No active bus is available.');
          }

          final rideData = _readRideData(snapshot.data!);
          final position = _readLivePosition(rideData);
          final busNumber = rideData['busNumber']?.toString() ?? 'Bus 03';
          final destination =
              rideData['destination']?.toString() ?? 'University';
          final startLocation =
              rideData['startLocation']?.toString() ?? 'Farmgate';
          final occupancy =
              rideData['occupancy']?.toString() ?? 'Occupancy unavailable';

          if (position != null && _mapController != null) {
            _mapController!.animateCamera(CameraUpdate.newLatLng(position));
          }

          return Stack(
            children: [
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: position ?? const LatLng(23.8103, 90.4125),
                  zoom: 14,
                ),
                myLocationEnabled: false,
                myLocationButtonEnabled: false,
                markers: position == null
                    ? const <Marker>{}
                    : {
                        Marker(
                          markerId: const MarkerId('active_bus'),
                          position: position,
                          infoWindow: InfoWindow(
                            title: busNumber,
                            snippet: 'ETA: ${rideData['eta'] ?? 'Calculating'}',
                          ),
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueAzure,
                          ),
                        ),
                      },
                onMapCreated: (controller) {
                  _mapController = controller;
                  if (position != null) {
                    controller.animateCamera(
                      CameraUpdate.newLatLngZoom(position, 15),
                    );
                  }
                },
              ),
              if (position == null)
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.location_off_outlined,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Waiting for the driver to start live GPS',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 20,
                child: GestureDetector(
                  onTap: widget.onBusCardTap,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.directions_bus,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    busNumber,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'To $destination',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    occupancy,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: position == null
                                    ? AppColors.primaryLight
                                    : AppColors.successLight,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                position == null ? 'Not Active' : 'On Route',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: position == null
                                      ? AppColors.textSecondary
                                      : AppColors.success,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                startLocation,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            const Expanded(
                              child: Divider(
                                color: AppColors.primary,
                                thickness: 2,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                destination,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _errorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => setState(() {}),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
