KotobaNote offline dictionary v6
Source: https://github.com/tomoshi-app/tomoshi-dict-data/releases/tag/v2026-11-16
Modifications: simplified Chinese glosses flattened, surface forms reindexed, selected Japanese/Chinese enrichment tables preserved. Derived data is distributed under the corresponding original table license. No Tomoshi endorsement. Examples from Tomoshi are not included.

# Notices and Attribution

## JMdict / KANJIDIC2 (EDRDG)

This data package uses the JMdict and KANJIDIC2 dictionary files. These files
are the property of the **Electronic Dictionary Research and Development
Group** (EDRDG), and are used in conformance with the Group's licence
(CC BY-SA 4.0). See https://www.edrdg.org/edrdg/licence.html

The JMdict/KANJIDIC2-derived content in this package has been modified: the
XML sources are restructured into SQLite, example sentences are removed, and
derived layers (Japanese definitions, Chinese gloss translations, Chinese
translations of JMdict sense notes, kanji
variant/contrast/synonym/transitivity notes in Chinese and English,
English→Japanese word-choice cards, frequency rankings, Chinese kanji glosses)
have been added by Y1Z with LLM assistance, using the upstream gloss text as
input. These derived layers are © Y1Z and are licensed under the same
CC BY-SA 4.0 terms.

## Japanese Wiktionary

Part of the Japanese definitions (`jpn_defs`, `source = "wiktionary"`) come
from the **Japanese-language Wiktionary** (CC BY-SA), extracted via the
Wiktextract project at kaikki.org. © Wiktionary contributors.

## KanjiVG

Stroke-order data (`kanji_strokes`) comes from **KanjiVG**, © Ulrich Apel,
licensed under CC BY-SA 3.0. https://kanjivg.tagaini.net/
The SVG sources have been converted to a stroke-path table.

## JLPT level estimates

`vocab_jlpt` derives from Jonathan Waller's JLPT Resources (CC BY,
tanos.co.uk), as curated by the stephenmk/yomitan-jlpt-vocab project
(CC BY-SA 4.0). The JLPT has published no official vocabulary lists since
2010 — **all N1–N5 labels are community estimates, not official data.**

## Trademark

"Tomoshi" and the Tomoshi logo are brand identifiers of the Tomoshi project
(Y1Z) and are not covered by any of the licenses above.


# Licensing

This repository distributes a database whose tables carry **different
licenses**. The authoritative per-table record is the `table_licenses` table
inside `tomoshi-dict-open.db`; this file summarizes it.

## CC BY-SA 4.0

All tables except `kanji_strokes` are licensed under the
**Creative Commons Attribution-ShareAlike 4.0 International** license:
https://creativecommons.org/licenses/by-sa/4.0/legalcode

| Tables | Upstream / rights holders |
|---|---|
| `entries`, `forms`, `freq_rank`, `kanji_words`, `verb_pairs` | JMdict © Electronic Dictionary Research and Development Group (EDRDG); derivations © Y1Z |
| `jpn_defs` | Japanese Wiktionary contributors (CC BY-SA, via kaikki.org Wiktextract) + JMdict-derived LLM definitions © Y1Z |
| `zh_defs`, `zh_variant_note`, `cn_contrast`, `word_relations_analysis`, `verb_pairs_note` (and `_zhtw` / `_en` variants) | JMdict-derived content © Y1Z |
| `kanji` | KANJIDIC2 © EDRDG |
| `kanji_gloss` (and `_zhtw`) | KANJIDIC2-derived content © Y1Z |
| `vocab_jlpt` | Jonathan Waller's JLPT Resources (CC BY), via stephenmk/yomitan-jlpt-vocab (CC BY-SA 4.0) |

## CC BY-SA 3.0

| Tables | Upstream / rights holders |
|---|---|
| `kanji_strokes` | KanjiVG © Ulrich Apel — https://kanjivg.tagaini.net/ |

License text: https://creativecommons.org/licenses/by-sa/3.0/legalcode

## Not licensed by this repository

The name **"Tomoshi"**, its logo and other brand identifiers. The Tomoshi
application itself and its proprietary data layers are distributed separately
under their own terms (see https://tomoshi.app/terms/).


KanaKit: MIT, https://github.com/jeroen-meijer/kana_kit
Dart FSRS: MIT, https://github.com/open-spaced-repetition/dart-fsrs

Kuromoji 1.0.3 © Lexedia (MIT): https://github.com/Lexedia/kuromoji/tree/1.0.3 . IPADIC resources are from the upstream dict directory; the build preserves accompanying notices. Flutter asset loader adapted for mobile. Japanese Language Data © Justin Kindrix and contributors (CC BY-SA 4.0), revision 04014e06019fc9d4af76e6dbb64ec709fe863c4d: https://github.com/jkindrix/japanese-language-data . Grammar entries are unreviewed drafts in English; furigana alignment comes from Doublevil JmdictFurigana / EDRDG. Grammar JSON repackaged; ruby alignments imported into SQLite. Full source license included at assets/learning/LICENSE.txt.
https://creativecommons.org/licenses/by-sa/4.0/
https://github.com/Doublevil/JmdictFurigana

## Offline example sentences (v0.4.8)
Tatoeba Project (https://tatoeba.org/) and individual contributors, CC BY 2.0 France (https://creativecommons.org/licenses/by/2.0/fr/); CC0 subset. Sentence IDs and contributor names when available are preserved, with source links on each example. Curated example/word links from Japanese Language Data (https://github.com/jkindrix/japanese-language-data), pinned revision 04014e06019fc9d4af76e6dbb64ec709fe863c4d, CC BY-SA 4.0, and JMdict editors / EDRDG (https://www.edrdg.org/edrdg/licence.html). Additional direct Japanese–Mandarin links and Japanese indices from https://downloads.tatoeba.org/exports/; converted into SQLite with conservative dictionary matching. No Tomoshi proprietary example translations are used. Machine translations are separately labeled. Full upstream attribution and input SHA-256 manifest bundled under assets/learning/. The supplementary derived index is CC BY-SA 4.0.

Kanjium pitch accent data: © mifunetoshiro and contributors, CC BY-SA 4.0, https://github.com/mifunetoshiro/kanjium . JLPT classifications: Jonathan Waller JLPT Resources (CC-BY), http://www.tanos.co.uk/jlpt/ ; vocabulary distribution via https://github.com/stephenmk/yomitan-jlpt-vocab (CC BY-SA 4.0). Both obtained via pinned Japanese Language Data; normalized readings, grouped pitch values, and matched JLPT levels to JMdict IDs and verified surface forms. Classification is not official. License https://creativecommons.org/licenses/by-sa/4.0/ ; full attribution in assets/learning/LICENSE.txt.
