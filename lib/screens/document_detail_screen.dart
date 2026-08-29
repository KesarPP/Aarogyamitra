import 'package:flutter/material.dart';

class DocumentDetailScreen extends StatelessWidget {
  final Map<String, dynamic> document;

  const DocumentDetailScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    final type = (document['type'] ?? '').toString().toUpperCase();
    final details = document['details'] as Map<String, dynamic>? ?? {};
    final holderName = details['holder_name'] ?? '';
    final dob = details['dob'] ?? '';
    final gender = details['gender'] ?? '';
    final docNumber = details['doc_number'] ?? '';
    final address = details['address'] ?? '';
    final issuer = document['issuer'] ?? '';
    final status = document['status'] ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        backgroundColor: _headerColor(type),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          document['name'] ?? 'Document',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header banner
            _buildHeader(type, issuer),
            const SizedBox(height: 24),
            // Document card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Document title bar
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _headerColor(type).withOpacity(0.08),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _headerColor(type).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _iconForType(type),
                              color: _headerColor(type),
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  document['name'] ?? 'Document',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: _headerColor(type),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  issuer,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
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
                              color: const Color(0xFF0F5238).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified,
                                  size: 14,
                                  color: const Color(0xFF0F5238),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  status,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F5238),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Document body with details
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Holder info section
                          if (holderName.isNotEmpty) ...[
                            _buildDetailRow(
                              icon: Icons.person_outline,
                              label: 'Name',
                              value: holderName,
                              isBold: true,
                            ),
                            const Divider(height: 24),
                          ],
                          if (docNumber.isNotEmpty) ...[
                            _buildDetailRow(
                              icon: _docNumberIcon(type),
                              label: _docNumberLabel(type),
                              value: docNumber,
                              isBold: true,
                            ),
                            const Divider(height: 24),
                          ],
                          if (dob.isNotEmpty) ...[
                            _buildDetailRow(
                              icon: Icons.calendar_today_outlined,
                              label: 'Date of Birth',
                              value: dob,
                            ),
                            const Divider(height: 24),
                          ],
                          if (gender.isNotEmpty) ...[
                            _buildDetailRow(
                              icon: Icons.wc_outlined,
                              label: 'Gender',
                              value: gender,
                            ),
                            const Divider(height: 24),
                          ],
                          // PAN-specific fields
                          if (details['pan_type'] != null) ...[
                            _buildDetailRow(
                              icon: Icons.category_outlined,
                              label: 'PAN Type',
                              value: details['pan_type'],
                            ),
                            const Divider(height: 24),
                          ],
                          // ABHA-specific fields
                          if (details['abha_address'] != null) ...[
                            _buildDetailRow(
                              icon: Icons.alternate_email,
                              label: 'ABHA Address',
                              value: details['abha_address'],
                            ),
                            const Divider(height: 24),
                          ],
                          if (address.isNotEmpty) ...[
                            _buildDetailRow(
                              icon: Icons.location_on_outlined,
                              label: 'Address',
                              value: address,
                              isMultiLine: true,
                            ),
                            const Divider(height: 24),
                          ],
                          // Issue date
                          if (document['date'] != null) ...[
                            _buildDetailRow(
                              icon: Icons.event_outlined,
                              label: 'Issue Date',
                              value: document['date'],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Powered by DigiLocker badge
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline, size: 18, color: Colors.grey.shade500),
                    const SizedBox(width: 8),
                    Text(
                      "Powered by ",
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                    ),
                    const Text(
                      "DigiLocker",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3B3F8C),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      "• Legally Valid",
                      style: TextStyle(fontSize: 12, color: Color(0xFF0F5238), fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Info note
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, size: 18, color: Color(0xFF0F5238)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "DigiLocker documents are at par with original documents as per IT Act, 2000",
                        style: TextStyle(fontSize: 12, color: Colors.green.shade800),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(String type, String issuer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _headerColor(type),
            _headerColor(type).withOpacity(0.8),
          ],
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Issued Document",
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white.withOpacity(0.95),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Issued by $issuer",
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    bool isBold = false,
    bool isMultiLine = false,
  }) {
    return Row(
      crossAxisAlignment:
          isMultiLine ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: Colors.grey.shade600),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: isBold ? 17 : 15,
                  fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                  color: Colors.black87,
                  height: isMultiLine ? 1.4 : 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _headerColor(String type) {
    switch (type) {
      case 'AADHAAR':
        return const Color(0xFFE65100); // Orange for Aadhaar
      case 'PAN':
        return const Color(0xFF1565C0); // Blue for PAN
      case 'ABHA':
        return const Color(0xFF00695C); // Teal for ABHA
      case 'DRIVING_LICENSE':
        return const Color(0xFF4527A0); // Purple for DL
      case 'RATION':
        return const Color(0xFF2E7D32); // Green for Ration
      case 'PROFILE':
        return const Color(0xFF3B3F8C); // Indigo for profile
      default:
        return const Color(0xFF0F5238);
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'AADHAAR':
        return Icons.fingerprint;
      case 'PAN':
        return Icons.credit_card;
      case 'ABHA':
        return Icons.local_hospital_outlined;
      case 'DRIVING_LICENSE':
        return Icons.directions_car_outlined;
      case 'RATION':
        return Icons.shopping_basket_outlined;
      case 'PROFILE':
        return Icons.person_outline;
      default:
        return Icons.description_outlined;
    }
  }

  IconData _docNumberIcon(String type) {
    switch (type) {
      case 'AADHAAR':
        return Icons.fingerprint;
      case 'PAN':
        return Icons.credit_card;
      case 'ABHA':
        return Icons.badge_outlined;
      default:
        return Icons.numbers;
    }
  }

  String _docNumberLabel(String type) {
    switch (type) {
      case 'AADHAAR':
        return 'Aadhaar Number';
      case 'PAN':
        return 'PAN Number';
      case 'ABHA':
        return 'ABHA Number';
      case 'DRIVING_LICENSE':
        return 'License Number';
      default:
        return 'Document Number';
    }
  }
}
