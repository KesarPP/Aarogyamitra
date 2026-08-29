import 'dart:convert';
import 'package:flutter/services.dart';

class IntentService {
  Map<String, List<String>> _intents = {};

  Future<void> init() async {
    final String response = await rootBundle.loadString('assets/data/intents.json');
    final data = await json.decode(response);
    _intents = Map<String, List<String>>.from(
      data.map((key, value) => MapEntry(key, List<String>.from(value))),
    );
  }

  String matchIntent(String text) {
    String normalizedText = text.toLowerCase().trim();
    for (var entry in _intents.entries) {
      for (var keyword in entry.value) {
        if (normalizedText.contains(keyword)) {
          return entry.key;
        }
      }
    }
    return 'unknown';
  }

  bool isYes(String text) {
    if (text.isEmpty) return false;
    // Strip punctuation and normalize
    final lower = text.toLowerCase().replaceAll(RegExp(r'[।.,!?]'), '').trim();
    
    // Exact matches
    final exactYes = {
      'yes', 'yup', 'ok', 'okay', 'हाँ', 'हो', 'हा', 'ha', 'haan', 'haji', 'ji', 'जी',
      'sahi', 'सही', 'theek', 'ठीक', 'okay', 'ok', 'yep', 'yeah', 'haay', 'hoy', 'होय',
      'he', 'हे', 'hun', 'हं', 'han', 'अं', 'बरोबर आहे', 'हो बरोबर आहे', 'सही है'
    };
    
    if (exactYes.contains(lower)) return true;

    // Phrase matches
    if (lower.contains('हो') || lower.contains('हाँ') || lower.contains('सहि') || lower.contains('बरोबर')) {
       // Check if it's a negative phrase like "nahi sahi"
       if (lower.contains('नाही') || lower.contains('नहीं')) return false;
       return true;
    }

    // Pattern matches (More robust for Indic scripts)
    final yesKeywords = [
      'yes', 'ok', 'okay', 'ha', 'haan', 'हाँ', 'हो', 'हा', 'haji', 'sahi', 'सही', 
      'theek', 'ठीक', 'ji', 'जी', 'hoy', 'होय', 'yep', 'yeah', 'he', 'हे'
    ];
    
    for (var word in yesKeywords) {
      final pattern = RegExp(r'(^|[^\w\u0900-\u097F])' + RegExp.escape(word) + r'($|[^\w\u0900-\u097F])', caseSensitive: false);
      if (pattern.hasMatch(lower)) {
        return true;
      }
    }
    
    return false;
  }

  bool isNo(String text) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase().replaceAll(RegExp(r'[।.,!?]'), '').trim();
    
    final exactNo = {
      'no', 'nope', 'na', 'nahi', 'nahin', 'nah', 'नहीं', 'नाही', 'ना', 'nako', 'नको',
      'galat', 'गलत', 'chuki', 'चुकीचे'
    };
    
    if (exactNo.contains(lower)) return true;

    // Phrase matches
    if (lower.contains('नाही') || lower.contains('नहीं') || lower.contains('नको') || lower.contains('गलत')) {
      return true;
    }

    final noKeywords = [
      'no', 'na', 'nahi', 'nahin', 'nah', 'नहीं', 'नाही', 'ना', 'nako', 'नको', 'galat', 'गलत'
    ];
    
    for (var word in noKeywords) {
      final pattern = RegExp(r'(^|[^\w\u0900-\u097F])' + RegExp.escape(word) + r'($|[^\w\u0900-\u097F])', caseSensitive: false);
      if (pattern.hasMatch(lower)) {
        return true;
      }
    }

    return false;
  }
}
