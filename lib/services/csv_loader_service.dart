import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'knowledge_service.dart'; // To reuse Hospital and Doctor classes
import '../models/scheme_rule.dart';

class CsvLoaderService {
  List<Doctor> _doctors = [];
  List<Hospital> _hospitals = [];

  List<SchemeRule> _schemeRules = [];

  Future<void> loadDoctors() async {
    try {
      final ByteData data = await rootBundle.load('assets/data/doctors.csv');
      String decoded = utf8.decode(data.buffer.asUint8List(), allowMalformed: true);
      
      // Remove BOM if present
      if (decoded.startsWith('\uFEFF')) {
        decoded = decoded.substring(1);
      }
      
      List<List<dynamic>> csvTable = const CsvToListConverter(
        eol: '\n', 
        shouldParseNumbers: false,
        allowInvalid: true
      ).convert(decoded);
      
      print("CSV Loader: Doctors file string length: ${decoded.length}");
      print("CSV Loader: Doctors table row count: ${csvTable.length}");
      
      if (csvTable.isNotEmpty) {
        print("CSV Loader: Doctors Header row: ${csvTable[0]}");
        if (csvTable.length > 1) {
          print("CSV Loader: Doctors First data row: ${csvTable[1]}");
        }
      }

      _doctors = csvTable
          .where((row) => row.length >= 2)
          .skip(1) // Skip header
          .map((row) {
            // Index 0: Sr No, Index 1: Name, Index 2: Specialty
            // Since some rows have extra commas inside quotes, CsvToListConverter handles them,
            // but we need to ensure we pick the right columns.
            String name = row.length > 1 ? row[1].toString().trim() : "Unknown";
            String specialty = row.length >= row.length - 1 ? row.last.toString().trim() : "General";
            
            // Cleanup specialty if it's too long or has noise
            if (specialty.length > 50) specialty = "Specialist";
            
            return Doctor(name: name, speciality: specialty);
          })
          .where((d) => d.name.isNotEmpty && !d.name.contains("Doctor's Name"))
          .toList();
          
      print("CSV Loader: Final processed Doctors: ${_doctors.length}");
    } catch (e) {
      print("CSV Loader Error (Doctors): $e");
    }
  }

  Future<void> loadHospitals() async {
    try {
      final ByteData data = await rootBundle.load('assets/data/hospitals.csv');
      final String decoded = utf8.decode(data.buffer.asUint8List(), allowMalformed: true);
      List<List<dynamic>> csvTable = const CsvToListConverter(eol: '\n', shouldParseNumbers: false).convert(decoded);
      
      _hospitals = csvTable.skip(3).map((row) {
        if (row.length < 5) return null;
        return Hospital(
          name: row[1].toString(),
          city: row[3].toString(),
          district: row[4].toString(),
          address: row.length > 6 ? row[6].toString() : "Maharashtra",
          contact: row.length > 8 ? "${row[7]}-${row[8]}" : "9076200636",
        );
      }).whereType<Hospital>().toList();
      
      print("CSV Loader: Loaded ${_hospitals.length} hospitals.");
    } catch (e) {
      print("CSV Loader Error (Hospitals): $e");
    }
  }

  Future<void> loadSchemeRules() async {
    try {
      final ByteData data = await rootBundle.load('assets/data/schemes.csv');
      final String decoded = utf8.decode(data.buffer.asUint8List(), allowMalformed: true);
      List<List<dynamic>> csvTable = const CsvToListConverter(shouldParseNumbers: false).convert(decoded);
      
      // age,gender,problem,has_bpl_card,has_ayushman_card,has_white_ration_card,residency,scheme,eligible,benefit,documents
      _schemeRules = csvTable.skip(1).map((row) {
        if (row.length < 11) return null;
        return SchemeRule(
          age: row[0].toString(),
          gender: row[1].toString(),
          problem: row[2].toString(),
          hasBplCard: row[3].toString().toLowerCase() == 'true',
          hasAyushmanCard: row[4].toString().toLowerCase() == 'true',
          hasWhiteRationCard: row[5].toString().toLowerCase() == 'true',
          residency: row[6].toString(),
          scheme: row[7].toString(),
          eligible: row[8].toString().toLowerCase() == 'true',
          benefit: row[9].toString(),
          documents: row[10].toString(),
        );
      }).whereType<SchemeRule>().toList();
      
      print("CSV Loader: Loaded ${_schemeRules.length} scheme rules.");
    } catch (e) {
      print("CSV Loader Error (Schemes): $e");
    }
  }

