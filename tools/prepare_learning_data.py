"""Fetch a pinned subset of Japanese Language Data with its notices."""
import json,pathlib,urllib.request,sqlite3
ROOT=pathlib.Path(__file__).resolve().parents[1]
REV='04014e06019fc9d4af76e6dbb64ec709fe863c4d'
BASE='https://raw.githubusercontent.com/jkindrix/japanese-language-data/'+REV+'/'
def download(path):
    with urllib.request.urlopen(BASE+path,timeout=120) as r:return r.read()
def main():
    target=ROOT/'assets'/'learning'
    target.mkdir(parents=True,exist_ok=True)
    grammar=json.loads(download('data/grammar/grammar.json'))
    if len(grammar.get('grammar_points',[]))<500:raise RuntimeError('Unexpected grammar dataset')
    (target/'grammar.json').write_text(json.dumps(grammar,ensure_ascii=False),encoding='utf-8')
    furigana=json.loads(download('data/enrichment/furigana.json'))
    if len(furigana.get('entries',[]))<20000:raise RuntimeError('Unexpected furigana dataset')
    jlpt=json.loads(download('data/enrichment/jlpt-classifications.json'))
    pitch=json.loads(download('data/enrichment/pitch-accent.json'))
    if len(jlpt.get('classifications',[]))<10000:raise RuntimeError('Unexpected JLPT dataset')
    if len(pitch.get('entries',[]))<100000:raise RuntimeError('Unexpected Kanjium pitch dataset')
    def hira(text):
        return ''.join(chr(ord(c)-96) if 'ァ'<=c<='ヶ' else c for c in text)
    with sqlite3.connect(ROOT/'assets'/'dictionary.sqlite') as db:
        db.execute('CREATE TABLE IF NOT EXISTS ruby_data (word TEXT,reading TEXT,segments TEXT)')
        db.executemany('INSERT INTO ruby_data VALUES(?,?,?)',((r['text'],r['reading'],json.dumps(r['segments'],ensure_ascii=False)) for r in furigana['entries']))
        db.execute('CREATE INDEX IF NOT EXISTS ruby_word ON ruby_data(word)')
        db.executescript('DROP TABLE IF EXISTS pitch_accent; CREATE TABLE pitch_accent(word TEXT, reading TEXT, positions TEXT, PRIMARY KEY(word,reading));')
        accents={}
        for r in pitch['entries']:
            word=r.get('word','');reading=hira(r.get('reading',''))
            values={n for n in r.get('pitch_positions',[]) if isinstance(n,int) and 0<=n<=100}
            if word and reading and values:accents.setdefault((word,reading),set()).update(values)
        db.executemany('INSERT INTO pitch_accent VALUES(?,?,?)',((word,reading,json.dumps(sorted(values))) for (word,reading),values in accents.items()))
        # Only assign a reference level if the JMdict ID and surface both match.
        # Conflicting assignments are left unchanged rather than guessed.
        levels={}
        for r in jlpt['classifications']:
            if r.get('kind')!='vocab' or not r.get('jmdict_seq') or r.get('level') not in {'N1','N2','N3','N4','N5'}:continue
            key=str(r['jmdict_seq'])
            levels.setdefault(key,set()).add(r['level'])
        matched=0
        for r in jlpt['classifications']:
            key=str(r.get('jmdict_seq',''))
            if r.get('kind')!='vocab' or len(levels.get(key,()))!=1 or not r.get('text'):continue
            level=next(iter(levels[key]))
            result=db.execute("UPDATE entries SET jlpt=? WHERE source_id=? AND EXISTS(SELECT 1 FROM forms f WHERE f.entry_id=entries.rowid AND f.form=?)",(level,key,r['text']))
            matched+=result.rowcount
        if matched<1000:raise RuntimeError('Unexpected JLPT match count: '+str(matched))
        print(f'Kanjium: {len(accents)} word/reading pairs; JLPT: {matched} matched vocabulary rows')

    (target/'LICENSE.txt').write_bytes(download('LICENSE'))
    print('Prepared grammar and furigana from Japanese Language Data '+REV)
if __name__=='__main__':main()
