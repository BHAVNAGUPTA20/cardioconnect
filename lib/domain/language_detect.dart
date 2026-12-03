// Script-based language check for free text.
//
// Hindi, Garhwali and Kumaoni all use Devanagari and share a lot of
// vocabulary, so a deterministic method cannot reliably tell them apart. We
// therefore never guess between them. We only detect the SCRIPT, and if it
// conflicts with the selected language we ask the patient to confirm.

import 'models.dart';

enum ScriptGuess { latin, devanagari, mixed, unknown }

ScriptGuess detectScript(String text) {
  var deva = 0, latin = 0;
  for (final r in text.runes) {
    if (r >= 0x0900 && r <= 0x097F) {
      deva++;
    } else if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
      latin++;
    }
  }
  final total = deva + latin;
  if (total < 3) return ScriptGuess.unknown;
  if (deva / total >= 0.8) return ScriptGuess.devanagari;
  if (latin / total >= 0.8) return ScriptGuess.latin;
  return ScriptGuess.mixed;
}

/// Result of checking free text against the language the patient selected.
enum LanguageCheck { consistent, askToConfirm }

/// Rules:
///  * Latin text with English selected: consistent.
///  * Devanagari text with Hindi, Garhwali or Kumaoni selected: consistent
///    (we trust the patient's selection; we cannot distinguish these).
///  * Anything else (Latin text with an Indian language selected, which may
///    be romanised Hindi; Devanagari with English; mixed; too short): ask the
///    patient to confirm which language they want replies in.
LanguageCheck checkLanguage(String text, AppLanguage selected) {
  final s = detectScript(text);
  if (s == ScriptGuess.latin && selected == AppLanguage.en) {
    return LanguageCheck.consistent;
  }
  if (s == ScriptGuess.devanagari && selected.usesDevanagari) {
    return LanguageCheck.consistent;
  }
  return LanguageCheck.askToConfirm;
}