  List<SchemeRule> getMatchingSchemes({
    required String symptoms,
    required bool hasBpl,
    required bool hasAyushman,
    required bool hasWhiteRation,
    required bool isLocal,
  }) {
    final s_orig = symptoms.toLowerCase();
    final s_trans = _translateToEnglish(symptoms);
    final s = "$s_orig $s_trans";
    
    // Step 1: Filter rules by Card Eligibility and Residency
    // This ensures we only look at schemes the user can actually use.
    var eligiblePool = _schemeRules.where((rule) {
      // Check Card Match
      bool cardMatch = (hasAyushman && rule.hasAyushmanCard) ||
                       (hasBpl && rule.hasBplCard) ||
                       (hasWhiteRation && rule.hasWhiteRationCard) ||
                       (!rule.hasAyushmanCard && !rule.hasBplCard && !rule.hasWhiteRationCard);
      
      // Check Residency (Rules mentioning 'Local' or 'Maharashtra' require isLocal to be true)
      bool residencyMatch = true;
      String res = rule.residency.toLowerCase();
      if ((res.contains("local") || res.contains("maharashtra")) && !isLocal) {
        residencyMatch = false;
      }

      return cardMatch && residencyMatch;
    }).toList();

    if (eligiblePool.isEmpty) return [];

    // Step 2: Try to find a specific Problem Match within the eligible pool
    var specificMatches = eligiblePool.where((rule) {
      return rule.problem.toLowerCase().split(',').any((k) {
        final keyword = k.trim().toLowerCase();
        if (keyword.isEmpty) return false;
        if (s.contains(keyword)) return true;
        // Match individual words for more flexibility (e.g., "Knee" matches "Knee Operation")
        return keyword.split(' ').where((w) => w.length > 3).any((w) => s.contains(w));
      });
    }).toList();

    if (specificMatches.isNotEmpty) return specificMatches;

    // Step 3: Fallback - If no specific problem matches, find "General" or "Universal" rules 
    // for the user's specific card types.
    var generalMatches = eligiblePool.where((rule) {
      final prob = rule.problem.toLowerCase();
      return prob.contains("general") || prob.contains("any") || prob.contains("health") || prob.contains("all");
    }).toList();

    if (generalMatches.isNotEmpty) return generalMatches;

    // Step 4: Final Fallback - Return the most prominent scheme for their highest-tier card
    // Priority: Ayushman > BPL > White Ration
    if (hasAyushman) {
      final p = eligiblePool.where((r) => r.hasAyushmanCard).toList();
      if (p.isNotEmpty) return [p.first];
    }
    if (hasBpl) {
      final p = eligiblePool.where((r) => r.hasBplCard).toList();
      if (p.isNotEmpty) return [p.first];
    }
    
    // If all else fails but they are in the pool, return the first entry
    return [eligiblePool.first];
  }

  List<Doctor> getDoctorsBySpecialty(String specialty) {
    final search = specialty.toLowerCase();
    return _doctors
        .where((d) => d.speciality.toLowerCase().contains(search))
        .toList();
  }

  List<Hospital> searchHospitals(String query) {
    final search = query.toLowerCase();
    return _hospitals
        .where((h) => 
            h.name.toLowerCase().contains(search) || 
            h.city.toLowerCase().contains(search) ||
            h.district.toLowerCase().contains(search))
        .toList();
  }

  List<Hospital> searchHospitalsByDistrict(String district) {
    print("CSV Loader: Searching for district: $district");
    final search = district.toLowerCase();
    final results = _hospitals
        .where((h) => h.district.toLowerCase().contains(search))
        .toList();
    print("CSV Loader: Found ${results.length} results for $district");
    return results;
  }

