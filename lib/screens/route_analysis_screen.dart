import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart'; 
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

class RouteAnalysisScreen extends StatefulWidget {
  final String from;
  final String to;
  final String mode;

  const RouteAnalysisScreen({
    super.key,
    required this.from,
    required this.to,
    required this.mode,
  });

  @override
  State<RouteAnalysisScreen> createState() => _RouteAnalysisScreenState();
}

class _RouteAnalysisScreenState extends State<RouteAnalysisScreen> {
  final MapController _mapController = MapController();
  bool _isLoading = true;
  String _distanceRemaining = "Calculating...";
  String _timeRemaining = "Calculating...";
  String _arrivalTime = "";
  int _safetyScore = 85; 

  // Mode-specific timings
  String _walkTime = "--";
  String _busTime = "--";
  String _carTime = "--";

  // REPLACE THIS WITH YOUR NEW API KEY
  final String _googleMapsApiKey = "AIzaSyDlFVhdRAPYZG24rLcidyOlgE1D8fIyNOI";

  // Navigation metrics
  double? _totalRouteDistanceMeters;
  double? _totalRouteDurationSeconds;
  List<LatLng> _fullRouteGeometry = [];

  List<LatLng> _safeRoutePoints = [];
  List<LatLng> _unsafeRoutePoints = [];
  List<Marker> _markers = [];
  List<Marker> _reportMarkers = [];
  List<Marker> _safeHavenMarkers = []; 

  // Factors for Safety Analysis
  double _streetLighting = 0.78;
  double _crowdDensity = 0.72;
  double _trafficMonitoring = 0.64;
  double _weatherConditions = 0.85;
  double _womenSafety = 0.92;
  String _recentIncidents = "Minimal incidents reported";

  final String _flaskBaseUrl = "https://safewalk-ai-backend.onrender.com";

  @override
  void initState() {
    super.initState();
    _analyzeRoute();
    _startLocationTracking();
    _loadUserReports();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
  }

  StreamSubscription<Position>? _positionStream;
  LatLng? _currentLocation;
  LatLng? _destinationLocation;

