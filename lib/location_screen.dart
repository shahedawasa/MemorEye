import 'package:flutter/material.dart';

import 'caregiver_session.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key});

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);

  double? _latitude;
  double? _longitude;
  String _locationSource = 'unknown';
  DateTime? _locationUpdatedAt;

  bool _isLoadingLocation = false;
  String? _locationError;
  bool get _hasLocation =>
      CaregiverSession.canViewLocation &&
      !_isLoadingLocation &&
      _locationError == null &&
      _latitude != null &&
      _longitude != null &&
      _locationUpdatedAt != null &&
      !_locationUpdatedAt!.isAfter(DateTime.now()) &&
      _locationSource == 'gps';
  Future<void> _loadLocation() async {
    if (!mounted) return;
    if (_isLoadingLocation) return;

    final patientId = CaregiverSession.patientId;
    final caregiverId = CaregiverSession.caregiverId;

    if (!CaregiverSession.canViewLocation ||
        patientId == null ||
        caregiverId == null) {
      setState(() {
        _latitude = null;
        _longitude = null;
        _locationSource = 'unknown';
        _locationUpdatedAt = null;
        _isLoadingLocation = false;
        _locationError = 'Access denied.';
      });
      return;
    }

    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
      _latitude = null;
      _longitude = null;
      _locationSource = 'unknown';
      _locationUpdatedAt = null;
    });

    try {
      final document = await FirebaseFirestore.instance
          .collection('patients')
          .doc(patientId)
          .collection('sharedData')
          .doc('location')
          .get(const GetOptions(source: Source.server));

      if (!mounted) return;

      if (CaregiverSession.patientId != patientId ||
          CaregiverSession.caregiverId != caregiverId ||
          !CaregiverSession.canViewLocation) {
        setState(() {
          _isLoadingLocation = false;
          _locationError = 'Access denied.';
        });
        return;
      }

      final data = document.data();

      final latitude = data?['latitude'];
      final longitude = data?['longitude'];
      final source = data?['locationSource'];
      final updatedAt = data?['locationUpdatedAt'];

      final validCoordinates =
          latitude is num &&
          longitude is num &&
          latitude.isFinite &&
          longitude.isFinite &&
          latitude >= -90 &&
          latitude <= 90 &&
          longitude >= -180 &&
          longitude <= 180;

      setState(() {
        _latitude = validCoordinates ? latitude.toDouble() : null;

        _longitude = validCoordinates ? longitude.toDouble() : null;

        _locationSource = source is String ? source : 'unknown';

        _locationUpdatedAt = updatedAt is Timestamp ? updatedAt.toDate() : null;

        _isLoadingLocation = false;
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoadingLocation = false;
        _locationError = e.code == 'permission-denied'
            ? 'Access denied.'
            : 'Unable to load location.';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoadingLocation = false;
        _locationError = 'Unable to load location.';
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadLocation();
  }

  @override
  Widget build(BuildContext context) {
    if (!CaregiverSession.canViewLocation) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: purple),
                  SizedBox(height: 16),
                  Text(
                    'Access denied',
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'You do not have permission to view patient location.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: subtitle),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  // Back button
                  if (ModalRoute.of(context)?.canPop == true)
                    IconButton(
                      onPressed: () {
                        Navigator.maybePop(context);
                      },
                      icon: const Icon(
                        Icons.arrow_back,
                        color: purple,
                        size: 28,
                      ),
                      tooltip: 'Back',
                    ),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${CaregiverSession.patientData?['fullName'] ?? 'Patient'}'s location",
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Location monitoring',
                          style: TextStyle(color: subtitle, fontSize: 15),
                        ),
                      ],
                    ),
                  ),

                  IconButton(
                    onPressed: _isLoadingLocation ? null : _loadLocation,
                    icon: _isLoadingLocation
                        ? const SizedBox(
                            width: 25,
                            height: 25,
                            child: CircularProgressIndicator(
                              color: purple,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Icon(Icons.sync, color: purple, size: 31),
                    tooltip: 'Refresh location',
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Map
              _mapCard(),

              const SizedBox(height: 25),

              // Location status
              Row(
                children: [
                  const Icon(Icons.circle, color: subtitle, size: 13),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _isLoadingLocation
                          ? 'Loading location...'
                          : _locationError != null
                          ? 'Location unavailable'
                          : _hasLocation
                          ? 'Last recorded location'
                          : 'No location data',
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              if (!_isLoadingLocation &&
                  _locationError == null &&
                  _hasLocation) ...[
                const SizedBox(height: 8),
                Text(
                  'Last updated: ${_locationUpdatedAt!.toLocal()}',
                  style: const TextStyle(color: subtitle, fontSize: 12),
                ),
              ],

              const SizedBox(height: 25),

              // Current address card
              _addressCard(),

              const SizedBox(height: 15),

              _safeZoneCard(),

              const SizedBox(height: 38),

              // History title
              const Text(
                'Location history',
                style: TextStyle(
                  color: darkPurple,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 15),

              // History card
              _historyCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mapCard() {
    return Container(
      height: 390,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFF0EDF7),
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(27),
      ),
      child: Center(
        child: _isLoadingLocation
            ? const CircularProgressIndicator(color: purple)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _locationError != null
                        ? Icons.error_outline
                        : _hasLocation
                        ? Icons.location_on_outlined
                        : Icons.location_off_outlined,
                    color: purple,
                    size: 60,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _locationError != null
                        ? _locationError!
                        : _hasLocation
                        ? 'Location recorded'
                        : 'Location unavailable',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _locationError != null
                        ? 'Please try refreshing.'
                        : _hasLocation
                        ? 'Latitude: ${_latitude!.toStringAsFixed(6)}\n'
                              'Longitude: ${_longitude!.toStringAsFixed(6)}'
                        : 'No verified GPS location is available yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: subtitle, fontSize: 14),
                  ),
                ],
              ),
      ),
    );
  }

  // Current address card
  Widget _addressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 65,
            decoration: BoxDecoration(
              color: lavender,
              borderRadius: BorderRadius.circular(19),
            ),
            child: const Icon(Icons.near_me_outlined, color: purple, size: 32),
          ),
          const SizedBox(width: 15),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CURRENT ADDRESS',
                  style: TextStyle(
                    color: subtitle,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Address unavailable',
                  style: TextStyle(
                    color: darkPurple,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Location address lookup is not available yet.',
                  style: TextStyle(color: subtitle, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _safeZoneCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 65,
            decoration: BoxDecoration(
              color: lavender,
              borderRadius: BorderRadius.circular(19),
            ),
            child: const Icon(Icons.shield_outlined, color: purple, size: 32),
          ),
          const SizedBox(width: 15),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAFE ZONE STATUS',
                  style: TextStyle(
                    color: subtitle,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Safety status unknown',
                  style: TextStyle(
                    color: darkPurple,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Safe zone monitoring is not available yet.',
                  style: TextStyle(color: subtitle, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Location history card
  Widget _historyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: const Column(
        children: [
          Icon(Icons.history, color: purple, size: 40),
          SizedBox(height: 12),
          Text(
            'Location history unavailable',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: darkPurple,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Location history tracking is not available yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: subtitle, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // Individual history item
}
