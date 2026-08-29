import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:sandbox_digilocker_sdk/sandbox_digilocker_sdk.dart';

class DigilockerService {
  final String _baseUrl = "https://api.sandbox.co.in";
  
  // PLACEHOLDERS - User should replace these with their Sandbox.co.in credentials
  final String _apiKey = "key_live_5ce33cdf4f1c4b75b9d3daca804aad88"; 
  final String _apiSecret = "secret_live_0513aedf4af941488f1c252744fed28b";
  final String _apiVersion = "1.0";
  
  // Only Aadhaar is compulsory — sent to DigiLocker SDK session
  static const List<String> _requestedDocTypes = ["aadhaar"];
  
  // Optional document types — shown in UI for user to add if they have them
  static const List<String> _optionalDocTypes = ["pan", "driving_license", "ration", "abha"];
  
  // In-memory cache for fetched documents
  static List<dynamic>? _cachedDocuments;
  static String? _cachedSessionId;
  
  // Global disk cache key — versioned so old format data auto-invalidates
  static const String _diskCacheKey = 'digilocker_docs_v2';
  
  // Set to false to try real keys, true for offline testing
  bool _useMock = false;

  /// Returns cached documents if available for this session
  List<dynamic>? getCachedDocuments(String sessionId) {
    if (_cachedSessionId == sessionId && _cachedDocuments != null) {
      return _cachedDocuments;
    }
    return null;
  }

  /// Validates that cached docs contain at least an Aadhaar or verified entry with details
  bool _isCacheValid(List<dynamic> docs) {
    if (docs.isEmpty) return false;
    // Must have at least one non-optional document
    final hasVerifiedDoc = docs.any((d) =>
        d is Map && d['optional'] != true && d['type'] != null);
    return hasVerifiedDoc;
  }

