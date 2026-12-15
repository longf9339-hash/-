"""Build offline examples from pinned JMdict curated examples and Tatoeba direct links."""
import bz2, collections, hashlib, json, pathlib, re, sqlite3, time, urllib.request
ROOT=pathlib.Path(__file__).resolve().parents[1]
REV='04014e06019fc9d4af76e6dbb64ec709fe863c4d'
JLD='https://raw.githubusercontent.com/jkindrix/japanese-language-data/'+REV+'/'
EXPORT='https://downloads.tatoeba.org/exports/'
manifest={}
def fetch(url):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'KotobaNote open data builder'}),timeout=150) as r:
                data=r.read()
            manifest[url]=hashlib.sha256(data).hexdigest()
            return data
        except Exception:
            if attempt==2: raise
            time.sleep(5*(attempt+1))
def rows(path,compressed=True):
    data=fetch(EXPORT+path)
    if compressed:data=bz2.decompress(data)
    for line in data.decode('utf-8').splitlines():
        yield line.split('\t')
def sentences(lang):
    return {r[0]:(r[2],r[3] if len(r)>3 and r[3]!=r'\N' else '') for r in rows('per_language/'+lang+'/'+lang+'_sentences_detailed.tsv.bz2') if len(r)>=3 and r[1]==lang}
def hira(s):
    return ''.join(chr(ord(c)-96) if 'ァ'<=c<='ヶ' else c for c in s)
