import 'package:flutter/material.dart';

import '../services/knowledge_service.dart';
import '../services/facility_service.dart';
import 'package:geolocator/geolocator.dart';

class NearbyHospitalsScreen extends StatefulWidget {
  final KnowledgeService knowledgeService;
  final FacilityService facilityService; 
  final String language;

  const NearbyHospitalsScreen({
    super.key,
    required this.knowledgeService,
    required this.facilityService,
    required this.language,
  });

  @override
  State<NearbyHospitalsScreen> createState() => _NearbyHospitalsScreenState();
}

class _NearbyHospitalsScreenState extends State<NearbyHospitalsScreen> {
  String _detectedRegion = "";
  bool _isLoadingLocation = true;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  String _selectedSpecialty = "All";

  final List<String> _specialties = [
    "All", "Dental", "Eye", "Cardiac", "Kidney", "Cancer", "ENT", "Bone", "Skin"
  ];

  @override
  void initState() {
    super.initState();
    _detectLocation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    setState(() => _isLoadingLocation = true);
    try {
      Position? position = await widget.facilityService.getCurrentLocation();
      if (position != null) {
        final nearest = widget.facilityService.findNearestFacility(position);
        if (nearest != null) {
           setState(() {
            _detectedRegion = nearest['district'] ?? "";
            _isLoadingLocation = false;
          });
        } else {
          setState(() => _isLoadingLocation = false);
        }
      } else {
        setState(() => _isLoadingLocation = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          widget.language == 'hi' ? "पास के अस्पताल" : "जवळपासची रुग्णालये",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.primary,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            onPressed: () {
               setState(() {
                 _detectedRegion = "";
                 _detectLocation();
               });
            },
          )
        ],
      ),
      body: FutureBuilder<List<Hospital>>(
        future: _detectedRegion.isNotEmpty 
            ? widget.knowledgeService.searchHospitalsByDistrict(_detectedRegion)
            : widget.knowledgeService.hospitals,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !_isLoadingLocation) {
            return Center(child: CircularProgressIndicator(color: colorScheme.primary));
          }
          
          final allHospitals = snapshot.data ?? widget.knowledgeService.getInstantHospitals();
          
          // Apply local filtering
          final filteredHospitals = allHospitals.where((h) {
            final matchesSearch = h.name.toLowerCase().contains(_searchQuery.toLowerCase());
            
            bool matchesSpecialty = true;
            if (_selectedSpecialty != "All") {
              final s = _selectedSpecialty.toLowerCase();
              matchesSpecialty = h.name.toLowerCase().contains(s) || 
                                 h.address.toLowerCase().contains(s);
              
              // Special case mappings for common names
              if (_selectedSpecialty == "Cardiac") {
                matchesSpecialty = matchesSpecialty || h.name.toLowerCase().contains("heart");
              } else if (_selectedSpecialty == "Bone") {
                matchesSpecialty = matchesSpecialty || h.name.toLowerCase().contains("ortho") || h.name.toLowerCase().contains("fracture");
              } else if (_selectedSpecialty == "Eye") {
                matchesSpecialty = matchesSpecialty || h.name.toLowerCase().contains("vision") || h.name.toLowerCase().contains("ophthal");
              }
            }
            
            return matchesSearch && matchesSpecialty;
          }).toList();
          
          return Column(
            children: [
              _buildStatusHeader(context, filteredHospitals.length),
              _buildSearchAndFilters(context),
              Expanded(
                child: filteredHospitals.isEmpty
                  ? _buildEmptyState(context)
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      itemCount: filteredHospitals.length,
                      itemBuilder: (context, index) {
                        final h = filteredHospitals[index];
                        return _buildHospitalCard(context, h);
                      },
                    ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchAndFilters(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          child: TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: widget.language == 'hi' ? "अस्पताल का नाम खोजें..." : "रुग्णालयाचे नाव शोधा...",
              prefixIcon: Icon(Icons.search, color: colorScheme.primary),
              suffixIcon: _searchQuery.isNotEmpty 
                ? IconButton(
                    icon: const Icon(Icons.clear), 
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = "");
                    }
                  )
                : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _specialties.length,
            itemBuilder: (context, index) {
              final spec = _specialties[index];
              final isSelected = _selectedSpecialty == spec;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(
                    spec,
                    style: TextStyle(
                      fontSize: 12,
                      color: isSelected ? Colors.white : colorScheme.primary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  selected: isSelected,
                  onSelected: (val) => setState(() => _selectedSpecialty = spec),
                  backgroundColor: Colors.white,
                  selectedColor: colorScheme.primary,
                  checkmarkColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: isSelected ? colorScheme.primary : colorScheme.primary.withOpacity(0.2),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildStatusHeader(BuildContext context, int count) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F3EE), // surface-container-low
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.secondary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _detectedRegion.isNotEmpty ? Icons.gps_fixed_outlined : Icons.location_searching_outlined,
              color: colorScheme.secondary,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isLoadingLocation 
                     ? (widget.language == 'hi' ? "लोकेशन ढूँढ रहे हैं..." : "स्थान शोधत आहे...")
                     : (_detectedRegion.isNotEmpty 
                         ? (widget.language == 'hi' ? "$_detectedRegion में मिले अस्पताल" : "$_detectedRegion मध्ये आढळली रुग्णालये")
                         : (widget.language == 'hi' ? "महाराष्ट्र अस्पताल सूची" : "महाराष्ट्र रुग्णालय सूची")),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: colorScheme.primary),
                ),
                Text(
                  _detectedRegion.isNotEmpty ? "Based on your current region" : "Showing all verified facilities",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                "$count",
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
              ),
            )
        ],
      ),
    );
  }

  Widget _buildHospitalCard(BuildContext context, Hospital h) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white, // surface-container-lowest
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))
        ]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.local_hospital_outlined, color: colorScheme.primary, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.name, 
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, height: 1.2, color: const Color(0xFF1C1C19))
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${h.city}, Maharashtra", 
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12)
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.phone_outlined, size: 16, color: colorScheme.secondary),
                  const SizedBox(width: 8),
                  Text(
                    h.contact, 
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorScheme.secondary)
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_outlined, color: Color(0xFF0F5238), size: 14),
                    const SizedBox(width: 4),
                    Text(
                      "VERIFIED",
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF0F5238)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_outlined, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            widget.language == 'hi' 
              ? (_detectedRegion.isNotEmpty ? "$_detectedRegion में कोई अस्पताल नहीं" : "कोई डेटा नहीं मिला") 
              : (_detectedRegion.isNotEmpty ? "$_detectedRegion मध्ये रुग्णालय नाही" : "डेटा सापडला नाही"),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
          ),
          if (_detectedRegion.isNotEmpty) 
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextButton(
                onPressed: () => setState(() => _detectedRegion = ""),
                child: Text(
                  "सभी अस्पताल दिखाएं",
                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                ),
              ),
            )
        ],
      ),
    );
  }
}
