"""Build a licensed offline dictionary from a pinned JMdict release."""
import hashlib, io, json, pathlib, re, sqlite3, urllib.request, zipfile

ROOT=pathlib.Path(__file__).resolve().parents[1]
VERSION="3.6.2+20261208010459"
NAME=f"jmdict-eng-{VERSION}.json.zip"
URL=f"https://github.com/scriptin/jmdict-simplified/releases/download/{VERSION}/{NAME}"
SHA="7588faf8783b5b99f3b8da6c0e2a6219038e38369081c36a25c81b1a58bbfa32"
def load():
    with urllib.request.urlopen(URL,timeout=180) as response:
        raw=response.read(30*1024*1024)
    if hashlib.sha256(raw).hexdigest()!=SHA: raise RuntimeError("JMdict checksum mismatch")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=[n for n in z.namelist() if n.endswith(".json") and not n.startswith("__MACOSX")]
        if len(names)!=1: raise RuntimeError("unexpected JMdict ZIP")
        return json.loads(z.read(names[0]))["words"]

def main():
    target=ROOT/"assets"/"dictionary.sqlite"
    target.parent.mkdir(exist_ok=True)
    if target.exists(): target.unlink()
    with sqlite3.connect(target) as db:
        db.executescript("CREATE TABLE entries (word TEXT, reading TEXT, meaning TEXT, origin TEXT); CREATE TABLE forms (form TEXT, entry_id INTEGER);")
        for e in load():
            kanji=[x["text"] for x in e.get("kanji",[])]
            kana=[x["text"] for x in e.get("kana",[])]
            forms=list(dict.fromkeys(kanji+kana))
            if not forms: continue
            senses=[]
            for s in e.get("sense",[]):
                gloss=[g["text"] for g in s.get("gloss",[]) if g.get("lang","eng")=="eng"]
                if gloss:
                    pos=", ".join(s.get("partOfSpeech",[]))
                    senses.append(("["+pos+"] " if pos else "")+"; ".join(gloss))
            if not senses: continue
            row=db.execute("INSERT INTO entries VALUES (?,?,?,?)",(forms[0]," / ".join(kana),"\n".join(f"{i+1}. {s}" for i,s in enumerate(senses)),"JMdict · English · CC BY-SA 4.0"))
            db.executemany("INSERT INTO forms VALUES (?,?)",((f,row.lastrowid) for f in forms))
        starter=json.loads((ROOT/"assets"/"starter_zh.json").read_text(encoding="utf-8"))
        for word, reading, meaning in starter:
            row=db.execute("INSERT INTO entries VALUES (?,?,?,?)",(word,reading,meaning,"KotobaNote 中文基础词库"))
            db.executemany("INSERT INTO forms VALUES (?,?)",((f,row.lastrowid) for f in set((word,reading)) if f))
        db.execute("CREATE INDEX forms_lookup ON forms(form)")
        count=db.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
        if count<200000: raise RuntimeError("unexpected dictionary size")
        db.execute("PRAGMA user_version=3")
        print(f"Built {count} dictionary entries")
if __name__=="__main__": main()
