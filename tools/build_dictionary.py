"""Build Chinese-only offline dictionary from pinned Tomoshi open data."""
import hashlib,json,pathlib,sqlite3,subprocess,tempfile,urllib.request,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
URL="https://github.com/tomoshi-app/tomoshi-dict-data/releases/download/v2026-11-16/tomoshi-dict-open.db.zst"
SHA="793d26a8963bff8b4dc39e83190d6f1608449f25aa5a8b5f9163c44e8c39b684"
def strings(v):
    if isinstance(v,str): return [v] if any('\u3400'<=c<='\u9fff' for c in v) else []
    if isinstance(v,list): return [s for x in v for s in strings(x)]
    if isinstance(v,dict): return [s for x in v.values() for s in strings(x)]
    return []
def main():
    target=ROOT/"assets"/"dictionary.sqlite"
    target.parent.mkdir(exist_ok=True)
    if target.exists(): target.unlink()
    with tempfile.TemporaryDirectory() as tmp:
        compressed=pathlib.Path(tmp)/"source.zst"
        raw=pathlib.Path(tmp)/"source.db"
        urllib.request.urlretrieve(URL,compressed)
        if hashlib.sha256(compressed.read_bytes()).hexdigest()!=SHA: raise RuntimeError("Tomoshi checksum mismatch")
        subprocess.check_call([sys.executable,"-m","pip","install","zstandard"])
        import zstandard
        with compressed.open("rb") as a,raw.open("wb") as b: zstandard.ZstdDecompressor().copy_stream(a,b)
        with sqlite3.connect(raw) as src,sqlite3.connect(target) as db:
            src.row_factory=sqlite3.Row
            db.executescript("CREATE TABLE entries (word TEXT, reading TEXT, meaning TEXT, origin TEXT, source_id TEXT, pos TEXT, jlpt TEXT, priority TEXT, extra TEXT); CREATE TABLE forms (form TEXT, entry_id INTEGER);")
            def columns(table): return [r[1] for r in src.execute("PRAGMA table_info("+table+")")]
            def pick(cols, options): return next((x for x in options if x in cols),None)
            ec=columns("entries"); fc=columns("forms"); zc=columns("zh_defs")
            print("Source schema:",ec,fc,zc)
            eid=pick(ec,["id","entry_id","seq"]); zid=pick(zc,["entry_id","id","seq"]); fid=pick(fc,["entry_id","id","seq"])
            form=pick(fc,["form","text","surface","word"]); zd=pick(zc,["data","json","definition","gloss"])
            if not all([eid,zid,fid,form,zd]): raise RuntimeError("Unsupported Tomoshi schema")
            forms={}
            for r in src.execute(f'SELECT "{fid}","{form}" FROM forms'):
                forms.setdefault(r[0],[]).append(str(r[1]))
            seen=set()
            def add(word,reading,meaning,origin,variants,source_id='',meta=None):
                meta=meta or {}
                row=db.execute("INSERT INTO entries VALUES (?,?,?,?,?,?,?,?,?)",(word,reading,meaning,origin,str(source_id),meta.get('pos',''),meta.get('jlpt',''),meta.get('priority',''),meta.get('extra','')))
                db.executemany("INSERT INTO forms VALUES (?,?)",((f,row.lastrowid) for f in dict.fromkeys(variants) if f))
                seen.update(variants)
            def values(obj, keys):
                result=[]
                def walk(x):
                    if isinstance(x,dict):
                        for k,v in x.items():
                            if k.lower() in keys:
                                if isinstance(v,str): result.append(v)
                                elif isinstance(v,list): result.extend(y for y in v if isinstance(y,str))
                                elif isinstance(v,int): result.append(str(v))
                            else: walk(v)
                    elif isinstance(x,list):
                        for v in x: walk(v)
                walk(obj)
                return '；'.join(dict.fromkeys(result))[:1500]
            entrymeta={}
            if 'data' in ec:
                for r in src.execute(f'SELECT "{eid}",data FROM entries'):
                    try:
                        data=json.loads(r[1])
                        entrymeta[r[0]]={'pos':values(data,{'pos','part_of_speech'}),'jlpt':values(data,{'jlpt','jlpt_level'}),'priority':values(data,{'priority','pri'}),'extra':values(data,{'notes','variant_note','variant_notes'})}
                    except (ValueError,TypeError): pass
            for r in src.execute(f'SELECT "{zid}","{zd}" FROM zh_defs'):
                variants=forms.get(r[0],[])
                if not variants: continue
                try: meaning="；".join(dict.fromkeys(strings(json.loads(r[1]))))
                except (ValueError,TypeError): meaning="；".join(strings(r[1]))
                if not meaning: continue
                kana=[v for v in variants if all('\u3040'<=c<='\u30ff' for c in v)]
                word=next((v for v in variants if v not in kana),variants[0])
                add(word," / ".join(kana),meaning,"Tomoshi (Y1Z) / EDRDG · CC BY-SA 4.0",variants,r[0],entrymeta.get(r[0]))
            count=db.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
            if count<200000: raise RuntimeError(f"Unexpected Tomoshi entry count: {count}")
            for word,reading,meaning in json.loads((ROOT/"assets"/"starter_zh.json").read_text(encoding="utf-8")):
                if word not in seen: add(word,reading,meaning,"KotobaNote 中文基础词库",[word,reading])
            db.execute("CREATE INDEX forms_lookup ON forms(form)")
            # Keep only licensed simplified-Chinese/Japanese enrichment tables.
            # Preserve original columns and data, so no unsupported sense alignment is invented.
            tables={r[0] for r in src.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            db.execute("CREATE INDEX source_id_lookup ON entries(source_id)")
            for table in ('jpn_defs','zh_variant_note','cn_contrast','word_relations_analysis','verb_pairs','verb_pairs_note','kanji','kanji_gloss','kanji_strokes','vocab_jlpt','freq_rank','table_licenses','meta'):
                if table not in tables: continue
                cols=columns(table)
                quoted=','.join('"'+c.replace('"','""')+'"' for c in cols)
                db.execute(f'CREATE TABLE "{table}" ({quoted})')
                db.executemany(f'INSERT INTO "{table}" VALUES ({",".join("?" for _ in cols)})',src.execute(f'SELECT {quoted} FROM "{table}"'))
                for col in ('entry_id','id','word','kanji','literal','character','char','term','from_id','to_id','transitive_id','intransitive_id'):
                    if col in cols:
                        db.execute(f'CREATE INDEX "ix_{table}_{col}" ON "{table}" ("{col}")')
                print(f'Added open-data table {table}')
            db.execute("PRAGMA user_version=6")
            print(f"Built {count} Tomoshi Chinese entries")
if __name__=="__main__": main()
