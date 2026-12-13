import 'dart:async';
import 'llm_channel.dart';

enum CorrectionMode {
  grammar('Grammar & Spelling', 'Fixes grammatical errors, typos, and syntax errors.'),
  professional('Executive / Formal', 'Refines tone for workplace, clients, and formal communication.'),
  concise('Concise & Punchy', 'Eliminates filler words and tightens sentences.'),
  casual('Friendly & Natural', 'Conversational, warm, and natural flow.');

  final String label;
  final String description;
  const CorrectionMode(this.label, this.description);
}

class ProofreadResult {
  final String originalText;
  final String correctedText;
  final bool usedOnDeviceLlm;
  final Duration elapsed;

  ProofreadResult({
    required this.originalText,
    required this.correctedText,
    required this.usedOnDeviceLlm,
    required this.elapsed,
  });
}

class ProofreadingEngine {
  /// Synchronous zero-latency check for real-time as-you-type Grammarly-style feedback.
  static ProofreadResult checkSync({
    required String text,
    required CorrectionMode mode,
  }) {
    final stopwatch = Stopwatch()..start();
    final cleanInput = text.trim();
    if (cleanInput.isEmpty) {
      return ProofreadResult(
        originalText: text,
        correctedText: text,
        usedOnDeviceLlm: false,
        elapsed: Duration.zero,
      );
    }
    final corrected = _offlineHeuristicProofread(cleanInput, mode);
    stopwatch.stop();
    return ProofreadResult(
      originalText: text,
      correctedText: corrected,
      usedOnDeviceLlm: false,
      elapsed: stopwatch.elapsed,
    );
  }

  /// Counts changed words between original and corrected text for live issue badges.
  static int countChanges(String original, String corrected) {
    final cleanOrig = original.trim();
    final cleanCorr = corrected.trim();
    if (cleanOrig.isEmpty || cleanOrig == cleanCorr) return 0;
    final origWords = cleanOrig.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final corrWords = cleanCorr.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    var diffs = (origWords.length - corrWords.length).abs();
    final minLen = origWords.length < corrWords.length ? origWords.length : corrWords.length;
    for (var i = 0; i < minLen; i++) {
      if (origWords[i] != corrWords[i]) diffs++;
    }
    return diffs < 1 ? 1 : diffs;
  }

  /// Fixes text using on-device LLM if available, or offline rules engine.
  static Future<ProofreadResult> correctText({
    required String text,
    required CorrectionMode mode,
    required bool preferOnDeviceLlm,
  }) async {
    final stopwatch = Stopwatch()..start();
    final cleanInput = text.trim();
    if (cleanInput.isEmpty) {
      return ProofreadResult(
        originalText: text,
        correctedText: text,
        usedOnDeviceLlm: false,
        elapsed: Duration.zero,
      );
    }

    if (preferOnDeviceLlm) {
      final isLoaded = await LlmChannel.isModelLoaded();
      if (isLoaded) {
        try {
          final prompt = _buildGemmaPrompt(cleanInput, mode);
          final rawOutput = await LlmChannel.generate(prompt);
          final cleaned = _sanitizeModelOutput(rawOutput);
          stopwatch.stop();
          return ProofreadResult(
            originalText: text,
            correctedText: cleaned.isNotEmpty ? cleaned : cleanInput,
            usedOnDeviceLlm: true,
            elapsed: stopwatch.elapsed,
          );
        } catch (_) {
          // Fallback to local heuristic engine if LLM throws error
        }
      }
    }

    // High-performance built-in offline engine
    final corrected = _offlineHeuristicProofread(cleanInput, mode);
    stopwatch.stop();
    return ProofreadResult(
      originalText: text,
      correctedText: corrected,
      usedOnDeviceLlm: false,
      elapsed: stopwatch.elapsed,
    );
  }

  static String _buildGemmaPrompt(String input, CorrectionMode mode) {
    String instruction;
    switch (mode) {
      case CorrectionMode.grammar:
        instruction = 'Fix all grammatical mistakes, spelling errors, and punctuation. Maintain original meaning.';
        break;
      case CorrectionMode.professional:
        instruction = 'Rewrite professionally for a corporate context. Enhance vocabulary, eliminate colloquialisms.';
        break;
      case CorrectionMode.concise:
        instruction = 'Make this text as concise and punchy as possible. Cut all filler and redundancies.';
        break;
      case CorrectionMode.casual:
        instruction = 'Make this sound friendly, authentic, and naturally conversational.';
        break;
    }

    return '<|im_start|>user\n'
        'You are an expert writing and proofreading assistant. $instruction\n'
        'Output strictly the corrected text. Do NOT add preamble, quotes, explanations, or notes.\n\n'
        'Text:\n"""\n$input\n"""<|im_end|>\n'
        '<|im_start|>assistant\n';
  }

