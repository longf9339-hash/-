"""Generate platform scaffolds without overwriting app source."""
import pathlib, shutil, subprocess, tempfile, plistlib
root = pathlib.Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as tmp:
    p = pathlib.Path(tmp) / 'scaffold'
    subprocess.run(['flutter','create','--platforms=android,ios','--project-name','kotoba_note','--org','com.kotobanote','--no-pub',str(p)], check=True, shell=False if __import__('os').name != 'nt' else True)
    for platform in ('android','ios'):
        if not (root/platform).exists(): shutil.copytree(p/platform, root/platform)
manifest=root/'android/app/src/main/AndroidManifest.xml'
s=manifest.read_text(encoding='utf-8')
if 'android.permission.INTERNET' not in s:
    s=s.replace('<application', '<uses-permission android:name="android.permission.INTERNET" />\n    <application',1)
manifest.write_text(s,encoding='utf-8')
info=root/'ios/Runner/Info.plist'
with info.open('rb') as f: data=plistlib.load(f)
data['NSPhotoLibraryUsageDescription']='选择日语学习图片进行文字识别。'
with info.open('wb') as f: plistlib.dump(data,f)
