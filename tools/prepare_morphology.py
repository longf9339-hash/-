"""Bundle pinned Kuromoji/IPADIC assets for offline Android/iOS analysis."""
import pathlib, subprocess, tempfile, shutil, gzip
ROOT=pathlib.Path(__file__).resolve().parents[1]
FILES=('base.dat','cc.dat','check.dat','tid_map.dat','tid_pos.dat','tid.dat','unk_char.dat','unk_compat.dat','unk_invoke.dat','unk_map.dat','unk_pos.dat','unk.dat')
def main():
    target=ROOT/'assets'/'kuromoji'
    target.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        src=pathlib.Path(temp)/'kuromoji'
        subprocess.run(['git','clone','--depth','1','--branch','1.0.3','https://github.com/Lexedia/kuromoji.git',str(src)],check=True)
        for filename in FILES:
            f=src/'dict'/(filename+'.gz')
            if not f.is_file(): raise RuntimeError('Missing Kuromoji dictionary file: '+filename)
            with gzip.open(f,'rb') as z:
                if not z.read(1): raise RuntimeError('Empty dictionary: '+filename)
            shutil.copyfile(f,target/f.name)
        shutil.copyfile(src/'dict'/'char.def',target/'char.def')
        # Preserve upstream notices in the distribution.
        for folder in [src,src/'dict']:
            for f in folder.iterdir():
                if f.is_file() and (f.name.lower().startswith(('license','notice','copying','copyright'))):
                    shutil.copyfile(f,target/(('dict-' if folder.name=='dict' else 'upstream-')+f.name))
        print('Prepared Kuromoji offline dictionary from 1.0.3')
if __name__=='__main__': main()
