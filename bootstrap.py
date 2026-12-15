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

# The SwiftPM ML Kit translation package requires iOS 15 and ObjC linking.
import re
project=root/'ios/Runner.xcodeproj/project.pbxproj'
source=project.read_text(encoding='utf-8')
source=re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);',lambda m:'IPHONEOS_DEPLOYMENT_TARGET = '+('15.0' if float(m.group(1))<15 else m.group(1))+';',source)
project.write_text(source,encoding='utf-8')
for config in ('Debug','Release','Profile'):
    xc=root/f'ios/Flutter/{config}.xcconfig'
    if xc.exists():
        source=xc.read_text(encoding='utf-8')
        if '-all_load' not in source:
            source+='\nOTHER_LDFLAGS = $(inherited) -ObjC -all_load\n'
            xc.write_text(source,encoding='utf-8')
pod=root/'ios/Podfile'
if pod.exists():
    source=pod.read_text(encoding='utf-8')
    source=re.sub(r"(?m)^\s*#?\s*platform :ios, ['\"][0-9.]+['\"]", "platform :ios, '15.0'",source)
    pod.write_text(source,encoding='utf-8')
# Android 11+ visibility for the system speech engine.
source=manifest.read_text(encoding='utf-8')
if 'android.intent.action.TTS_SERVICE' not in source:
    query='<intent><action android:name="android.intent.action.TTS_SERVICE" /></intent>'
    if '</queries>' in source:
        source=source.replace('</queries>',query+'</queries>',1)
    else:
        source=source.replace('</manifest>','<queries>'+query+'</queries></manifest>',1)
    manifest.write_text(source,encoding='utf-8')

# Request microphone and speech recognition permissions only for explicit shadowing practice.
source=manifest.read_text(encoding='utf-8')
if 'android.permission.RECORD_AUDIO' not in source:
    source=source.replace('<application','<uses-permission android:name="android.permission.RECORD_AUDIO" />\n    <application',1)
if 'android.speech.RecognitionService' not in source:
    source=source.replace('</queries>','<intent><action android:name="android.speech.RecognitionService" /></intent></queries>',1)
manifest.write_text(source,encoding='utf-8')
with info.open('rb') as f: data=plistlib.load(f)
data['NSMicrophoneUsageDescription']='仅在主动开始日语跟读时使用麦克风。'
data['NSSpeechRecognitionUsageDescription']='将跟读内容转换为文字，提供文本匹配参考。'
with info.open('wb') as f: plistlib.dump(data,f)