  static String _sanitizeModelOutput(String raw) {
    var out = raw.replaceAll('<|im_end|>', '').replaceAll('<|endoftext|>', '').trim();
    // Strip leading/trailing quotes if the model wrapped the result
    if ((out.startsWith('"') && out.endsWith('"')) || (out.startsWith('\'') && out.endsWith('\''))) {
      if (out.length >= 2) {
        out = out.substring(1, out.length - 1).trim();
      }
    }
    // Strip common AI preambles if present
    final preambles = [
      RegExp(r'^(Here is the corrected (version|text):\s*)', caseSensitive: false),
      RegExp(r'^(Corrected text:\s*)', caseSensitive: false),
      RegExp(r'^(Correction:\s*)', caseSensitive: false),
    ];
    for (final r in preambles) {
      out = out.replaceFirst(r, '');
    }
    return out.trim();
  }

  /// Fast zero-latency rule-based proofreading engine
  static String _offlineHeuristicProofread(String input, CorrectionMode mode) {
    var text = input;

    // 1. Common English confusion pairs & typos
    final replacements = <Pattern, String>{
      RegExp(r'\b(their|there)\s+(going to|able to|planning to)\b', caseSensitive: false): "they're \$2",
      RegExp(r'\b(your)\s+(welcome|right|wrong|mistaken|correct)\b', caseSensitive: false): "you're \$2",
      RegExp(r'\bcould\s+of\b', caseSensitive: false): 'could have',
      RegExp(r'\bwould\s+of\b', caseSensitive: false): 'would have',
      RegExp(r'\bshould\s+of\b', caseSensitive: false): 'should have',
      RegExp(r'\balot\b', caseSensitive: false): 'a lot',
      RegExp(r'\bdefinately\b', caseSensitive: false): 'definitely',
      RegExp(r'\bseperate\b', caseSensitive: false): 'separate',
      RegExp(r'\boccured\b', caseSensitive: false): 'occurred',
      RegExp(r'\buntill\b', caseSensitive: false): 'until',
      RegExp(r'\baccomodate\b', caseSensitive: false): 'accommodate',
      RegExp(r'\brecieve\b', caseSensitive: false): 'receive',
      RegExp(r'\bacheive\b', caseSensitive: false): 'achieve',
      RegExp(r'\bloose\s+(the|a|an|my|your|his|her|their|our|control|focus|hope)\b', caseSensitive: false): 'lose \$1',
      RegExp(r'\bto\s+much\b', caseSensitive: false): 'too much',
      RegExp(r'\bto\s+many\b', caseSensitive: false): 'too many',
      RegExp(r'\ban\s+([bcdfghjklmnpqrstvwxyz]\w+)', caseSensitive: false): 'a \$1',
      RegExp(r'\ba\s+([aeio]\w+)', caseSensitive: false): 'an \$1',
    };

    replacements.forEach((pattern, value) {
      text = text.replaceAllMapped(pattern, (match) {
        final replacement = value.replaceAllMapped(RegExp(r'\$(\d+)'), (subMatch) {
          final groupIndex = int.parse(subMatch.group(1)!);
          return match.group(groupIndex) ?? '';
        });
        // Match case of first character
        if (match.group(0)!.isNotEmpty && match.group(0)![0] == match.group(0)![0].toUpperCase()) {
          return replacement.isNotEmpty ? replacement[0].toUpperCase() + replacement.substring(1) : replacement;
        }
        return replacement;
      });
    });

    // 2. Remove duplicate words (e.g. "the the")
    text = text.replaceAllMapped(RegExp(r'\b(\w+)\s+\1\b', caseSensitive: false), (m) => m.group(1)!);

    // 3. Fix standalone lowercase "i"
    text = text.replaceAllMapped(RegExp(r'(\s|^)i(\s|[.,!?;:]|$)'), (m) => '${m.group(1)}I${m.group(2)}');

    // 4. Fix space before punctuation & double spaces
    text = text.replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1');
    text = text.replaceAll(RegExp(r' +'), ' ');

    // 5. Ensure capital letter at start of sentences
    text = text.replaceAllMapped(RegExp(r'(^|[.!?]\s+)([a-z])'), (m) {
      return '${m.group(1)}${m.group(2)!.toUpperCase()}';
    });

    // 6. Ensure ending punctuation
    if (text.isNotEmpty && !RegExp(r'[.!?]$').hasMatch(text)) {
      text = '$text.';
    }

    // 7. Mode-specific adjustments
    if (mode == CorrectionMode.concise) {
      text = text
          .replaceAll(RegExp(r'\bin order to\b', caseSensitive: false), 'to')
          .replaceAll(RegExp(r'\bdue to the fact that\b', caseSensitive: false), 'because')
          .replaceAll(RegExp(r'\bat this point in time\b', caseSensitive: false), 'now')
          .replaceAll(RegExp(r'\bneedless to say\b,?', caseSensitive: false), '');
    } else if (mode == CorrectionMode.professional) {
      text = text
          .replaceAll(RegExp(r"\bdon't\b", caseSensitive: false), 'do not')
          .replaceAll(RegExp(r"\bcan't\b", caseSensitive: false), 'cannot')
          .replaceAll(RegExp(r"\bwon't\b", caseSensitive: false), 'will not')
          .replaceAll(RegExp(r'\bgonna\b', caseSensitive: false), 'going to')
          .replaceAll(RegExp(r'\bwanna\b', caseSensitive: false), 'want to');
    }

    return text.replaceAll(RegExp(r' +'), ' ').trim();
  }
}