def main():
    words=json.loads(fetch(JLD+'data/core/words.json'))['words']
    jp=sentences('jpn'); zh=sentences('cmn')
    links=collections.defaultdict(set)
    for r in rows('per_language/jpn/jpn-cmn_links.tsv.bz2'):
        if len(r)>=2:
            a,b=r[:2]
            if a in jp and b in zh:links[a].add(b)
            elif b in jp and a in zh:links[b].add(a)
    if len(links)<1000:raise RuntimeError('Unexpected Japanese-Chinese link count: '+str(len(links)))
    def chinese(sid):
        ids=sorted(links.get(sid,()),key=lambda i:(len(zh[i][0]),int(i)))
        return (ids[0],*zh[ids[0]]) if ids else ('','','')
    with sqlite3.connect(ROOT/'assets'/'dictionary.sqlite') as db:
        db.executescript('DROP TABLE IF EXISTS example_links; DROP TABLE IF EXISTS example_sentences; CREATE TABLE example_sentences(id TEXT PRIMARY KEY, japanese TEXT NOT NULL, chinese TEXT, english TEXT, ja_author TEXT, zh_id TEXT, zh_author TEXT); CREATE TABLE example_links(entry_id INTEGER, sentence_id TEXT, surface TEXT, sense TEXT, curated INTEGER, PRIMARY KEY(entry_id,sentence_id));')
        entry_rows={str(sid):(rid,word,reading or '') for rid,sid,word,reading in db.execute("SELECT rowid,source_id,word,reading FROM entries WHERE source_id<>''")}
        by_form=collections.defaultdict(set)
        for form,rid in db.execute('SELECT form,entry_id FROM forms'):
            by_form[form].add(rid)
        readings={rid:{hira(r.strip()) for r in reading.split(' / ') if r.strip()} for rid,reading in db.execute('SELECT rowid,reading FROM entries') if reading}
        stored={}
        def insert(rid,sid,japanese,english,surface,sense,curated):
            if sid in stored and stored[sid]!=japanese:return
            stored[sid]=japanese
            # Never attach a current translation to an older, edited Japanese sentence.
            same=sid in jp and jp[sid][0]==japanese
            zid,cn,ca=chinese(sid) if same else ('','','')
            ja=jp[sid][1] if same else ''
            db.execute('INSERT INTO example_sentences VALUES(?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET english=CASE WHEN example_sentences.english="" THEN excluded.english ELSE example_sentences.english END',(sid,japanese,cn,english,ja,zid,ca))
            db.execute('INSERT OR IGNORE INTO example_links VALUES(?,?,?,?,?)',(rid,sid,surface,sense,curated))
        for w in words:
            entry=entry_rows.get(str(w['id']))
            if not entry:continue
            rid,word,reading=entry
            forms={x['text'] for x in w.get('kanji',[])+w.get('kana',[])}
            if word not in forms and not forms.intersection(reading.split(' / ')):continue
            for sense in w.get('sense',[]):
                gloss='; '.join(x['text'] for x in sense.get('gloss',[]) if x.get('lang')=='eng')[:240]
                for ex in sense.get('examples',[]):
                    sid=ex.get('sentence_id','').removeprefix('tatoeba-')
                    if sid.isdigit() and ex.get('japanese'):
                        insert(rid,sid,ex['japanese'],ex.get('english') or '',ex.get('word_form') or word,gloss,1)
        curated=db.execute('SELECT count(*) FROM example_links').fetchone()[0]
        if curated<5000:raise RuntimeError('Unexpected curated example match count: '+str(curated))
        # Tanaka B-line indices explicitly identify dictionary form, optional
        # reading, sense and inflected surface. Only unique dictionary matches.
        token=re.compile(r'^([^\s(\[{~]+)(?:\(([^)]*)\))?(?:\[(\d+)\])?(?:\{([^}]*)\})?~?$')
        counts=collections.Counter()
        for r in rows('jpn_indices.csv',False):
            if len(r)<3 or r[0] not in links or r[0] not in jp:continue
            sid=r[0]; japanese=jp[sid][0]
            for term in r[2].split():
                m=token.fullmatch(term)
                if not m:continue
                base,reading,_,surface=m.groups()
                surface=surface or base
                if len(base)<2 or surface not in japanese:continue
                candidates=by_form.get(base,set())
                if reading:candidates={i for i in candidates if hira(reading) in readings.get(i,set())}
                if len(candidates)!=1:continue
                rid=next(iter(candidates))
                if counts[rid]>=30:continue
                insert(rid,sid,japanese,'',surface,'',0)
                counts[rid]+=1
        # OpenJLPT supplements editor-linked examples with reviewed dictionary-form links.
        # The same source_id and spelling/reading must agree before linking.
        openjlpt='https://raw.githubusercontent.com/evanclan/OpenJLPT/0d1d3410bec90bd4098a7c72de820543cb4f707c/'
        added=0
        for level in ('n5','n4','n3','n2','n1'):
            for r in json.loads(fetch(openjlpt+'data/json/vocab/'+level+'.json')):
                entry=entry_rows.get(str(r.get('jmdict_id','')))
                if not entry:continue
                rid,word,reading=entry
                if rid not in by_form.get(r.get('word',''),set()) or hira(r.get('reading','')) not in readings.get(rid,set()):continue
                if r.get('level') in {'N1','N2','N3','N4','N5'}:
                    db.execute("UPDATE entries SET jlpt=? WHERE rowid=? AND (jlpt IS NULL OR jlpt='')",(r['level'],rid))
                for ex in r.get('examples',[]):
                    sid=str(ex.get('tatoeba_id',''))
                    ja=ex.get('ja','')
                    if sid.isdigit() and ja:
                        insert(rid,sid,ja,ex.get('en') or '',r.get('word',''),'',1)
                        added+=1
        print('OpenJLPT matched example candidates:',added)
        db.execute('CREATE INDEX example_sentence_lookup ON example_links(entry_id,curated)')
        total=db.execute('SELECT count(*) FROM example_sentences').fetchone()[0]
        bilingual=db.execute("SELECT count(*) FROM example_sentences WHERE chinese<>''").fetchone()[0]
        if bilingual<100:raise RuntimeError('Unexpected bilingual example count: '+str(bilingual))
        print(f'Examples: {total} unique sentences; {curated} curated links; {bilingual} Chinese translations')
    target=ROOT/'assets'/'learning'
    (target/'EXAMPLE_SOURCES.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    (target/'ATTRIBUTION.md').write_bytes(fetch(JLD+'ATTRIBUTION.md'))
    (target/'OPENJLPT_NOTICE.md').write_bytes(fetch(openjlpt+'NOTICE.md'))
    (target/'OPENJLPT_LICENSE.txt').write_bytes(fetch(openjlpt+'LICENSE'))
if __name__=='__main__':main()