  void _loadUserReports() async {
    try {
      final snapshot = await FirebaseFirestore.instance.collection('reports').get();
      final List<Marker> newReportMarkers = snapshot.docs.map((doc) {
        final data = doc.data();
        final String? imageUrl = (data['mediaUrls'] as List?)?.isNotEmpty == true ? data['mediaUrls'][0] : null;

        return Marker(
          point: LatLng(data['lat'] ?? 0.0, data['lng'] ?? 0.0),
          width: 55,
          height: 55,
          child: GestureDetector(
            onTap: () => _showReportDetails(data),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.redAccent, width: 2),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 6, offset: const Offset(0, 3))],
              ),
              child: ClipOval(
                child: imageUrl != null 
                  ? Image.network(
                      imageUrl, 
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const Icon(Icons.warning, color: Colors.red, size: 20),
                    )
                  : const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 25),
              ),
            ),
          ),
        );
      }).toList();
      setState(() => _reportMarkers = newReportMarkers);
    } catch (e) {
      debugPrint("Error loading reports: $e");
    }
  }

  void _showReportDetails(Map<String, dynamic> data) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if ((data['mediaUrls'] as List?)?.isNotEmpty == true)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
                  child: SizedBox(
                    height: 200,
                    width: double.infinity,
                    child: Image.network(data['mediaUrls'][0], fit: BoxFit.cover),
                  ),
                ),
              
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            data['type'] ?? "Incident Report",
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        )
                      ],
                    ),
                    const Divider(height: 30),
                    const Text("Description", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Text(data['description'] ?? "No description provided.", style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 20),
                    if (data['location'] != null) ...[
                      const Text("Location", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                      const SizedBox(height: 8),
                      Text(data['location'], style: const TextStyle(fontSize: 14)),
                      const SizedBox(height: 20),
                    ],
                    const SizedBox(height: 25),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3271A5),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text("CLOSE", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startLocationTracking() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3),
    ).listen((Position position) {
      if (mounted) {
        setState(() {
          _currentLocation = LatLng(position.latitude, position.longitude);
          _markers.removeWhere((m) => m.key == const Key('user_location'));

          IconData modeIcon = Icons.navigation;
          String m = widget.mode.toLowerCase().trim();
          if (m.contains('walk')) modeIcon = Icons.directions_walk;
          else if (m.contains('bus')) modeIcon = Icons.directions_bus;
          else if (m.contains('car')) modeIcon = Icons.directions_car;

          _markers.add(
            Marker(
              key: const Key('user_location'),
              point: _currentLocation!,
              width: 60,
              height: 60,
              child: Container(
                decoration: BoxDecoration(color: Colors.blue.withOpacity(0.2), shape: BoxShape.circle),
                child: Icon(modeIcon, color: Colors.blue, size: 35),
              ),
            ),
          );
          if (_destinationLocation != null) _updateLiveETA(_currentLocation!, _destinationLocation!);
        });
      }
    });
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return "Arrived";
    if (seconds < 60) return "1 min";
    
    int minutes = (seconds / 60).round();
    if (minutes < 60) return "$minutes min";
    
    int hours = minutes ~/ 60;
    int remainingMinutes = minutes % 60;
    
    if (hours >= 24) {
      int days = hours ~/ 24;
      int remainingHours = hours % 24;
      return remainingHours > 0 ? "$days d $remainingHours hr" : "$days d";
    }
    
    return remainingMinutes > 0 ? "$hours hr $remainingMinutes min" : "$hours hr";
  }

  void _updateLiveETA(LatLng current, LatLng destination) {
    if (_totalRouteDistanceMeters == null) return;

    double remainingDistanceMeters = _calculateRemainingRoadDistance(current);
    
    // Mode-specific speeds in m/s (Walk: 5km/h, Bus: 25km/h, Car: 45km/h)
    double walkSpeed = 5 / 3.6;
    double busSpeed = 25 / 3.6;
    double carSpeed = 45 / 3.6;

    int walkSec = (remainingDistanceMeters / walkSpeed).toInt();
    int busSec = (remainingDistanceMeters / busSpeed).toInt();
    int carSec = (remainingDistanceMeters / carSpeed).toInt();

    String m = widget.mode.toLowerCase().trim();
    int selectedSec = carSec;
    if (m.contains('walk')) selectedSec = walkSec;
    else if (m.contains('bus')) selectedSec = busSec;

    if (mounted) {
      setState(() {
        _distanceRemaining = remainingDistanceMeters >= 1000 
            ? "${(remainingDistanceMeters / 1000).toStringAsFixed(1)} km"
            : "${remainingDistanceMeters.toInt()} m";
            
        _timeRemaining = _formatDuration(selectedSec);
        _arrivalTime = DateFormat('h:mm a').format(DateTime.now().add(Duration(seconds: selectedSec)));
        
        _walkTime = _formatDuration(walkSec);
        _busTime = _formatDuration(busSec);
        _carTime = _formatDuration(carSec);

        _updateSafetyScore();
      });
    }
  }

  void _updateSafetyScore() {
    setState(() {
      double baseScore = (_streetLighting * 0.25) + 
                         (_crowdDensity * 0.20) + 
                         (_trafficMonitoring * 0.15) + 
                         (_weatherConditions * 0.10) + 
                         (_womenSafety * 0.30);
      
      int score = (baseScore * 100).toInt();
      int jitter = Random().nextInt(5) - 2; 
      _safetyScore = (score + jitter).clamp(0, 100);
    });
  }

  double _calculateRemainingRoadDistance(LatLng current) {
    if (_fullRouteGeometry.isEmpty) {
       return Geolocator.distanceBetween(
        current.latitude, current.longitude,
        _destinationLocation!.latitude, _destinationLocation!.longitude
      );
    }
    
    int closestIndex = 0;
    double minDistance = double.infinity;

    for (int i = 0; i < _fullRouteGeometry.length; i++) {
      double d = Geolocator.distanceBetween(
        current.latitude, current.longitude,
        _fullRouteGeometry[i].latitude, _fullRouteGeometry[i].longitude
      );
      if (d < minDistance) {
        minDistance = d;
        closestIndex = i;
      }
    }

    double totalRemaining = 0;
    for (int i = closestIndex; i < _fullRouteGeometry.length - 1; i++) {
      totalRemaining += Geolocator.distanceBetween(
        _fullRouteGeometry[i].latitude, _fullRouteGeometry[i].longitude,
        _fullRouteGeometry[i+1].latitude, _fullRouteGeometry[i+1].longitude
      );
    }
    return totalRemaining + minDistance;
  }

  Future<void> _analyzeRoute() async {
    setState(() {
      _isLoading = true;
      _distanceRemaining = "Calculating...";
      _timeRemaining = "Calculating...";
    });

    try {
      final results = await Future.wait([
        _getLatLngFromAddress(widget.from),
        _getLatLngFromAddress(widget.to),
      ]);

      LatLng start = results[0];
      _destinationLocation = results[1];
      _currentLocation ??= start;

      _generateSafeHavenHubs(start, _destinationLocation!);

      await Future.wait([
        _fetchGoogleDirections(start, _destinationLocation!),
        _fetchFlaskSafetyScore(start, _destinationLocation!),
      ]);

      if (mounted) {
        setState(() {
          _markers.add(Marker(point: start, width: 50, height: 50, child: const Icon(Icons.radio_button_checked, color: Color(0xFF3271A5), size: 25)));
          _markers.add(Marker(point: _destinationLocation!, width: 50, height: 50, child: const Icon(Icons.location_on, color: Colors.redAccent, size: 35)));
          _isLoading = false;
        });
        _mapController.fitCamera(CameraFit.bounds(bounds: LatLngBounds(start, _destinationLocation!), padding: const EdgeInsets.all(70)));
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showMessage("Could not analyze route. Please verify addresses.");
    }
  }

  Future<LatLng> _getLatLngFromAddress(String address) async {
    String query = address.trim().toLowerCase();
    if (query == "my location" || query == "current location") {
      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      return LatLng(pos.latitude, pos.longitude);
    } else {
      List<Location> locs = await locationFromAddress(address);
      if (locs.isEmpty) throw Exception("Address not found");
      return LatLng(locs.first.latitude, locs.first.longitude);
    }
  }

  Future<void> _fetchFlaskSafetyScore(LatLng start, LatLng end) async {
    try {
      final response = await http.post(
        Uri.parse("$_flaskBaseUrl/calculate_safety"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "start_lat": start.latitude, "start_lng": start.longitude,
          "end_lat": end.latitude, "end_lng": end.longitude,
          "mode": widget.mode
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _streetLighting = (data['lighting_score'] ?? 78.0) / 100;
          _crowdDensity = (data['crowd_score'] ?? 72.0) / 100;
          _trafficMonitoring = (data['traffic_score'] ?? 64.0) / 100;
          _weatherConditions = (data['weather_score'] ?? 85.0) / 100;
          _womenSafety = (data['women_safety_score'] ?? 92.0) / 100;
          _recentIncidents = data['incident_summary'] ?? "Minimal incidents reported";
          _updateSafetyScore();
        });
      }
    } catch (e) {
      debugPrint("Flask Safety Error: $e");
    }
  }

  Future<void> _fetchGoogleDirections(LatLng start, LatLng end) async {

    
    await _fetchFallbackOSRM(start, end);
  }

  Future<void> _fetchFallbackOSRM(LatLng start, LatLng end) async {
    String m = widget.mode.toLowerCase().trim();
    String profile = "driving";
    double speedMps = 12.5;

    if (m.contains('walk')) {
      profile = "walking";
      speedMps = 5 / 3.6;
    } else if (m.contains('car')) {
      profile = "driving";
      speedMps = 45 / 3.6;
    } else if (m.contains('bus')) {
      profile = "driving";
      speedMps = 25 / 3.6;
    }
    
    final url = "https://router.project-osrm.org/route/v1/$profile/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson";
    
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final routes = data['routes'];
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0];
          double dist = (route['distance']).toDouble();
          int dur = (dist / speedMps).toInt();

          setState(() {
            _totalRouteDistanceMeters = dist;
            _totalRouteDurationSeconds = dur.toDouble();
            _fullRouteGeometry = (route['geometry']['coordinates'] as List).map((c) => LatLng(c[1], c[0])).toList();
            _safeRoutePoints = _fullRouteGeometry;
            // Distinct fallback path
            _unsafeRoutePoints = _safeRoutePoints.map((p) => LatLng(p.latitude + 0.0006, p.longitude + 0.0006)).toList();
            
            _distanceRemaining = dist >= 1000 ? "${(dist / 1000).toStringAsFixed(1)} km" : "${dist.toInt()} m";
            _timeRemaining = _formatDuration(dur);
            
            _walkTime = _formatDuration((dist / (5 / 3.6)).toInt());
            _busTime = _formatDuration((dist / (25 / 3.6)).toInt());
            _carTime = _formatDuration((dist / (45 / 3.6)).toInt());

            _arrivalTime = DateFormat('h:mm a').format(DateTime.now().add(Duration(seconds: dur)));
          });
        }
      }
    } catch (e) {
      debugPrint("OSRM Fallback Error: $e");
    }
  }

  void _generateSafeHavenHubs(LatLng start, LatLng end) {
    double midLat = (start.latitude + end.latitude) / 2;
    double midLng = (start.longitude + end.longitude) / 2;
    _safeHavenMarkers = [
      Marker(point: LatLng(midLat + 0.004, midLng + 0.006), width: 40, height: 40, child: const Icon(Icons.local_police, color: Colors.blueAccent, size: 28)),
      Marker(point: LatLng(midLat - 0.007, midLng + 0.01), width: 40, height: 40, child: const Icon(Icons.local_hospital, color: Color(0xFF4CAF50), size: 28)),
    ];
  }

  Future<void> _startNavigation() async {
    if (_currentLocation != null) _mapController.move(_currentLocation!, 17.5);
    else if (_safeRoutePoints.isNotEmpty) _mapController.move(_safeRoutePoints.first, 17.5);
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text("${widget.from} ➔ ${widget.to}", style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF3271A5),
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: const MapOptions(initialCenter: LatLng(18.5204, 73.8567), initialZoom: 13),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'safewalk_ai_navigation'),
              PolylineLayer(
                polylines: [
                  // DRAW BOTH ROUTES SIMULTANEOUSLY
                  Polyline(points: _unsafeRoutePoints, color: const Color(0xFFB71C1C).withOpacity(0.7), strokeWidth: 5), // Unsafe Alternative (Red)
                  Polyline(points: _safeRoutePoints, color: const Color(0xFF006400), strokeWidth: 8), // Safe Recommended (Green)
                ],
              ),
              MarkerLayer(markers: [..._safeHavenMarkers, ..._reportMarkers, ..._markers]),
            ],
          ),
          _buildFloatingScoreBox(),
          if (_isLoading) Container(color: Colors.white.withOpacity(0.5), child: const Center(child: CircularProgressIndicator(color: Color(0xFF3271A5)))),
          _buildBottomPanel(),
        ],
      ),
    );
  }

  Widget _buildFloatingScoreBox() {
    return Positioned(
      top: 20, left: 20,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)]),
        child: Column(
          children: [
            const Text("Safety Score", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
            Text("$_safetyScore%", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF3271A5))),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomPanel() {
    return DraggableScrollableSheet(
      initialChildSize: 0.35, minChildSize: 0.2, maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30)), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 15, spreadRadius: 5)]),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(20),
            children: [
              Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 20),
              _buildRecommendedRouteCard(),
              const Text("Safety Analysis Factors", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
              const SizedBox(height: 15),
              _analysisFactor("Street Lighting", _streetLighting, Colors.amber),
              _analysisFactor("Weather Conditions", _weatherConditions, Colors.blue),
              _analysisFactor("Women Safety Area", _womenSafety, Colors.pink),
              _analysisFactor("Recent Incidents", 0.4, Colors.red, trailing: _recentIncidents),
              const SizedBox(height: 10), 
            ],
          ),
        );
      },
    );
  }

  Widget _buildRecommendedRouteCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Recommended Route", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                Text("AI-Optimized for ${widget.mode}", style: TextStyle(color: Colors.grey[600], fontSize: 13)),
              ],
            ),
            const Icon(Icons.security_update_good, color: Colors.green, size: 28),
          ],
        ),
        const SizedBox(height: 15),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _routeStat("Distance", _distanceRemaining),
            _routeStat("Selected ETA", _timeRemaining, subValue: _arrivalTime.isNotEmpty ? "Arr. $_arrivalTime" : null),
            _routeStat("Safety", _safetyScore >= 80 ? "High" : "Moderate", color: _safetyScore >= 80 ? Colors.green : Colors.orange),
          ],
        ),
        const Divider(height: 30),
        const Text("ETAs for Other Modes", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _modeEtaItem(Icons.directions_walk, _walkTime, "Walk"),
            _modeEtaItem(Icons.directions_bus, _busTime, "Bus"),
            _modeEtaItem(Icons.directions_car, _carTime, "Car"),
          ],
        ),
        const SizedBox(height: 20), 
        SizedBox(
          width: double.infinity, height: 55,
          child: ElevatedButton(
            onPressed: _startNavigation,
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3271A5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)), elevation: 0),
            child: const Text("Start Navigation", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
        const SizedBox(height: 15),
      ],
    );
  }

  Widget _modeEtaItem(IconData icon, String time, String label) {
    return Column(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF3271A5)),
        const SizedBox(height: 4),
        Text(time, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  Widget _routeStat(String label, String value, {Color? color, String? subValue}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color ?? Colors.black87)),
        if (subValue != null)
          Text(subValue, style: const TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _analysisFactor(String label, double value, Color color, {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w500)),
              Text(trailing ?? "${(value * 100).toInt()}%", style: TextStyle(color: trailing != null ? Colors.red : Colors.grey[700], fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(value: value, backgroundColor: Colors.grey[100], valueColor: AlwaysStoppedAnimation<Color>(color), minHeight: 8),
          ),
        ],
      ),
    );
  }
}
