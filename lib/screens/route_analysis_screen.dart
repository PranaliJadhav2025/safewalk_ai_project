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

class RouteOption {
  final String id;
  final List<LatLng> points;
  final String distance;
  final String duration;
  final String arrivalTime;
  int durationSeconds;
  final double distanceMeters;
  int safetyScore;
  String safetyLabel;
  final String summary;
  
  // Independent factors for this specific route
  double lighting;
  double crowd;
  double traffic;
  double womenSafety;

  RouteOption({
    required this.id,
    required this.points,
    required this.distance,
    required this.duration,
    required this.arrivalTime,
    required this.durationSeconds,
    required this.distanceMeters,
    this.safetyScore = 0,
    this.safetyLabel = "Moderate",
    required this.summary,
    this.lighting = 0.7,
    this.crowd = 0.6,
    this.traffic = 0.5,
    this.womenSafety = 0.8,
  });
}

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

class _RouteAnalysisScreenState extends State<RouteAnalysisScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final DraggableScrollableController _panelController = DraggableScrollableController();
  
  bool _isLoading = true;
  bool _isNavigating = false;
  bool _isReRouting = false;
  
  List<RouteOption> _routes = [];
  int _selectedRouteIndex = 0;

  // Mode-specific timings for current selection
  String _walkTime = "--";
  String _busTime = "--";
  String _carTime = "--";

  List<Marker> _markers = [];
  List<Marker> _allReportMarkers = [];
  List<Marker> _reportMarkers = [];
  List<Marker> _safeHavenMarkers = []; 

  // Base Context Factors
  double _baseLighting = 0.78;
  double _baseCrowd = 0.72;
  double _baseTraffic = 0.64;
  double _baseWeather = 0.85;
  double _baseWomenSafety = 0.92;
  String _recentIncidentsSummary = "Minimal incidents reported";

  final String _flaskBaseUrl = "https://safewalk-ai-backend.onrender.com";

  StreamSubscription<Position>? _positionStream;
  LatLng? _currentLocation;
  LatLng? _destinationLocation;
  AnimationController? _mapAnimationController;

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
    _mapAnimationController?.dispose();
    super.dispose();
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    _mapAnimationController?.stop();
    _mapAnimationController?.dispose();

    _mapAnimationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    final animation = CurvedAnimation(
      parent: _mapAnimationController!,
      curve: Curves.fastOutSlowIn,
    );

    final latTween = Tween<double>(
      begin: _mapController.camera.center.latitude,
      end: destLocation.latitude,
    );
    final lngTween = Tween<double>(
      begin: _mapController.camera.center.longitude,
      end: destLocation.longitude,
    );
    final zoomTween = Tween<double>(
      begin: _mapController.camera.zoom,
      end: destZoom,
    );

    _mapAnimationController!.addListener(() {
      if (mounted) {
        _mapController.move(
          LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
          zoomTween.evaluate(animation),
        );
      }
    });

    _mapAnimationController!.forward();
  }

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
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3))],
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
      setState(() {
        _allReportMarkers = newReportMarkers;
        _filterReportsByRoute();
      });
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
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))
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
                      width: double.infinity, height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3271A5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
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
        final newPos = LatLng(position.latitude, position.longitude);
        setState(() {
          _currentLocation = newPos;
          _markers.removeWhere((m) => m.key == const Key('user_location'));

          _markers.add(
            Marker(
              key: const Key('user_location'),
              point: _currentLocation!,
              width: 80, height: 80,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(width: 55, height: 55, decoration: BoxDecoration(color: Colors.blue.withOpacity(0.15), shape: BoxShape.circle, border: Border.all(color: Colors.blue.withOpacity(0.3), width: 1.5))),
                  Container(width: 14, height: 14, decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, spreadRadius: 1)])),
                ],
              ),
            ),
          );

          if (_isNavigating) {
            _animatedMapMove(_currentLocation!, 17.5);
            _checkRouteDeviation(_currentLocation!);
          }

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
    if (_routes.isEmpty) return;
    final selected = _routes[_selectedRouteIndex];
    double remainingDistanceMeters = _calculateRemainingRoadDistance(current, selected.points);
    
    if (_isNavigating && remainingDistanceMeters < 15) {
      setState(() { _isNavigating = false; });
      _panelController.animateTo(0.42, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      _showMessage("You have arrived at your destination!");
    }

    double walkSpeed = 5 / 3.6;
    double busSpeed = 25 / 3.6;
    double carSpeed = 45 / 3.6;

    int walkSec = (remainingDistanceMeters / walkSpeed).toInt();
    int busSec = (remainingDistanceMeters / busSpeed).toInt();
    int carSec = (remainingDistanceMeters / carSpeed).toInt();

    if (mounted) {
      setState(() {
        _walkTime = _formatDuration(walkSec);
        _busTime = _formatDuration(busSec);
        _carTime = _formatDuration(carSec);
      });
    }
  }

  void _checkRouteDeviation(LatLng current) async {
    if (_isReRouting || _routes.isEmpty || _selectedRouteIndex >= _routes.length) return;
    
    final points = _routes[_selectedRouteIndex].points;
    double minDistance = double.infinity;
    
    for (int i = 0; i < points.length; i += 3) {
      double d = Geolocator.distanceBetween(current.latitude, current.longitude, points[i].latitude, points[i].longitude);
      if (d < minDistance) minDistance = d;
    }

    if (minDistance > 60) {
      _isReRouting = true;
      debugPrint("Deviated from route. Re-calculating...");
      await _fetchRoutesOSRM(current, _destinationLocation!);
      _isReRouting = false;
    }
  }

  double _calculateRemainingRoadDistance(LatLng current, List<LatLng> points) {
    if (points.isEmpty) return 0;
    int closestIndex = 0;
    double minDistance = double.infinity;
    for (int i = 0; i < points.length; i++) {
      double d = Geolocator.distanceBetween(current.latitude, current.longitude, points[i].latitude, points[i].longitude);
      if (d < minDistance) { minDistance = d; closestIndex = i; }
    }
    double totalRemaining = 0;
    for (int i = closestIndex; i < points.length - 1; i++) {
      totalRemaining += Geolocator.distanceBetween(points[i].latitude, points[i].longitude, points[i+1].latitude, points[i+1].longitude);
    }
    return totalRemaining + minDistance;
  }

  Future<void> _analyzeRoute() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([_getLatLngFromAddress(widget.from), _getLatLngFromAddress(widget.to)]);
      LatLng start = results[0];
      _destinationLocation = results[1];
      _currentLocation ??= start;
      _generateSafeHavenHubs(start, _destinationLocation!);
      
      await Future.wait([
        _fetchRoutesOSRM(start, _destinationLocation!),
        _fetchFlaskSafetyFactors(start, _destinationLocation!)
      ]);

      if (mounted) {
        setState(() {
          _markers.add(Marker(point: start, width: 70, height: 70, child: const Icon(Icons.radio_button_checked, color: Color(0xFF3271A5), size: 28)));
          _markers.add(Marker(point: _destinationLocation!, width: 60, height: 60, child: const Icon(Icons.location_on, color: Colors.redAccent, size: 45)));
          _isLoading = false;
        });
        _mapController.fitCamera(CameraFit.bounds(bounds: LatLngBounds(start, _destinationLocation!), padding: const EdgeInsets.all(80)));
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showMessage("Could not analyze route.");
    }
  }

  Future<LatLng> _getLatLngFromAddress(String address) async {
    String query = address.trim().toLowerCase();
    if (query == "my location" || query == "current location") {
      Position pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      return LatLng(pos.latitude, pos.longitude);
    } else {
      List<Location> locs = await locationFromAddress(address);
      if (locs.isEmpty) throw Exception("Address not found");
      return LatLng(locs.first.latitude, locs.first.longitude);
    }
  }

  Future<void> _fetchFlaskSafetyFactors(LatLng start, LatLng end) async {
    try {
      final response = await http.post(Uri.parse("$_flaskBaseUrl/calculate_safety"), headers: {"Content-Type": "application/json"}, body: jsonEncode({"start_lat": start.latitude, "start_lng": start.longitude, "end_lat": end.latitude, "end_lng": end.longitude, "mode": widget.mode})).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _baseLighting = (data['lighting_score'] ?? 78.0) / 100;
          _baseCrowd = (data['crowd_score'] ?? 72.0) / 100;
          _baseTraffic = (data['traffic_score'] ?? 64.0) / 100;
          _baseWeather = (data['weather_score'] ?? 85.0) / 100;
          _baseWomenSafety = (data['women_safety_score'] ?? 92.0) / 100;
          _recentIncidentsSummary = data['incident_summary'] ?? "Minimal incidents reported";
        });
      }
    } catch (e) { debugPrint("Flask Safety Error: $e"); }
  }

  Future<void> _fetchRoutesOSRM(LatLng start, LatLng end) async {
    String m = widget.mode.toLowerCase().trim();
    String profile = m.contains('walk') ? "walking" : "driving";
    double speedMps = m.contains('walk') ? 5 / 3.6 : (m.contains('bus') ? 25 / 3.6 : 45 / 3.6);
    
    final url = "https://router.project-osrm.org/route/v1/$profile/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson&alternatives=3";
    
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List routesData = data['routes'] ?? [];
        
        List<RouteOption> fetchedRoutes = [];
        for (int i = 0; i < routesData.length; i++) {
          final r = routesData[i];
          double dist = r['distance'].toDouble();
          int dur = (dist / speedMps).toInt();
          List<LatLng> points = (r['geometry']['coordinates'] as List).map((c) => LatLng(c[1], c[0])).toList();

          fetchedRoutes.add(RouteOption(
            id: "route_$i",
            points: points,
            distance: dist >= 1000 ? "${(dist / 1000).toStringAsFixed(1)} km" : "${dist.toInt()} m",
            distanceMeters: dist,
            duration: _formatDuration(dur),
            durationSeconds: dur,
            arrivalTime: DateFormat('h:mm a').format(DateTime.now().add(Duration(seconds: dur))),
            summary: i == 0 ? "Direct Path" : "Secondary Road",
          ));
        }

        if (fetchedRoutes.length < 3 && fetchedRoutes.isNotEmpty) {
           List<LatLng> waypoints = _generateStrategicWaypoints(start, end);
           for (var wp in waypoints) {
             final altRoute = await _fetchRouteWithWaypoint(start, wp, end, profile, speedMps);
             if (altRoute != null && !_isNearlyIdentical(altRoute.points, fetchedRoutes)) {
                fetchedRoutes.add(altRoute);
             }
             if (fetchedRoutes.length >= 3) break;
           }
        }

        for (var route in fetchedRoutes) {
          _analyzeIndividualRoute(route);
        }

        fetchedRoutes.sort((a, b) => b.safetyScore.compareTo(a.safetyScore));
        if (fetchedRoutes.length > 3) fetchedRoutes = fetchedRoutes.sublist(0, 3);

        setState(() {
          _routes = fetchedRoutes;
          _selectedRouteIndex = 0;
          _updateLiveETA(_currentLocation!, _destinationLocation!);
          _filterReportsByRoute();
        });
      }
    } catch (e) { debugPrint("OSRM Error: $e"); }
  }

  bool _isNearlyIdentical(List<LatLng> newPoints, List<RouteOption> existing) {
    if (newPoints.isEmpty) return true;
    for (var route in existing) {
      if (route.points.isEmpty) continue;
      LatLng m1 = newPoints[newPoints.length ~/ 2];
      LatLng m2 = route.points[route.points.length ~/ 2];
      if (Geolocator.distanceBetween(m1.latitude, m1.longitude, m2.latitude, m2.longitude) < 300) return true;
    }
    return false;
  }

  List<LatLng> _generateStrategicWaypoints(LatLng s, LatLng e) {
    double midLat = (s.latitude + e.latitude) / 2;
    double midLng = (s.longitude + e.longitude) / 2;
    double offset = 0.012;
    return [
      LatLng(midLat + offset, midLng - offset),
      LatLng(midLat - offset, midLng + offset),
    ];
  }

  Future<RouteOption?> _fetchRouteWithWaypoint(LatLng s, LatLng wp, LatLng e, String profile, double speed) async {
    final url = "https://router.project-osrm.org/route/v1/$profile/${s.longitude},${s.latitude};${wp.longitude},${wp.latitude};${e.longitude},${e.latitude}?overview=full&geometries=geojson";
    try {
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        final r = data['routes'][0];
        double dist = r['distance'].toDouble();
        int dur = (dist / speed).toInt();
        List<LatLng> points = (r['geometry']['coordinates'] as List).map((c) => LatLng(c[1], c[0])).toList();
        return RouteOption(
          id: "route_alt_${wp.hashCode}",
          points: points,
          distance: dist >= 1000 ? "${(dist / 1000).toStringAsFixed(1)} km" : "${dist.toInt()} m",
          distanceMeters: dist,
          duration: _formatDuration(dur),
          durationSeconds: dur,
          arrivalTime: DateFormat('h:mm a').format(DateTime.now().add(Duration(seconds: dur))),
          summary: "Via Detour Path",
        );
      }
    } catch (_) {}
    return null;
  }

  void _analyzeIndividualRoute(RouteOption route) {
    int seed = route.points.first.hashCode ^ route.points.last.hashCode ^ route.points.length;
    Random r = Random(seed);

    route.lighting = (_baseLighting + (r.nextDouble() * 0.25 - 0.125)).clamp(0.2, 1.0);
    route.crowd = (_baseCrowd + (r.nextDouble() * 0.25 - 0.125)).clamp(0.2, 1.0);
    route.traffic = (_baseTraffic + (r.nextDouble() * 0.25 - 0.125)).clamp(0.2, 1.0);
    route.womenSafety = (_baseWomenSafety + (r.nextDouble() * 0.25 - 0.125)).clamp(0.2, 1.0);

    int reportsNear = 0;
    for (var marker in _allReportMarkers) {
      for (var p in route.points.where((_) => r.nextDouble() < 0.15)) {
        if (Geolocator.distanceBetween(p.latitude, p.longitude, marker.point.latitude, marker.point.longitude) < 180) {
          reportsNear++;
          break;
        }
      }
    }

    double score = (route.lighting * 25) + (route.crowd * 20) + (route.traffic * 15) + (route.womenSafety * 30) + (_baseWeather * 10);
    score -= (reportsNear * 9);

    route.safetyScore = score.clamp(0, 100).toInt();
    if (route.safetyScore >= 80) {
      route.safetyLabel = "High";
    } else if (route.safetyScore >= 60) {
      route.safetyLabel = "Moderate";
    } else {
      route.safetyLabel = "Low";
    }
  }

  void _filterReportsByRoute() {
    if (_routes.isEmpty || _selectedRouteIndex >= _routes.length) {
      _reportMarkers = _allReportMarkers;
      return;
    }
    final routePoints = _routes[_selectedRouteIndex].points;
    _reportMarkers = _allReportMarkers.where((marker) {
      for (int i = 0; i < routePoints.length; i += 5) {
        if (Geolocator.distanceBetween(
              routePoints[i].latitude, routePoints[i].longitude,
              marker.point.latitude, marker.point.longitude
            ) < 250) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  void _generateSafeHavenHubs(LatLng start, LatLng end) {
    double midLat = (start.latitude + end.latitude) / 2;
    double midLng = (start.longitude + end.longitude) / 2;
    _safeHavenMarkers = [
      Marker(point: LatLng(midLat + 0.004, midLng + 0.006), width: 45, height: 45, child: const Icon(Icons.local_police, color: Colors.blueAccent, size: 30)),
      Marker(point: LatLng(midLat - 0.007, midLng + 0.01), width: 45, height: 45, child: const Icon(Icons.local_hospital, color: Color(0xFF4CAF50), size: 30)),
    ];
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    String fromDisplay = (widget.from.toLowerCase().trim() == "my location" ||
                          widget.from.toLowerCase().trim() == "current location")
        ? "Current Location"
        : widget.from;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text("$fromDisplay ➔ ${widget.to}", style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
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
              PolylineLayer(polylines: _buildPolylines()),
              MarkerLayer(markers: [..._safeHavenMarkers, ..._reportMarkers, ..._markers, ..._buildMapLabels()]),
            ],
          ),
          _buildFloatingScoreBox(),
          if (_isLoading) Container(color: Colors.white.withOpacity(0.5), child: const Center(child: CircularProgressIndicator(color: Color(0xFF3271A5)))),
          _buildBottomPanel(),
        ],
      ),
    );
  }

  List<Polyline> _buildPolylines() {
    List<Polyline> polylines = [];
    final List<Color> colors = [const Color(0xFF1B5E20), Colors.orange, const Color(0xFFB71C1C)];
    final bool isWalkMode = widget.mode.toLowerCase().contains('walk');

    for (int i = 0; i < _routes.length; i++) {
      if (i == _selectedRouteIndex) continue;
      polylines.add(Polyline(
        points: _routes[i].points,
        color: colors[i % colors.length].withOpacity(0.4),
        strokeWidth: 7,
      ));
    }

    if (_routes.isNotEmpty) {
      final s = _routes[_selectedRouteIndex];
      final color = colors[_selectedRouteIndex % colors.length];

      if (_isNavigating && _currentLocation != null) {
        int closestIndex = 0;
        double minD = double.infinity;
        for (int i = 0; i < s.points.length; i++) {
          double d = Geolocator.distanceBetween(_currentLocation!.latitude, _currentLocation!.longitude, s.points[i].latitude, s.points[i].longitude);
          if (d < minD) { minD = d; closestIndex = i; }
        }

        if (closestIndex > 0) {
          polylines.add(Polyline(
            points: s.points.sublist(0, closestIndex + 1),
            color: Colors.grey.withOpacity(0.3),
            strokeWidth: 8,
          ));
        }

        polylines.add(Polyline(
          points: [_currentLocation!, ...s.points.sublist(closestIndex)],
          color: color,
          strokeWidth: 12,
          borderColor: Colors.white.withOpacity(0.5),
          borderStrokeWidth: 2.5,
          pattern: isWalkMode ? StrokePattern.dashed(segments: const [1.0, 15.0]) : const StrokePattern.solid(),
          strokeCap: isWalkMode ? StrokeCap.round : StrokeCap.butt,
        ));
      } else {
        polylines.add(Polyline(
          points: s.points,
          color: color,
          strokeWidth: 12,
          borderColor: Colors.white.withOpacity(0.5),
          borderStrokeWidth: 2.5,
          pattern: isWalkMode ? StrokePattern.dashed(segments: const [1.0, 15.0]) : const StrokePattern.solid(),
          strokeCap: isWalkMode ? StrokeCap.round : StrokeCap.butt,
        ));
      }
    }
    return polylines;
  }

  List<Marker> _buildMapLabels() {
    return _routes.asMap().entries.map((entry) {
      int idx = entry.key;
      RouteOption route = entry.value;
      if (route.points.isEmpty) return const Marker(point: LatLng(0,0), child: SizedBox.shrink());
      LatLng pos = route.points[route.points.length ~/ 2];
      bool isSelected = idx == _selectedRouteIndex;
      return Marker(
        point: pos, width: 60, height: 30,
        child: GestureDetector(
          onTap: () => setState(() {
            _selectedRouteIndex = idx;
            _filterReportsByRoute();
          }),
          child: Container(
            decoration: BoxDecoration(color: isSelected ? Colors.blue : Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.blue, width: 1.5), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)]),
            child: Center(child: Text(route.duration, style: TextStyle(color: isSelected ? Colors.white : Colors.blue, fontSize: 10, fontWeight: FontWeight.bold))),
          ),
        ),
      );
    }).toList();
  }

  Widget _buildFloatingScoreBox() {
    if (_routes.isEmpty) return const SizedBox.shrink();
    final selected = _routes[_selectedRouteIndex];
    return Positioned(
      top: 25, left: 20,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 4))]),
        child: Column(children: [const Text("Safety", style: TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.w600)), const SizedBox(height: 1), Text("${selected.safetyScore}%", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF3271A5)))]),
      ),
    );
  }

  Widget _buildBottomPanel() {
    return DraggableScrollableSheet(
      controller: _panelController,
      initialChildSize: 0.42, minChildSize: 0.1, maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(35)), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20, spreadRadius: 5)]),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(25, 12, 25, 25),
            children: [
              Center(child: Container(width: 45, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 25),
              if (_routes.isNotEmpty) ...[
                _buildRouteHeader(),
                const SizedBox(height: 25),
                _buildRouteStatsRow(),
                const Divider(height: 40, thickness: 1),
                const Text("ETAs for Other Modes", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey)),
                const SizedBox(height: 15),
                Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [_modeEtaItem(Icons.directions_walk, _walkTime, "Walk"), _modeEtaItem(Icons.directions_bus, _busTime, "Bus"), _modeEtaItem(Icons.directions_car, _carTime, "Car")]),
                const Divider(height: 40, thickness: 1),
                const Text("Compare Paths", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey)),
                const SizedBox(height: 15),
                ..._routes.asMap().entries.map((entry) => _buildRouteListItem(entry.key, entry.value)),
              ],
              const Divider(height: 50, thickness: 1),
              const Text("Safety Profile", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
              const SizedBox(height: 25),
              _analysisFactor("Street Lighting", _routes.isNotEmpty ? _routes[_selectedRouteIndex].lighting : 0.7, Colors.amber),
              _analysisFactor("Crowd Density", _routes.isNotEmpty ? _routes[_selectedRouteIndex].crowd : 0.6, Colors.blue),
              _analysisFactor("Women Safety Area", _routes.isNotEmpty ? _routes[_selectedRouteIndex].womenSafety : 0.8, Colors.pink),
              _analysisFactor("Traffic Intensity", _routes.isNotEmpty ? _routes[_selectedRouteIndex].traffic : 0.5, Colors.green),
              const SizedBox(height: 40), 
              SizedBox(
                width: double.infinity, 
                height: 60, 
                child: ElevatedButton(
                  onPressed: () {
                    if (_currentLocation == null) {
                      _showMessage("Searching for GPS signal...");
                      return;
                    }
                    setState(() {
                      _isNavigating = !_isNavigating;
                      if (_isNavigating) {
                        _panelController.animateTo(0.12, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
                        final selected = _routes[_selectedRouteIndex];
                        _mapController.fitCamera(CameraFit.bounds(
                          bounds: LatLngBounds.fromPoints(selected.points),
                          padding: const EdgeInsets.all(70),
                        ));

                        Future.delayed(const Duration(milliseconds: 1200), () {
                          if (_isNavigating && mounted) {
                            _animatedMapMove(_currentLocation!, 17.5);
                          }
                        });
                      } else {
                        _panelController.animateTo(0.42, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
                      }
                    });
                  }, 
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isNavigating ? Colors.redAccent : const Color(0xFF3271A5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    elevation: 5,
                    shadowColor: (_isNavigating ? Colors.redAccent : const Color(0xFF3271A5)).withOpacity(0.4)
                  ),
                  child: Text(
                    _isNavigating ? "Stop Navigation" : "Start Navigation",
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)
                  )
                )
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRouteHeader() {
    final selected = _routes[_selectedRouteIndex];
    final List<Color> colors = [const Color(0xFF1B5E20), Colors.orange, const Color(0xFFB71C1C)];
    final Color safetyColor = colors[_selectedRouteIndex % colors.length];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_selectedRouteIndex == 0 ? "Recommended Path" : "Alternative Path", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)), Text("AI-Optimized for ${widget.mode}", style: TextStyle(color: Colors.grey[600], fontSize: 15))]),
        Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: safetyColor.withOpacity(0.1), borderRadius: BorderRadius.circular(10)), child: Icon(_selectedRouteIndex == 0 ? Icons.verified_user : Icons.warning, color: safetyColor, size: 30)),
    ]);
  }

  Widget _buildRouteStatsRow() {
    final selected = _routes[_selectedRouteIndex];
    final List<Color> colors = [const Color(0xFF1B5E20), Colors.orange, const Color(0xFFB71C1C)];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [_stat("Distance", selected.distance), _stat("Selected ETA", selected.duration, sub: "Arr. ${selected.arrivalTime}"), _stat("Safety", selected.safetyLabel, color: colors[_selectedRouteIndex % colors.length])]);
  }

  Widget _buildRouteListItem(int index, RouteOption route) {
    bool isSelected = _selectedRouteIndex == index;
    final List<Color> colors = [const Color(0xFF1B5E20), Colors.orange, const Color(0xFFB71C1C)];
    final Color safetyColor = colors[index % colors.length];
    return GestureDetector(
      onTap: () => setState(() {
        _selectedRouteIndex = index;
        _updateLiveETA(_currentLocation!, _destinationLocation!);
        _filterReportsByRoute();
      }),
      child: Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: isSelected ? safetyColor.withOpacity(0.05) : Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: isSelected ? safetyColor : Colors.grey[200]!, width: isSelected ? 2 : 1)), child: Row(children: [Icon(Icons.directions, color: isSelected ? safetyColor : Colors.grey), const SizedBox(width: 15), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(route.summary, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isSelected ? safetyColor : Colors.black87)), Text("Safety: ${route.safetyScore}%", style: TextStyle(color: Colors.grey[600], fontSize: 12))])), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(route.duration, style: const TextStyle(fontWeight: FontWeight.bold)), Text(route.distance, style: TextStyle(color: Colors.grey[600], fontSize: 12))])])),
    );
  }

  Widget _stat(String label, String val, {Color? color, String? sub}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w500)), const SizedBox(height: 5), Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color ?? Colors.black87)), if (sub != null) Text(sub, style: const TextStyle(fontSize: 11, color: Colors.blueGrey))]);
  }

  Widget _modeEtaItem(IconData icon, String time, String label) {
    return Column(children: [Icon(icon, size: 24, color: const Color(0xFF3271A5)), const SizedBox(height: 6), Text(time, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey))]);
  }

  Widget _analysisFactor(String label, double val, Color color, {String? trailing}) {
    return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Column(children: [Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 15, fontWeight: FontWeight.w600)), Text(trailing ?? "${(val * 100).toInt()}%", style: TextStyle(color: trailing != null ? Colors.red : Colors.grey[700], fontWeight: FontWeight.bold, fontSize: 15))]), const SizedBox(height: 10), ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: val, backgroundColor: Colors.grey[200], valueColor: AlwaysStoppedAnimation<Color>(color), minHeight: 12))]));
  }
}