  // Semantic Translation Map (Marathi/Hindi -> English)
  final Map<String, String> _symptomDictionary = {
    // Dental
    'दात': 'tooth', 'दांत': 'tooth', 'दाढ': 'molar', 'मसूड़े': 'gum', 'दांतों': 'teeth', 'daat': 'tooth', 'daant': 'tooth',
    // Heart
    'हृदय': 'heart', 'दिल': 'heart', 'धड़कन': 'palpitation', 'छाती': 'chest', 'dil': 'heart', 'अटॅक': 'heart attack', 'अटैक': 'heart attack',
    // Stomach
    'पेट': 'stomach', 'पोट': 'stomach', 'पचन': 'digestion', 'उल्टी': 'vomit', 'गैस': 'gas', 'pet': 'stomach',
    // Bones/Ortho
    'हड्डी': 'bone', 'हाड': 'bone', 'जोड़': 'joint', 'कंबर': 'back', 'कमर': 'back', 'मोच': 'sprain', 'haddi': 'bone',
    // Head/Neuro
    'सिर': 'head', 'डोकं': 'head', 'दिमाग': 'brain', 'मेंदू': 'brain', 'चक्कर': 'dizzy',
    // Eyes
    'आँख': 'eye', 'डोळे': 'eye', 'नजर': 'vision', 'दृष्टि': 'vision', 'aankh': 'eye',
    // ENT
    'कान': 'ear', 'नाक': 'nose', 'गला': 'throat', 'घसा': 'throat', 'खांसी': 'cough', 'खोकला': 'cough', 'जुकाम': 'cold', 'सर्दी': 'cold', 'kaan': 'ear', 'naak': 'nose',
    // Skin
    'त्वचा': 'skin', 'खुजली': 'itch', 'खाज': 'itch', 'चकत्ते': 'rash',
    // Child
    'बच्चा': 'child', 'बाळ': 'baby', 'shishu': 'child',
    // General
    'ताप': 'fever', 'बुखार': 'fever', 'दर्द': 'pain', 'दुखणे': 'pain', 'दुखतो': 'pain', 'अशक्तपणा': 'weakness', 'कमजोरी': 'weakness', 'thakan': 'tired',
    // New: Knee/Operation
    'गुडघा': 'knee', 'घुटने': 'knee', 'ऑपरेशन': 'operation', 'शस्त्रक्रिया': 'surgery', 'गुडघ्याचे': 'knee'
  };

  String _translateToEnglish(String input) {
    String translated = input.toLowerCase();
    _symptomDictionary.forEach((key, value) {
      translated = translated.replaceAll(key, value);
    });
    return translated;
  }

