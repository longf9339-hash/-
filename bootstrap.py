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

# Bundle the ML Kit models referenced by platform_text_recognition.
# The plugin references all four scripts even though the UI exposes only
# Japanese and Chinese. R8 requires the other classes at release build time.
gradle=root/'android/app/build.gradle.kts'
kotlin=gradle.exists()
if not kotlin:
    gradle=root/'android/app/build.gradle'
s=gradle.read_text(encoding='utf-8')
coordinates=[
    'com.google.mlkit:text-recognition-japanese:16.0.1',
    'com.google.mlkit:text-recognition-chinese:16.0.1',
    'com.google.mlkit:text-recognition-korean:16.0.1',
    'com.google.mlkit:text-recognition-devanagari:16.0.1',
]
missing=[c for c in coordinates if c.rsplit(':',1)[0] not in s]
if missing:
    lines=[f'    implementation("{c}")' if kotlin else f"    implementation '{c}'" for c in missing]
    s += '\n\ndependencies {\n' + '\n'.join(lines) + '\n}\n'
    gradle.write_text(s,encoding='utf-8')
