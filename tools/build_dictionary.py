"""Build the offline Japanese-Chinese starter dictionary."""
import json, pathlib, sqlite3
ROOT=pathlib.Path(__file__).resolve().parents[1]
def main():
    target=ROOT/"assets"/"dictionary.sqlite"
    target.parent.mkdir(exist_ok=True)
    if target.exists(): target.unlink()
    with sqlite3.connect(target) as db:
        db.executescript("CREATE TABLE entries (word TEXT, reading TEXT, meaning TEXT, origin TEXT); CREATE TABLE forms (form TEXT, entry_id INTEGER);")
        starter=json.loads((ROOT/"assets"/"starter_zh.json").read_text(encoding="utf-8"))
        for word, reading, meaning in starter:
            row=db.execute("INSERT INTO entries VALUES (?,?,?,?)",(word,reading,meaning,"KotobaNote 中文基础词库"))
            db.executemany("INSERT INTO forms VALUES (?,?)",((f,row.lastrowid) for f in set((word,reading)) if f))
        db.execute("CREATE INDEX forms_lookup ON forms(form)")
        count=db.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
        if count<1: raise RuntimeError("unexpected dictionary size")
        db.execute("PRAGMA user_version=4")
        print(f"Built {count} dictionary entries")
if __name__=="__main__": main()
