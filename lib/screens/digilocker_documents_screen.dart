import 'package:flutter/material.dart';
import '../services/digilocker_service.dart';
import 'document_detail_screen.dart';

class DigilockerDocumentsScreen extends StatefulWidget {
  final String sessionId;
  final DigilockerService digilockerService;

  const DigilockerDocumentsScreen({
    super.key,
    required this.sessionId,
    required this.digilockerService,
  });

  @override
  State<DigilockerDocumentsScreen> createState() => _DigilockerDocumentsScreenState();
}

class _DigilockerDocumentsScreenState extends State<DigilockerDocumentsScreen> {
  bool _isLoading = true;
  List<dynamic> _documents = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchDocuments();
  }

  Future<void> _fetchDocuments({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      List<dynamic>? docs;

      if (!forceRefresh) {
        // Try loading from cache first (works for both 'cached' and real sessionIds)
        docs = await widget.digilockerService.loadCachedDocuments();
      }

      if (docs == null || docs.isEmpty || forceRefresh) {
        // No cache found or force refresh — create a session and fetch
        String sessionId = widget.sessionId;
        if (sessionId == 'cached' || forceRefresh) {
          if (forceRefresh) await widget.digilockerService.clearCache();
          final newSessionId = await widget.digilockerService.initializeSession();
          if (newSessionId == null) {
            setState(() {
              _error = "Could not connect to DigiLocker. Please try again.";
              _isLoading = false;
            });
            return;
          }
          sessionId = newSessionId;
        }
        docs = await widget.digilockerService.getDocuments(
          sessionId,
          forceRefresh: forceRefresh,
        );
      }

      if (docs != null && docs.isNotEmpty) {
        setState(() {
          _documents = docs!;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = "Could not fetch documents. Please try again.";
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = "An error occurred: $e";
        _isLoading = false;
      });
    }
  }

  /// Called when user taps an optional document to add it
  Future<void> _addDocument(Map<String, dynamic> doc) async {
    final docName = doc['name'] ?? doc['type'] ?? 'Document';
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Add $docName?"),
        content: Text("This will mark $docName as added to your documents list."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F5238),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text("Add"),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        // Find the doc in the list and update it
        for (int i = 0; i < _documents.length; i++) {
          if (_documents[i]['type'] == doc['type'] && _documents[i]['optional'] == true) {
            _documents[i] = {
              ..._documents[i],
              'status': 'Added',
              'optional': false,
              'addedLocally': true,
            };
            break;
          }
        }
      });
      // Persist the updated list
      await widget.digilockerService.saveDocuments(_documents);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("$docName added successfully!"),
            backgroundColor: const Color(0xFF0F5238),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text("My Documents", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.primary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Refresh documents",
            onPressed: () => _fetchDocuments(forceRefresh: true),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0F5238)))
          : _error != null
              ? _buildErrorView()
              : _documents.isEmpty
                  ? _buildEmptyView()
                  : _buildListView(),
    );
  }

  Widget _buildListView() {
    // Verified = fetched from DigiLocker OR user-added
    final verifiedDocs = _documents.where((d) => d['optional'] != true).toList();
    // Optional = not yet added
    final optionalDocs = _documents.where((d) => d['optional'] == true).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (verifiedDocs.isNotEmpty) ...[
          const Text("Your Documents", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F5238))),
          const SizedBox(height: 12),
          ...verifiedDocs.map((doc) => _buildDocCard(doc)),
        ],
        if (optionalDocs.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text("Add More Documents", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
          const SizedBox(height: 4),
          Text("Tap to add if you have them", style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
          const SizedBox(height: 12),
          ...optionalDocs.map((doc) => _buildDocCard(doc)),
        ],
      ],
    );
  }

  Widget _buildDocCard(dynamic doc) {
    final bool isOptional = doc['optional'] == true;
    final bool isAddedLocally = doc['addedLocally'] == true;

    return GestureDetector(
      onTap: isOptional
          ? () => _addDocument(Map<String, dynamic>.from(doc))
          : () {
              // Navigate to document detail screen
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DocumentDetailScreen(
                    document: Map<String, dynamic>.from(doc),
                  ),
                ),
              );
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isOptional ? Colors.grey.shade50 : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: isOptional ? Border.all(color: Colors.grey.shade200, width: 1) : null,
          boxShadow: isOptional ? [] : [
            BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isOptional
                    ? Colors.blueGrey.withOpacity(0.08)
                    : isAddedLocally
                        ? Colors.teal.withOpacity(0.1)
                        : const Color(0xFF0F5238).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _iconForDocType(doc['type'] ?? ''),
                color: isOptional
                    ? Colors.blueGrey.shade400
                    : isAddedLocally
                        ? Colors.teal.shade700
                        : const Color(0xFF0F5238),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doc['name'] ?? doc['document_type'] ?? "Document",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: isOptional ? Colors.grey.shade600 : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          doc['issuer'] ?? "Verified via DigiLocker",
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isOptional
                              ? Colors.blueGrey.withOpacity(0.1)
                              : isAddedLocally
                                  ? Colors.teal.withOpacity(0.1)
                                  : const Color(0xFF0F5238).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          doc['status'] ?? '',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isOptional
                                ? Colors.blueGrey.shade500
                                : isAddedLocally
                                    ? Colors.teal.shade700
                                    : const Color(0xFF0F5238),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              isOptional
                  ? Icons.add_circle_outline
                  : isAddedLocally
                      ? Icons.check_circle_outline
                      : Icons.verified_outlined,
              color: isOptional
                  ? Colors.blueGrey.shade300
                  : isAddedLocally
                      ? Colors.teal.shade700
                      : const Color(0xFF0F5238),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_open_outlined, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text("No documents found", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 80, color: Colors.redAccent),
            const SizedBox(height: 16),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _fetchDocuments,
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5238), foregroundColor: Colors.white),
              child: const Text("Retry"),
            )
          ],
        ),
      ),
    );
  }

  IconData _iconForDocType(String type) {
    switch (type.toUpperCase()) {
      case 'AADHAAR': return Icons.fingerprint;
      case 'PAN': return Icons.credit_card;
      case 'DRIVING_LICENSE': return Icons.directions_car_outlined;
      case 'RATION': return Icons.shopping_basket_outlined;
      case 'ABHA': return Icons.local_hospital_outlined;
      case 'PROFILE': return Icons.person_outline;
      default: return Icons.description_outlined;
    }
  }
}
