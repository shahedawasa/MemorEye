import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';

class AddressPickerScreen extends StatefulWidget {
  const AddressPickerScreen({super.key});

  @override
  State<AddressPickerScreen> createState() => _AddressPickerScreenState();
}

class _AddressPickerScreenState extends State<AddressPickerScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const muted = Color(0xFF80758F);

  final MapController mapController = MapController();
  final Geocoding geocoding = Geocoding();

  LatLng? selectedLocation;
  String selectedAddress = '';
  bool isLoadingAddress = false;

  // Initial map position: Amman, Jordan
  static const LatLng initialPosition = LatLng(31.9539, 35.9106);

  Future<void> selectLocation(LatLng position) async {
    setState(() {
      selectedLocation = position;
      selectedAddress = '';
      isLoadingAddress = true;
    });

    try {
      final placemarks = await geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (!mounted) return;

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;

        final parts =
            [
                  place.street,
                  place.subLocality,
                  place.locality,
                  place.administrativeArea,
                  place.country,
                ]
                .whereType<String>()
                .map((part) => part.trim())
                .where((part) => part.isNotEmpty)
                .toList();

        setState(() {
          selectedAddress = parts.join(', ');
        });
      }
    } catch (e) {
      debugPrint('Geocoding error: $e');
    }

    if (!mounted) return;

    setState(() {
      isLoadingAddress = false;

      if (selectedAddress.isEmpty) {
        selectedAddress =
            '${position.latitude.toStringAsFixed(6)}, '
            '${position.longitude.toStringAsFixed(6)}';
      }
    });
  }

  void confirmLocation() {
    if (selectedLocation == null) return;

    Navigator.pop(context, {
      'address': selectedAddress,
      'latitude': selectedLocation!.latitude,
      'longitude': selectedLocation!.longitude,
    });
  }

  @override
  void dispose() {
    mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: darkPurple,
        elevation: 0,
        title: const Text(
          'Choose Home Address',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: initialPosition,
                initialZoom: 13,
                minZoom: 5,
                maxZoom: 18,
                onTap: (tapPosition, point) {
                  selectLocation(point);
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.memoreye',
                ),
                if (selectedLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: selectedLocation!,
                        width: 50,
                        height: 60,
                        child: const Icon(
                          Icons.location_on,
                          color: purple,
                          size: 45,
                        ),
                      ),
                    ],
                  ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Selected Address',
                  style: TextStyle(
                    color: darkPurple,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F6FC),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: const Color(0xFFE7E1F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_outlined, color: purple),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isLoadingAddress
                              ? 'Getting address...'
                              : selectedAddress.isEmpty
                              ? 'Tap on the map to select a location'
                              : selectedAddress,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                      if (isLoadingAddress)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: purple,
                          ),
                        ),
                    ],
                  ),
                ),

                if (selectedLocation != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Lat: ${selectedLocation!.latitude.toStringAsFixed(6)}'
                    '  |  Lng: ${selectedLocation!.longitude.toStringAsFixed(6)}',
                    style: const TextStyle(color: muted, fontSize: 10),
                  ),
                ],

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: selectedLocation == null || isLoadingAddress
                        ? null
                        : confirmLocation,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFE7E1F0),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Confirm Location',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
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
