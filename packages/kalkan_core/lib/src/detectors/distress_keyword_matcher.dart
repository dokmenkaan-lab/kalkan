import '../domain/signal.dart';

/// Normalizes Turkish & English ASR transcripts (from on-device Whisper)
/// and detects distress keywords without ever storing raw audio.
class DistressKeywordMatcher {
  static const Map<String, double> _keywords = {
    'imdat': 0.95,
    'yardim': 0.90,
    'yardim edin': 0.95,
    'kurtarin': 0.95,
    'anne': 0.72,
    'baba': 0.72,
    'canim yaniyor': 0.92,
    'aciyor': 0.80,
    'dur': 0.75,
    'birak': 0.85,
    'yangin': 0.95,
    'polis': 0.92,
    'ambulans': 0.94,
    'doktor': 0.85,
    'boguluyorum': 0.98,
    'nefes alamiyorum': 0.98,
    'help': 0.92,
    'emergency': 0.92,
    'police': 0.90,
    'ambulance': 0.92,
    'doctor': 0.85,
    'hurt': 0.85,
    'fire': 0.90,
    'cant breathe': 0.96,
  };

  final List<DateTime> _recentHits = [];

  List<Observation> matchTranscript(String transcript, DateTime timestamp) {
    final normalized = _normalizeTurkish(transcript);
    if (normalized.isEmpty) return const [];

    final hits = <Observation>[];
    String? strongestKeyword;
    double strongestConf = 0.0;

    for (final entry in _keywords.entries) {
      if (_containsWholePhrase(normalized, entry.key)) {
        if (entry.value > strongestConf) {
          strongestConf = entry.value;
          strongestKeyword = entry.key;
        }
      }
    }

    if (strongestKeyword != null) {
      hits.add(Observation(
        type: SignalType.distressKeyword,
        confidence: strongestConf,
        timestamp: timestamp,
        metadata: {'keyword': strongestKeyword},
      ));

      _recentHits.add(timestamp);
      final cutoff = timestamp.subtract(const Duration(seconds: 45));
      _recentHits.removeWhere((t) => t.isBefore(cutoff));
      if (_recentHits.length >= 2) {
        hits.add(Observation(
          type: SignalType.repeatedHelpRequest,
          confidence: 0.94,
          timestamp: timestamp,
          metadata: {'count_45s': _recentHits.length},
        ));
      }
    }

    return hits;
  }

  static bool _containsWholePhrase(String haystack, String needle) {
    final pattern = RegExp('(^|\\s)${RegExp.escape(needle)}(\$|\\s)');
    return pattern.hasMatch(haystack);
  }

  static String _normalizeTurkish(String input) {
    return input
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('İ', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll("'", '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
