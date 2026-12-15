import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'morphology.dart';
import 'library.dart';
import 'local_features.dart';
import 'dictionary_display.dart';

String exportStudyTsv(Iterable<Entry> rows){
  String field(dynamic v)=>(v??'').toString().replaceAll(RegExp(r'[\t\r\n]+'),' ').trim();
  return '#separator:tab\n'+rows.map((r)=>[field(r['word']),field(preferredReading(r['reading'],word:r['word'].toString())),field(dictionaryMeaning(r['meaning']))].join('\t')).join('\n');
}
List<Entry> parseStudyTsv(String text){
  final result=<Entry>[],seen=<String>{};
  for(final line in const LineSplitter().convert(text.replaceFirst('\uFEFF','')).take(10000)){
    if(line.startsWith('#')||line.trim().isEmpty)continue;
    final parts=line.split('\t');if(parts.length<2||parts[0].trim().isEmpty)continue;
    final word=parts[0].trim(),reading=parts.length>=3?parts[1].trim():'',meaning=parts.skip(parts.length>=3?2:1).join(' ').trim();
    if(meaning.isEmpty||!seen.add('$word|$reading'))continue;
    result.add({'word':word,'reading':reading,'meaning':meaning,'origin':'Anki TSV'});
  }
  return result;
}
String subtitleText(String text){
  final lines=<String>[];
  for(final raw in const LineSplitter().convert(text)){
    final line=raw.trim();
    if(line.isEmpty||line=='WEBVTT'||line.startsWith('NOTE')||RegExp(r'^\d+$').hasMatch(line)||line.contains('-->')||line.startsWith('Kind:')||line.startsWith('Language:'))continue;
    final cleaned=line.replaceAll(RegExp(r'<[^>]+>'),'').trim();
    if(cleaned.isNotEmpty&&(lines.isEmpty||lines.last!=cleaned))lines.add(cleaned);
  }
  return lines.join('\n');
}
int textAgreement(String a,String b){
  final x=a.runes.toList(),y=b.runes.toList();if(x.isEmpty||y.isEmpty)return 0;
  var prior=List<int>.generate(y.length+1,(i)=>i);
  for(int i=1;i<=x.length;i++){final next=<int>[i];for(int j=1;j<=y.length;j++){final values=[prior[j]+1,next[j-1]+1,prior[j-1]+(x[i-1]==y[j-1]?0:1)]..sort();next.add(values.first);}prior=next;}
  final longest=x.length>y.length?x.length:y.length;return (100*(1-prior.last/longest)).round();
}
Future<int> readingAgreement(String a,String b) async{
  String clean(String v)=>v.replaceAll(RegExp(r'[\s、。！？,.!?・「」『』]'),'');
  Future<String> kana(String v) async{final tokens=await Morphology.analyze(v);return clean(tokens.map((t){final reading=Morphology.reading(t);return reading.isEmpty?(t['surface_form']??'').toString():reading;}).join());}
  try{return textAgreement(await kana(a),await kana(b));}catch(_){return textAgreement(clean(a),clean(b));}
}
const studyNuances=<String,List<String>>{
 '気まずい':['日常口语','人际关系或现场气氛令人尴尬。','気まずい雰囲気／気まずくなる','昨日、彼と喧嘩したんだって？｜うん、今ちょっと気まずいんだよね。','恥ずかしい','居心地が悪い'],
 '恥ずかしい':['日常通用','因自己的行为或处境感到羞耻或害羞，不一定涉及关系。','恥ずかしい思いをする','人前で間違えて、恥ずかしかった。','気まずい','照れる'],
 '切羽詰まる':['日常通用','事情逼近极限，缺乏时间或退路。','切羽詰まった状況','締め切りが迫り、切羽詰まっている。','焦る','追い詰められる'],
 '申し上げる':['谦让语','降低自己一方的言语行为，适用于正式场景。','お礼を申し上げる','心よりお礼を申し上げます。','言う','申す'],
 '見る':['日常通用','一般视觉行为；诊察、观看等场景可能使用其他写法。','様子を見る','少し様子を見ましょう。','観る','診る'],
 '聞く':['日常通用','听见或询问；聴く偏主动认真聆听。','話を聞く','詳しい話を聞かせてください。','聴く','尋ねる'],
 '大丈夫':['日常通用','可以表示没问题、没事，也可委婉拒绝；需结合上下文。','大丈夫です','袋は要りますか？｜大丈夫です。','問題ない','結構です'],
};
class NuanceCard extends StatelessWidget{
 final String word;final void Function(String) lookup;
 const NuanceCard({super.key,required this.word,required this.lookup});
 @override Widget build(BuildContext context){final data=studyNuances[word];if(data==null)return const SizedBox.shrink();return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text('用法与近义辨析',style:Theme.of(context).textTheme.titleMedium),Chip(label:Text(data[0])),Text(data[1]),const SizedBox(height:8),Text('搭配：'+data[2]),const SizedBox(height:8),SelectableText(data[3].replaceAll('｜','\n')),TextButton.icon(onPressed:()=>speakText(data[3].replaceAll('｜','。')),icon:const Icon(Icons.volume_up),label:const Text('朗读')),
 Wrap(spacing:8,children:[for(final term in data.skip(4))ActionChip(label:Text(term),onPressed:()=>lookup(term))]),const Text('编辑示例 · 非完整辞书义项')
 ])));}
}
const medicalPhrases=<String,List<List<String>>>{
 '症状与观察':[['呼吸困難','こきゅうこんなん','呼吸困难'],['舌根沈下','ぜっこんちんか','舌根后坠'],['意識レベル','いしきレベル','意识水平'],['浮腫','ふしゅ','水肿'],['発赤','ほっせき','发红']],
 '治疗与护理':[['吸引','きゅういん','吸引'],['経管栄養','けいかんえいよう','管饲营养'],['体位変換','たいいへんかん','翻身及体位变换'],['褥瘡','じょくそう','压疮']],
 '护理记录':[['呼吸状態を観察した。','','观察了呼吸状态。'],['皮膚の発赤を認めた。','','观察到皮肤发红。'],['医師に報告した。','','已向医生报告。']],
 '申し送り・报告':[['先ほどから呼吸状態に変化があります。','','刚才开始呼吸状态发生变化。'],['現在の状態をご報告します。','','报告目前的状态。']],
 '患者及家属沟通':[['何かお困りのことはありますか。','','有什么需要帮助的吗？'],['ご都合のよい時間を教えていただけますか。','','能告诉我您方便的时间吗？']],
 '常见缩写':[['SpO2','','经皮血氧饱和度'],['ADL','','日常生活活动能力'],['DNAR','','不尝试心肺复苏；具体医嘱与院内规范需确认']],
};
class MedicalStudyPage extends StatelessWidget{
 final void Function(String) onLookup;final SaveEntry onSave;
 const MedicalStudyPage({super.key,required this.onLookup,required this.onSave});
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('看護日本語')),body:ListView(padding:const EdgeInsets.all(16),children:[
 const Text('护理语言学习，不代替临床指示或院内规范。'),
 for(final group in medicalPhrases.entries)Card(child:ExpansionTile(title:Text(group.key),children:[for(final v in group.value)ListTile(title:Text(v[0]),subtitle:Text([v[1],v[2]].where((x)=>x.isNotEmpty).join('\n')),onTap:()=>onLookup(v[0]),trailing:Wrap(spacing:0,children:[IconButton(tooltip:'朗读',onPressed:()=>speakText(v[1].isEmpty?v[0]:v[1]),icon:const Icon(Icons.volume_up_outlined)),IconButton(tooltip:'收藏',onPressed:()=>onSave({'word':v[0],'reading':v[1],'meaning':v[2],'origin':'护理语言编辑示例'}),icon:const Icon(Icons.bookmark_add_outlined))]))]))
 ]));
}
class StudyHeatmap extends StatelessWidget{
 final List<Entry> records;
 const StudyHeatmap({super.key,required this.records});
 @override Widget build(BuildContext context){
  final counts=<String,int>{};
  for(final r in records){final days=<String>{};for(final key in ['collectedAt','lastReviewed']){final v=r[key];if(v is int&&v>0)days.add(DateTime.fromMillisecondsSinceEpoch(v).toIso8601String().substring(0,10));}final history=r['reviewDays'];if(history is List)days.addAll(history.whereType<String>());for(final day in days){counts[day]=(counts[day]??0)+1;}}
  final now=DateTime.now();final scheme=Theme.of(context).colorScheme;
  return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('近 28 天学习活动'),const SizedBox(height:8),Wrap(spacing:4,runSpacing:4,children:[for(int i=27;i>=0;i--)Builder(builder:(c){final date=DateTime(now.year,now.month,now.day-i).toIso8601String().substring(0,10);final count=counts[date]??0;return Tooltip(message:'$date：$count 个词',child:Container(width:22,height:22,decoration:BoxDecoration(color:count==0?scheme.surfaceContainerHighest:Color.lerp(scheme.primaryContainer,scheme.primary,(count/5).clamp(.2,1).toDouble()),borderRadius:BorderRadius.circular(4))));})]),const Text('旧版仅有最近一次复习日期；新版逐日记录。',style:TextStyle(fontSize:11))]);
 }
}
class StudyExtrasPage extends StatefulWidget{
 final void Function(String) lookup,analyze;final SaveEntry onSave;final VoidCallback openMedical,anki,onNews;
 const StudyExtrasPage({super.key,required this.lookup,required this.analyze,required this.onSave,required this.openMedical,required this.anki,required this.onNews});
 @override State<StudyExtrasPage> createState()=>_StudyExtrasPageState();
}
class _StudyExtrasPageState extends State<StudyExtrasPage>{
 final input=TextEditingController();String message='',recognized='',target='';
 final recognizer=stt.SpeechToText();
 bool listening=false,starting=false;
 int? agreement;
 @override void dispose(){recognizer.cancel();input.dispose();super.dispose();}
 Future<void> startRecognition() async{
   final phrase=selected.trim();if(phrase.isEmpty||phrase.runes.length>150){setState(()=>message='请选择 150 字以内的短句进行跟读。');return;}
   setState((){starting=true;message='';recognized='';target=phrase;agreement=null;});
   try{
     await speech.stop();
     final available=await recognizer.initialize(onError:(e){if(mounted)setState((){message='识别不可用：'+e.errorMsg;listening=false;});},onStatus:(status){if(mounted)setState(()=>listening=status=='listening');});
     if(!available){if(mounted)setState(()=>message='系统语音识别不可用或权限未授予。');return;}
     final locales=await recognizer.locales();
     final japanese=locales.where((l)=>l.localeId.toLowerCase().startsWith('ja')).toList();
     if(japanese.isEmpty){if(mounted)setState(()=>message='系统没有日语识别语言，请先安装或启用日语。');return;}
     await recognizer.listen(localeId:japanese.first.localeId,listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),onResult:(result) async{
       if(!mounted)return;setState(()=>recognized=result.recognizedWords);
       if(result.finalResult){final score=await readingAgreement(target,result.recognizedWords);if(mounted)setState(()=>agreement=score);}
     });
   }catch(e){if(mounted)setState(()=>message='无法开始识别：'+e.toString());}
   finally{if(mounted)setState(()=>starting=false);}
 }
 Future<void> importSubtitle() async{try{final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['srt','vtt','txt'],withData:true);if(picked==null)return;final file=picked.files.single;if(file.size>1024*1024)throw Exception('字幕超过 1 MB');final text=subtitleText(utf8.decode(file.bytes??await File(file.path!).readAsBytes()));if(!mounted)return;setState((){input.text=text;message='已提取字幕文本，选择片段分析（每次最多 6000 字）。';});}catch(e){if(mounted)setState(()=>message=e.toString());}}
 String get selected{final sel=input.selection;return sel.isValid&&!sel.isCollapsed?sel.textInside(input.text):input.text;}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('沉浸学习')),body:ListView(padding:const EdgeInsets.all(16),children:[
 Card(child:ListTile(leading:const Icon(Icons.medical_services_outlined),title:const Text('医疗护理日语'),onTap:widget.openMedical)),
 Card(child:ListTile(leading:const Icon(Icons.newspaper),title:const Text('NHK 简明日语新闻'),subtitle:const Text('联网阅读 · 可复制文本分析'),onTap:widget.onNews)),
 Card(child:ListTile(leading:const Icon(Icons.swap_horiz),title:const Text('Anki 文本交换'),onTap:widget.anki)),
 const SizedBox(height:12),Text('字幕 / 文章 / 跟读',style:Theme.of(context).textTheme.titleLarge),
 const Text('可导入已有 YouTube 字幕文件，不自动下载视频或字幕。'),
 TextButton.icon(onPressed:importSubtitle,icon:const Icon(Icons.upload_file),label:const Text('导入 SRT / VTT / TXT')),
 TextField(controller:input,minLines:4,maxLines:12,decoration:const InputDecoration(hintText:'粘贴日语文章、字幕或会话')),
 if(message.isNotEmpty)Text(message),
 Wrap(spacing:8,children:[
 FilledButton.icon(onPressed:(){final text=selected.trim();if(text.isNotEmpty)widget.analyze(String.fromCharCodes(text.runes.take(6000)));},icon:const Icon(Icons.segment),label:const Text('逐词分析')),
 OutlinedButton.icon(onPressed:()=>speakText(String.fromCharCodes(selected.runes.take(1000))),icon:const Icon(Icons.volume_up),label:const Text('跟读示范')),
 OutlinedButton.icon(onPressed:()=>speakText(String.fromCharCodes(selected.runes.take(1000))),icon:const Icon(Icons.replay),label:const Text('重复播放')),
 ]),
 const Text('跟读识别使用系统语音服务，可能需要联网。仅在主动点击后开启麦克风，不保存录音。'),
 FilledButton.tonalIcon(onPressed:starting?null:listening?()=>recognizer.stop():startRecognition,icon:Icon(listening?Icons.stop:Icons.mic),label:Text(listening?'结束跟读识别':'开始跟读识别')),
 if(target.isNotEmpty)Text('目标：'+target),
 if(recognized.isNotEmpty)SelectableText('识别：'+recognized),
 if(agreement!=null)Text('文本匹配参考：'+agreement.toString()+'%（不是音调或发音准确度评分）'),
 if(message.isNotEmpty)Text(message),
 const Divider(),Text('近义辨析小课堂',style:Theme.of(context).textTheme.titleLarge),
 for(final word in studyNuances.keys)NuanceCard(word:word,lookup:widget.lookup)
 ]));
}
