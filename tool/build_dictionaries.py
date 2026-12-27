"""Boils the Wiktionary extracts of kaikki.org down to what the app needs.

    python tool/build_dictionaries.py <folder with the raw files> <out folder>

Each output line is JSON: [word, reading, [[gloss, ...], ...]], gzipped.
Raw files (download once):
  es.jsonl  https://kaikki.org/dewiktionary/Spanisch/kaikki.org-dictionary-Spanisch.jsonl
  en.jsonl  https://kaikki.org/dewiktionary/Englisch/kaikki.org-dictionary-Englisch.jsonl
  ko.jsonl  https://kaikki.org/dictionary/Korean/kaikki.org-dictionary-Korean.jsonl
The text is Wiktionary's, CC BY-SA 4.0, and so are the built files.
"""

import gzip
import json
import sys

MAX_SENSES = 4
MAX_GLOSS = 160


def entries(path):
    found = {}
    with open(path, encoding='utf-8') as raw:
        for line in raw:
            item = json.loads(line)
            word = item.get('word', '').strip()
            if not word or len(word) > 40 or item.get('pos') == 'name':
                continue
            senses = []
            for sense in item.get('senses', []):
                # Inflected forms would bury the words themselves.
                if 'form_of' in sense or 'form-of' in sense.get('tags', []):
                    continue
                glosses = [g.strip()[:MAX_GLOSS] for g in sense.get('glosses', [])]
                if glosses and glosses[-1]:
                    senses.append([glosses[-1]])
            if not senses:
                continue
            romanization = next(
                (f['form'] for f in item.get('forms', [])
                 if 'romanization' in f.get('tags', [])),
                '',
            )
            reading, known = found.setdefault(word, (romanization, []))
            known.extend(s for s in senses if s not in known)
    for word, (reading, senses) in found.items():
        yield [word, reading, senses[:MAX_SENSES]]


def main(source, target):
    for code in ('es', 'en', 'ko'):
        count = 0
        out = f'{target}/dictionary-{code}.jsonl.gz'
        with gzip.open(out, 'wt', encoding='utf-8', newline='\n') as packed:
            for entry in entries(f'{source}/{code}.jsonl'):
                packed.write(json.dumps(entry, ensure_ascii=False) + '\n')
                count += 1
        print(code, count)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
