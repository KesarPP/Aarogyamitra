import 'dart:math';
import 'package:geolocator/geolocator.dart';
import '../models/facility.dart';
import 'csv_loader_service.dart';
import 'knowledge_service.dart';

class FacilityService {
  late CsvLoaderService _csvService;

  /// Must be called after CsvLoaderService is initialized
  void setCsvService(CsvLoaderService csvService) {
    _csvService = csvService;
  }

  Future<Position?> getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }

    if (permission == LocationPermission.deniedForever) return null;

    // Try last known position for speed
    Position? lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown != null) {
      print('SUCCESS: Using Last Known Location ${lastKnown.latitude}, ${lastKnown.longitude}');
      return lastKnown;
    }

    print('Checking Current Location (might take time)...');
    Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 5),
      ),
    );
    print('SUCCESS: Current Location is ${position.latitude}, ${position.longitude}');
    return position;
  }

  /// Approximate center coordinates for Maharashtra districts
  static const Map<String, List<double>> _districtCenters = {
    "Mumbai": [19.0760, 72.8777],
    "Navi Mumbai": [19.0330, 73.0297],
    "Thane": [19.2183, 72.9781],
    "Pune": [18.5204, 73.8567],
    "Nashik": [19.9975, 73.7898],
    "Nagpur": [21.1458, 79.0882],
    "Ahmednagar": [19.0948, 74.7480],
    "Aurangabad": [19.8762, 75.3433],
    "Kolhapur": [16.7050, 74.2433],
    "Solapur": [17.6599, 75.9064],
    "Satara": [17.6805, 74.0183],
    "Raigad": [18.5158, 73.1822],
    "Ratnagiri": [16.9944, 73.3000],
    "Sindhudurg": [15.9967, 73.5294],
    "Sangli": [16.8544, 74.5644],
    "Nanded": [19.1383, 77.3210],
    "Latur": [18.3968, 76.5604],
    "Osmanabad": [18.1860, 76.0400],
    "Jalgaon": [21.0077, 75.5626],
    "Dhule": [20.9042, 74.7749],
    "Nandurbar": [21.3669, 74.2333],
    "Palghar": [19.6967, 72.7699],
    "Wardha": [20.7453, 78.6022],
    "Chandrapur": [19.9509, 79.2961],
    "Gadchiroli": [20.1826, 80.0099],
    "Bhandara": [21.1669, 79.6508],
    "Gondia": [21.4602, 80.1920],
    "Amravati": [20.9374, 77.7796],
    "Akola": [20.7002, 77.0082],
    "Washim": [20.1118, 77.1337],
    "Buldhana": [20.5293, 76.1844],
    "Yavatmal": [20.3888, 78.1204],
    "Hingoli": [19.7173, 77.1497],
    "Parbhani": [19.2610, 76.7748],
    "Jalna": [19.8395, 75.8800],
    "Beed": [18.9890, 75.7601],
    "Maharashtra": [19.7515, 75.7139], // State center fallback
  };

  String getDistrictFromLocation(double lat, double lon) {
    // Find the closest district center
    String closestDistrict = "Maharashtra";
    double closestDistance = double.infinity;

    for (final entry in _districtCenters.entries) {
      final d = _calculateDistance(lat, lon, entry.value[0], entry.value[1]);
      if (d < closestDistance) {
        closestDistance = d;
        closestDistrict = entry.key;
      }
    }

    print("Facility Service: Detected District: $closestDistrict (${closestDistance.toStringAsFixed(1)} km from center)");
    return closestDistrict;
  }

  /// Maps medical specialty to hospital name keywords for smart matching
  static const Map<String, List<String>> _specialtyKeywords = {
    'Cardiologist': ['heart', 'cardiac', 'cardio', 'cardiovascular', 'chest'],
    'OB-GYN': ['maternity', 'women', 'gynae', 'gynec', 'obstetric', 'mother', 'child birth'],
    'Orthopedic Surgeon': ['ortho', 'bone', 'joint', 'knee', 'fracture', 'accident', 'trauma'],
    'Gastroenterologist': ['gastro', 'liver', 'digestive', 'endoscop'],
    'Dermatologist': ['skin', 'derma', 'cosmet'],
    'Ophthalmologist': ['eye', 'vision', 'ophthal', 'cataract', 'retina'],
    'Urologist': ['uro', 'kidney', 'nephro', 'renal', 'dialysis'],
    'Pediatrician': ['child', 'children', 'paediatric', 'pediatric', 'kids', 'baby'],
    'Ear, Nose & Throat Doctor': ['ent', 'ear', 'nose', 'throat', 'sinus'],
    'Dentist': ['dental', 'dentist', 'tooth', 'oral'],
    'Endocrinologist': ['diabetes', 'thyroid', 'endocrin', 'sugar'],
    'Neurologist': ['neuro', 'brain', 'spine', 'spinal', 'nerve'],
    'Psychiatrist': ['psych', 'mental', 'de-addiction'],
    'Oncologist': ['cancer', 'oncol', 'tumor', 'tumour'],
    'Family Physician': [], // general — matches multispecialty fallback
  };

  /// General/fallback keywords for hospitals that handle most conditions
  static const List<String> _multiSpecialtyKeywords = [
    'multispecial', 'multi special', 'super special', 'superspecial',
    'general hospital', 'district hospital', 'civil hospital',
    'research centre', 'medical college', 'icu',
  ];

  /// Finds the nearest ACTUAL hospital matching the patient's condition
  Map<String, dynamic>? findNearestFacility(Position userPos, {String? specialty}) {
    final district = getDistrictFromLocation(userPos.latitude, userPos.longitude);
    print("Facility Service: Detected District: $district, Specialty: $specialty");

    // Search the CSV for hospitals in this district
    final hospitals = _csvService.searchHospitalsByDistrict(district);

    if (hospitals.isEmpty) {
      // Fallback: try broader search
      final allHospitals = _csvService.searchHospitals(district);
      if (allHospitals.isNotEmpty) {
        final best = _pickBestHospital(allHospitals, specialty);
        return _buildResult(best, district, userPos);
      }
      return _buildGenericResult(district, userPos, specialty);
    }

    final best = _pickBestHospital(hospitals, specialty);
    return _buildResult(best, district, userPos);
  }

  /// Picks the most relevant hospital for the given medical specialty
  Hospital _pickBestHospital(List<Hospital> hospitals, String? specialty) {
    if (specialty == null || specialty.isEmpty) return hospitals.first;

    // Step 1: Try exact specialty keyword match
    final keywords = _specialtyKeywords[specialty] ?? [];
    if (keywords.isNotEmpty) {
      for (final h in hospitals) {
        final name = h.name.toLowerCase();
        if (keywords.any((k) => name.contains(k))) {
          print("Facility Service: Specialty match found: ${h.name}");
          return h;
        }
      }
    }

    // Step 2: Try multi-specialty / super-specialty / general hospitals
    for (final h in hospitals) {
      final name = h.name.toLowerCase();
      if (_multiSpecialtyKeywords.any((k) => name.contains(k))) {
        print("Facility Service: Multi-specialty fallback: ${h.name}");
        return h;
      }
    }

    // Step 3: Try hospitals with "hospital" in the name (avoid nursing homes, clinics)
    for (final h in hospitals) {
      final name = h.name.toLowerCase();
      if (name.contains('hospital') && 
          !name.contains('nursing') && 
          !name.contains('maternity') &&
          !name.contains('clinic')) {
        print("Facility Service: General hospital fallback: ${h.name}");
        return h;
      }
    }

    // Step 4: Last resort — first hospital
    print("Facility Service: No specialty match, using first: ${hospitals.first.name}");
    return hospitals.first;
  }

  Map<String, dynamic> _buildResult(Hospital hospital, String district, Position userPos) {
    // Calculate approximate distance to district center
    final center = _districtCenters[district] ?? _districtCenters["Maharashtra"]!;
    final distanceKm = _calculateDistance(
      userPos.latitude, userPos.longitude, center[0], center[1],
    );

    return {
      'district': district,
      'facility': Facility(
        id: "csv_${hospital.name.hashCode}",
        nameEn: hospital.name,
        nameHi: hospital.name,
        nameMr: hospital.name,
        type: "Hospital",
        lat: center[0],
        lng: center[1],
      ),
      'hospital': hospital,
      'distance': distanceKm.toStringAsFixed(1),
    };
  }

  Map<String, dynamic> _buildGenericResult(String district, Position userPos, String? specialty) {
    final center = _districtCenters[district] ?? _districtCenters["Maharashtra"]!;
    final distanceKm = _calculateDistance(
      userPos.latitude, userPos.longitude, center[0], center[1],
    );

    final specSuffix = (specialty != null && specialty.isNotEmpty) ? " ($specialty)" : "";
    return {
      'district': district,
      'facility': Facility(
        id: "loc_01",
        nameEn: "Government Hospital$specSuffix, $district",
        nameHi: "$district सरकारी अस्पताल$specSuffix",
        nameMr: "$district सरकारी रुग्णालय$specSuffix",
        type: "Hospital",
        lat: center[0],
        lng: center[1],
      ),
      'distance': distanceKm.toStringAsFixed(1),
    };
  }

  /// Haversine distance in km
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    var p = 0.017453292519943295;
    var c = cos;
    var a = 0.5 -
        c((lat2 - lat1) * p) / 2 +
        c(lat1 * p) * c(lat2 * p) * (1 - c((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }
}
