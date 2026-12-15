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
    with sqlite3.connect(ROOT/'assets'/'dictionary.sqlite') as db:
        db.execute('CREATE TABLE IF NOT EXISTS ruby_data (word TEXT,reading TEXT,segments TEXT)')
        db.executemany('INSERT INTO ruby_data VALUES(?,?,?)',((r['text'],r['reading'],json.dumps(r['segments'],ensure_ascii=False)) for r in furigana['entries']))
        db.execute('CREATE INDEX IF NOT EXISTS ruby_word ON ruby_data(word)')
    (target/'LICENSE.txt').write_bytes(download('LICENSE'))
    print('Prepared grammar and furigana from Japanese Language Data '+REV)
if __name__=='__main__':main()