  /// Clears the document cache (memory + disk)
  Future<void> clearCache() async {
    _cachedDocuments = null;
    _cachedSessionId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_diskCacheKey);
    // Also remove old format keys
    await prefs.remove('digilocker_documents_global');
  }

  /// Loads documents from persistent storage
  Future<List<dynamic>?> _loadFromDisk(String sessionId) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_diskCacheKey);
    if (stored != null) {
      try {
        final docs = json.decode(stored) as List;
        if (_isCacheValid(docs)) {
          _cachedDocuments = docs;
          _cachedSessionId = sessionId;
          return docs;
        } else {
          // Invalid cache, clear it
          await prefs.remove(_diskCacheKey);
        }
      } catch (_) {
        await prefs.remove(_diskCacheKey);
      }
    }
    return null;
  }

  /// Persists documents to disk
  Future<void> _saveToDisk(String sessionId, List<dynamic> docs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_diskCacheKey, json.encode(docs));
  }

  /// Returns true if we already have VALID cached documents (memory or disk)
  Future<bool> hasCachedDocuments() async {
    if (_cachedDocuments != null && _isCacheValid(_cachedDocuments!)) return true;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_diskCacheKey);
    if (stored != null) {
      try {
        final docs = json.decode(stored) as List;
        return _isCacheValid(docs);
      } catch (_) {}
    }
    return false;
  }

  /// Loads cached documents without creating a new session
  Future<List<dynamic>?> loadCachedDocuments() async {
    if (_cachedDocuments != null && _isCacheValid(_cachedDocuments!)) {
      return _cachedDocuments;
    }
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_diskCacheKey);
    if (stored != null) {
      try {
        final docs = json.decode(stored) as List;
        if (_isCacheValid(docs)) {
          _cachedDocuments = docs;
          return docs;
        } else {
          // Stale cache, clear and return null to trigger fresh fetch
          await prefs.remove(_diskCacheKey);
        }
      } catch (_) {
        await prefs.remove(_diskCacheKey);
      }
    }
    return null;
  }

  /// Public method to save/update documents (e.g. when user adds an optional doc)
  Future<void> saveDocuments(List<dynamic> docs) async {
    _cachedDocuments = docs;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_diskCacheKey, json.encode(docs));
  }

  /// Authenticates with Sandbox.co.in and returns an access token
  Future<String?> authenticate() async {
    print("DigiLocker Service: Starting authentication...");
    try {
      final response = await http.post(
        Uri.parse("$_baseUrl/authenticate"),
        headers: {
          "x-api-key": _apiKey,
          "x-api-secret": _apiSecret,
          "x-api-version": _apiVersion,
          "Content-Type": "application/json",
        },
      );

      if (response.statusCode == 200) {
        print("DigiLocker Service: Authentication successful (200).");
        final data = json.decode(response.body);
        final token = data['data']?['access_token'] ?? data['access_token'];
        
        if (token == null) {
          print("DigiLocker Auth Error: Token not found in response. Body: ${response.body}");
          return null;
        }

        // Store token for 24h usage
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('digilocker_access_token', token);
        
        return token;
      } else {
        print("DigiLocker Auth Error: Status ${response.statusCode}, Body: ${response.body}");
        return null;
      }
    } catch (e) {
      print("DigiLocker Auth Exception: $e");
      return null;
    }
  }

  /// Initializes a DigiLocker session
  Future<String?> initializeSession() async {
    print("DigiLocker Service: Initializing session...");
    try {
      final prefs = await SharedPreferences.getInstance();
      String? token = prefs.getString('digilocker_access_token');
      
      if (token == null) {
        token = await authenticate();
      }

      if (_useMock) {
        return "mock_session_${DateTime.now().millisecondsSinceEpoch}";
      }

      print("DigiLocker Service: Sending POST to $_baseUrl/kyc/digilocker-sdk/sessions/create...");
      final response = await http.post(
        Uri.parse("$_baseUrl/kyc/digilocker-sdk/sessions/create"),
        headers: {
          "x-api-key": _apiKey,
          "authorization": "$token",
          "x-api-version": _apiVersion,
          "Content-Type": "application/json",
        },
        body: json.encode({
          "@entity": "in.co.sandbox.kyc.digilocker.sdk.session.request",
          "flow": "signin",
          "doc_types": _requestedDocTypes
        }),
      ).timeout(const Duration(seconds: 15));

      print("DigiLocker Session Response: Status ${response.statusCode}");

      if (response.statusCode == 200) {
        print("DigiLocker Session 200 Body: ${response.body}");
        final data = json.decode(response.body);
        final sessionId = data['session_id'] 
            ?? data['data']?['session_id'] 
            ?? data['id'] 
            ?? data['data']?['id']
            ?? data['sessionId']
            ?? data['data']?['sessionId'];
        print("DigiLocker Extracted Session ID: $sessionId");
        return sessionId;
      } else if (response.statusCode == 403 || response.statusCode == 400) {
        print("DigiLocker API Error (${response.statusCode}): ${response.body}");
        print("Switching to Mock Mode...");
        _useMock = true;
        return initializeSession();
      } else if (response.statusCode == 401) {
        print("DigiLocker Session Init 401: Retrying authentication...");
        // Token might be expired, retry once
        await authenticate();
        return initializeSession();
      } else {
        try {
          final errData = json.decode(response.body);
          final txnId = errData['transaction_id'] ?? errData['data']?['transaction_id'] ?? 'N/A';
          print("=== DigiLocker Session Init Error ===");
          print("  Status:         ${response.statusCode}");
          print("  Message:        ${errData['message'] ?? errData['data']?['message'] ?? 'Unknown'}");
          print("  Transaction ID: $txnId  <-- Share this with Sandbox support");
          print("  Full Body:      ${response.body}");
          print("=====================================");
        } catch (_) {
          print("DigiLocker Session Init Error: Status ${response.statusCode}, Body: ${response.body}");
        }
        return null;
      }
    } catch (e) {
      print("DigiLocker Session Init Exception: $e");
      return null;
    }
  }

  /// Fetches documents — returns from cache if already fetched, otherwise fetches from API and caches.
  /// Set [forceRefresh] to true to bypass cache and re-fetch.
  Future<List<dynamic>?> getDocuments(String sessionId, {bool forceRefresh = false}) async {
    // Check in-memory cache first
    if (!forceRefresh) {
      final cached = getCachedDocuments(sessionId);
      if (cached != null) {
        print("DigiLocker GetDocuments: Returning ${cached.length} cached docs (memory)");
        return cached;
      }

      // Check disk cache
      final diskCached = await _loadFromDisk(sessionId);
      if (diskCached != null) {
        print("DigiLocker GetDocuments: Returning ${diskCached.length} cached docs (disk)");
        return diskCached;
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      String? token = prefs.getString('digilocker_access_token');
      
      if (sessionId.startsWith("mock_session_")) {
        final mockDocs = <Map<String, dynamic>>[
          {
            "name": "Aadhaar Card",
            "type": "AADHAAR",
            "issuer": "Unique Identification Authority of India (UIDAI)",
            "issuer_short": "UIDAI",
            "date": "12/05/2023",
            "status": "Verified",
            "file_url": "",
            "details": {
              "holder_name": "Demo User",
              "dob": "1990-01-15",
              "gender": "Male",
              "doc_number": "XXXX XXXX 1234",
              "address": "123, Example Colony, Near Demo Hospital, Demo City, Demo State, 400001",
              "photo_url": "",
            },
          },
          {
            "name": "PAN Verification Record",
            "type": "PAN",
            "issuer": "Income Tax Department",
            "issuer_short": "IT Dept",
            "date": "20/01/2024",
            "status": "Verified",
            "file_url": "",
            "details": {
              "holder_name": "Demo User",
              "dob": "1990-01-15",
              "doc_number": "XXXXX1234X",
              "pan_type": "Individual",
            },
          },
          {
            "name": "National Health ID Card",
            "type": "ABHA",
            "issuer": "National Health Authority",
            "issuer_short": "NHA",
            "date": "01/06/2024",
            "status": "Verified",
            "file_url": "",
            "details": {
              "holder_name": "Demo User",
              "dob": "1990-01-15",
              "gender": "Male",
              "doc_number": "12-3456-7890-1234",
              "abha_address": "demouser@abdm",
            },
          },
        ];
        // Add remaining optional doc types
        final mockTypes = mockDocs.map((d) => d['type']).toSet();
        for (final optType in _optionalDocTypes) {
          if (!mockTypes.contains(optType.toUpperCase())) {
            mockDocs.add({
              "name": _docDisplayName(optType),
              "type": optType.toUpperCase(),
              "issuer": _docIssuer(optType),
              "status": "Optional",
              "optional": true,
            });
          }
        }
        _cachedDocuments = mockDocs;
        _cachedSessionId = sessionId;
        await _saveToDisk(sessionId, mockDocs);
        return mockDocs;
      }

      if (token == null) {
        print("DigiLocker GetDocuments: No token found, re-authenticating...");
        token = await authenticate();
        if (token == null) return null;
      }

      // Step 1: Check session status to get consented document types
      print("DigiLocker GetDocuments: Checking session status...");
      final statusResponse = await http.get(
        Uri.parse("$_baseUrl/kyc/digilocker-sdk/sessions/$sessionId/status"),
        headers: {
          "x-api-key": _apiKey,
          "authorization": token,
          "x-api-version": _apiVersion,
        },
      ).timeout(const Duration(seconds: 15));

      print("DigiLocker Session Status: ${statusResponse.statusCode}");
      print("DigiLocker Session Status Body: ${statusResponse.body}");

      List<String> consentedDocTypes = [];
      
      if (statusResponse.statusCode == 200) {
        final statusData = json.decode(statusResponse.body);
        final data = statusData['data'] ?? statusData;
        final status = data['status'] ?? '';
        
        print("DigiLocker Session Status Value: $status");
        
        // Extract consented document types
        final consented = data['documents_consented'] ?? data['doc_types'] ?? [];
        if (consented is List) {
          consentedDocTypes = consented.map((e) => e.toString().toLowerCase()).toList();
        }
        
        // If no consented docs found, use all requested types
        if (consentedDocTypes.isEmpty) {
          consentedDocTypes = List.from(_requestedDocTypes);
        }
        
        print("DigiLocker Consented Doc Types: $consentedDocTypes");
      } else {
        // Fallback: try all requested doc types
        print("DigiLocker Status check failed (${statusResponse.statusCode}), trying direct fetch...");
        consentedDocTypes = List.from(_requestedDocTypes);
      }

      // Step 2: Fetch each document individually
      List<dynamic> allDocuments = [];
      
      for (final docType in consentedDocTypes) {
        try {
          print("DigiLocker GetDocuments: Fetching '$docType'...");
          final docResponse = await http.get(
            Uri.parse("$_baseUrl/kyc/digilocker-sdk/sessions/$sessionId/documents/$docType"),
            headers: {
              "x-api-key": _apiKey,
              "authorization": token,
              "x-api-version": _apiVersion,
            },
          ).timeout(const Duration(seconds: 15));

          print("DigiLocker Document '$docType' Response: ${docResponse.statusCode}");

          if (docResponse.statusCode == 200) {
            final docData = json.decode(docResponse.body);
            final data = docData['data'] ?? docData;
            final files = data['files'] ?? [];
            
            // Extract all available metadata
            final Map<String, dynamic> details = {};
            if (data['name'] != null) details['holder_name'] = data['name'];
            if (data['dob'] != null) details['dob'] = data['dob'];
            if (data['gender'] != null) details['gender'] = data['gender'];
            if (data['aadhaar'] != null) details['doc_number'] = data['aadhaar'];
            if (data['pan'] != null) details['doc_number'] = data['pan'];
            if (data['address'] != null) details['address'] = data['address'];
            
            for (final file in files) {
              final fileMeta = file['metadata'] ?? {};
              allDocuments.add({
                "name": fileMeta['description'] ?? _docDisplayName(docType),
                "type": docType.toUpperCase(),
                "issuer": fileMeta['issuer'] ?? _docIssuer(docType),
                "document_type": docType,
                "file_url": file['url'] ?? "",
                "content_type": fileMeta['ContentType'] ?? "",
                "status": "Verified",
                "details": details,
              });
            }
            
            // If no files but we got data, still add the doc
            if (files.isEmpty) {
              allDocuments.add({
                "name": _docDisplayName(docType),
                "type": docType.toUpperCase(),
                "issuer": _docIssuer(docType),
                "document_type": docType,
                "status": "Verified",
                "details": details,
              });
            }
          } else {
            print("DigiLocker Document '$docType' Error: ${docResponse.body}");
          }
        } catch (e) {
          print("DigiLocker Document '$docType' Exception: $e");
        }
      }

      // Step 3: Fetch user profile and merge into Aadhaar entry
      try {
        print("DigiLocker GetDocuments: Fetching user profile...");
        final profileResponse = await http.get(
          Uri.parse("$_baseUrl/kyc/digilocker-sdk/sessions/$sessionId/user/profile"),
          headers: {
            "x-api-key": _apiKey,
            "authorization": token,
            "x-api-version": _apiVersion,
          },
        ).timeout(const Duration(seconds: 15));

        if (profileResponse.statusCode == 200) {
          final profileData = json.decode(profileResponse.body);
          final profile = profileData['data'] ?? profileData;
          print("DigiLocker User Profile: $profile");
          
          // Merge profile data into Aadhaar document (if exists)
          final aadhaarIdx = allDocuments.indexWhere(
            (d) => (d['type'] ?? '').toString().toUpperCase() == 'AADHAAR'
          );
          if (aadhaarIdx >= 0) {
            final existing = Map<String, dynamic>.from(allDocuments[aadhaarIdx]);
            final existingDetails = Map<String, dynamic>.from(existing['details'] ?? {});
            existingDetails['holder_name'] = profile['name'] ?? existingDetails['holder_name'] ?? '';
            existingDetails['dob'] = profile['dob'] ?? existingDetails['dob'] ?? '';
            existingDetails['gender'] = profile['gender'] ?? existingDetails['gender'] ?? '';
            if (profile['aadhaar'] != null) existingDetails['doc_number'] = profile['aadhaar'];
            if (profile['photo'] != null) existingDetails['photo_url'] = profile['photo'];
            existing['details'] = existingDetails;
            allDocuments[aadhaarIdx] = existing;
          } else {
            // No Aadhaar doc found, add profile as its own entry
            allDocuments.insert(0, {
              "name": profile['name'] ?? "DigiLocker Profile",
              "type": "PROFILE",
              "issuer": "DigiLocker",
              "status": "Verified",
              "details": {
                "holder_name": profile['name'] ?? '',
                "dob": profile['dob'] ?? '',
                "gender": profile['gender'] ?? '',
                "doc_number": profile['aadhaar'] ?? '',
                "photo_url": profile['photo'] ?? '',
              },
            });
          }
        }
      } catch (e) {
        print("DigiLocker Profile Exception: $e");
      }

      print("DigiLocker GetDocuments: Total documents fetched: ${allDocuments.length}");
      
      // Step 4: Add optional document entries (PAN, DL, Ration, ABHA)
      // Only add if they weren't already fetched from DigiLocker
      final fetchedTypes = allDocuments
          .map((d) => (d['type'] ?? '').toString().toUpperCase())
          .toSet();
      for (final optType in _optionalDocTypes) {
        if (!fetchedTypes.contains(optType.toUpperCase())) {
          allDocuments.add({
            "name": _docDisplayName(optType),
            "type": optType.toUpperCase(),
            "issuer": _docIssuer(optType),
            "status": "Optional",
            "optional": true,
          });
        }
      }

      // Cache the results
      if (allDocuments.isNotEmpty) {
        _cachedDocuments = allDocuments;
        _cachedSessionId = sessionId;
        await _saveToDisk(sessionId, allDocuments);
        return allDocuments;
      }
      return null;
    } catch (e) {
      print("DigiLocker Get Documents Exception: $e");
      return null;
    }
  }

  /// Human-readable document name
  String _docDisplayName(String docType) {
    switch (docType.toLowerCase()) {
      case 'aadhaar': return 'Aadhaar Card';
      case 'pan': return 'PAN Card';
      case 'driving_license': return 'Driving License';
      case 'ration': return 'Ration Card';
      case 'abha': return 'ABHA Health Card';
      default: return docType.toUpperCase();
    }
  }

  /// Default issuer for each doc type
  String _docIssuer(String docType) {
    switch (docType.toLowerCase()) {
      case 'aadhaar': return 'UIDAI';
      case 'pan': return 'Income Tax Dept';
      case 'driving_license': return 'Transport Dept';
      case 'ration': return 'Food & Civil Supplies Dept';
      case 'abha': return 'National Health Authority';
      default: return 'DigiLocker';
    }
  }

  String getLaunchUrl(String sessionId) {
    if (sessionId.startsWith("mock_session_")) {
      return "data:text/html;base64,${base64Encode(utf8.encode('''
        <html>
          <body style="display:flex; flex-direction:column; align-items:center; justify-content:center; height:100vh; font-family:sans-serif; background-color:#f0f4f2;">
            <img src="https://upload.wikimedia.org/wikipedia/en/1/13/DigiLocker_logo.png" width="150" />
            <h2 style="color:#0F5238;">Mock DigiLocker Login</h2>
            <p>This is a simulated offline session.</p>
            <button onclick="window.location.href='https://mock.success.com/callback?status=success'" 
                    style="padding:15px 30px; border-radius:25px; border:none; background-color:#0F5238; color:white; font-weight:bold; cursor:pointer;">
              Continue with Aadhaar
            </button>
          </body>
        </html>
      '''))}";
    }
    return "https://api.sandbox.co.in/kyc/digilocker-sdk/sessions/$sessionId/launch";
  }

  /// Launches the official Sandbox DigiLocker SDK
  Future<void> launchSDK(BuildContext context, String sessionId, Function(String) onComplete) async {
    if (sessionId.startsWith("mock_session_")) {
       // Mock completion immediately for testing
       onComplete(sessionId);
       return;
    }

    // 1. Initialize with your API Key
    DigilockerSDK.instance.setAPIKey(_apiKey);

    // 2. Add event listener
    DigilockerSDK.instance.setEventListener(DigiLockerEventListener(onComplete, sessionId));

    // 3. Launch the UI
    await DigilockerSDK.instance.open(
      context: context,
      options: {
        'session_id': sessionId,
        'brand': {
          'name': 'Aarogyamitra',
          'logo_url': 'https://sandbox.co.in/static/media/sandbox-logo.0c56af.png',
        },
        'theme': {
          'mode': 'light',
          'seed': '#0F5238', 
        },
      },
    );
  }
}

class DigiLockerEventListener implements EventListener {
  final Function(String) onComplete;
  final String sessionId;

  DigiLockerEventListener(this.onComplete, this.sessionId);

  @override
  void onEvent(Map event) {
    print("DigiLocker SDK Event: ${event['type']}");
    final eventType = event['type'];
    
    if (eventType == 'in.co.sandbox.kyc.digilocker_sdk.session.completed') {
      onComplete(sessionId);
    } else if (eventType == 'in.co.sandbox.kyc.digilocker_sdk.session.closed') {
      print('DigiLocker SDK: Session was closed by the user.');
    }
  }
}
