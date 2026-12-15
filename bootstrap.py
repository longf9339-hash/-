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

# Bundle Japanese and Chinese OCR models for offline Android recognition.
gradle=root/'android/app/build.gradle.kts'
if gradle.exists():
    s=gradle.read_text(encoding='utf-8')
    if 'com.google.mlkit:text-recognition-japanese' not in s:
        s += '\n\ndependencies {\n    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")\n    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")\n}\n'
    gradle.write_text(s,encoding='utf-8')
else:
    gradle=root/'android/app/build.gradle'
    s=gradle.read_text(encoding='utf-8')
    if 'com.google.mlkit:text-recognition-japanese' not in s:
        s += "\n\ndependencies {\n    implementation 'com.google.mlkit:text-recognition-japanese:16.0.1'\n    implementation 'com.google.mlkit:text-recognition-chinese:16.0.1'\n}\n"
    gradle.write_text(s,encoding='utf-8')