  String analyzeSymptoms(String symptoms) {
    final translatedInput = _translateToEnglish(symptoms);
    // Combine both original and translated to ensure we don't miss anything
    final s = "${translatedInput.toLowerCase()} ${symptoms.toLowerCase()}";
    
    print("CSV Loader: Original: '$symptoms'");
    print("CSV Loader: Normalized: '$translatedInput'");
    
    String category = "general";

    // Step 1: Detect category based on Normalized keywords
    
    // DENTAL
    if (s.contains("tooth") || s.contains("teeth") || s.contains("dentist") || s.contains("molar") || 
        s.contains("gum") || s.contains("cavity") || s.contains("daat") || s.contains("daant")) {
      print("CSV Loader: Detected DENTAL category");
      category = "dental";
    }
    // CARDIOLOGY
    else if (s.contains("heart") || s.contains("chest") || s.contains("palpitation") || s.contains("bp") || s.contains("blood pressure") || s.contains("attack")) {
      print("CSV Loader: Detected CARDIOLOGY category");
      category = "cardiology";
    } 
    // WOMEN'S HEALTH
    else if (s.contains("pregnancy") || s.contains("period") || s.contains("gynac") || s.contains("delivery") || s.contains("pregnant") || s.contains("women health")) {
      print("CSV Loader: Detected WOMEN_HEALTH category");
      category = "women_health";
    } 
    // ORTHOPEDIC
    else if (s.contains("bone") || s.contains("joint") || s.contains("knee") || s.contains("fracture") || s.contains("back") || s.contains("muscle") || s.contains("cramp") || s.contains("sprain") || s.contains("haddi")) {
      print("CSV Loader: Detected ORTHO category");
      category = "ortho";
    } 
    // GASTROENTEROLOGY
    else if (s.contains("stomach") || s.contains("digestion") || s.contains("vomit") || s.contains("gas") || s.contains("acidity") || s.contains("loose motion") || s.contains("diarrhea")) {
      print("CSV Loader: Detected GASTRO category");
      category = "gastro";
    } 
    // DERMATOLOGY
    else if (s.contains("skin") || s.contains("itch") || s.contains("rash") || s.contains("allergy") || s.contains("pimple") || s.contains("acne")) {
      print("CSV Loader: Detected DERMATOLOGY category");
      category = "dermatology";
    } 
    // OPHTHALMOLOGY
    else if (s.contains("eye") || s.contains("vision") || s.contains("glasses") || s.contains("cataract")) {
      print("CSV Loader: Detected OPHTHALMOLOGY category");
      category = "ophthalmology";
    } 
    // UROLOGY
    else if (s.contains("kidney") || s.contains("stone") || s.contains("urology") || s.contains("urine")) {
      print("CSV Loader: Detected UROLOGY category");
      category = "urology";
    } 
    // PEDIATRICS
    else if (s.contains("child") || s.contains("baby") || s.contains("pediatric") || s.contains("kids")) {
      print("CSV Loader: Detected PEDIATRICS category");
      category = "pediatrics";
    } 
    // ENT
    else if (s.contains("ear") || s.contains("nose") || s.contains("throat") || s.contains("cough") || s.contains("cold") || s.contains("tonsil") || s.contains("sinus")) {
      print("CSV Loader: Detected ENT category");
      category = "ent";
    } 
    // ENDOCRINOLOGY
    else if (s.contains("diabetes") || s.contains("sugar") || s.contains("thyroid")) {
      print("CSV Loader: Detected ENDOCRINE category");
      category = "endocrine";
    }
    // NEUROLOGY
    else if (s.contains("brain") || s.contains("head") || s.contains("dizzy") || s.contains("neurology") || s.contains("migraine") || s.contains("paralysis") || s.contains("fits")) {
      print("CSV Loader: Detected NEUROLOGY category");
      category = "neurology";
    }
    // PSYCHIATRY
    else if (s.contains("mind") || s.contains("depress") || s.contains("stress") || s.contains("anxiety") || s.contains("mental") || s.contains("sleep")) {
      print("CSV Loader: Detected PSYCHIATRY category");
      category = "psychiatry";
    }
    // SURGERY / POST-OP
    else if (s.contains("surgery") || s.contains("operation") || s.contains("post-op") || s.contains("shastra kriya") || s.contains("shastra kriya") || s.contains("apretion") || s.contains("tanki")) {
      print("CSV Loader: Detected SURGERY category");
      category = "surgery";
    }
    // GENERAL MEDICINE
    else if (s.contains("fever") || s.contains("pain") || s.contains("weakness") || s.contains("tired")) {
      print("CSV Loader: Detected GENERAL category");
      category = "general";
    }



    // Step 2: Map to exact specialist string from CSV
    switch (category) {
      case "cardiology":
        return "Cardiologist";
      case "women_health":
        return "OB-GYN"; 
      case "ortho":
        return "Orthopedic Surgeon";
      case "gastro":
        return "Gastroenterologist";
      case "dermatology":
        return "Dermatologist";
      case "ophthalmology":
        return "Ophthalmologist";
      case "urology":
        return "Urologist";
      case "pediatrics":
        return "Pediatrician";
      case "ent":
        return "Ear, Nose & Throat Doctor";
      case "dental":
        return "Dentist";
      case "endocrine":
        return "Endocrinologist";
      case "neurology":
        return "Neurologist";
      case "psychiatry":
        return "Psychiatrist";
      case "surgery":
        return "General Surgeon";
      default:
        return "Family Physician";
    }
  }

}
