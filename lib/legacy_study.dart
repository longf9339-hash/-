import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'dictionary_display.dart';
import 'library.dart';
import 'local_features.dart';

Uri legacyStudyUrl(int level)=>Uri.https('www7a.biglobe.ne.jp','/nifongo/data/noryoku_$level.html');

/// Parse the seven published table columns, not the page's instructions or headings.
/// The original level and source attribution stay separate from modern JLPT labels.
List<Entry> parseLegacyTable(String text,int level){
  final doc=html.parse(text), out=<Entry>[];
  String tidy(String s)=>s.replaceAll(RegExp(r'\s+'),' ').trim();
  final japanese=RegExp(r'[\u3040-\u30ff\u3400-\u9fff]');
  for(final row in doc.querySelectorAll('tr')){
    final cells=row.children.where((c)=>c.localName=='td'||c.localName=='th').toList();
    if(cells.length!=7||cells.any((c)=>c.localName=='th'||int.tryParse(c.attributes['colspan']??'1')!=1||int.tryParse(c.attributes['rowspan']??'1')!=1))continue;
    final columns=cells.map((c)=>tidy(c.text)).toList();
    final grade=columns[1].replaceAll(RegExp(r'[^0-9１２３４０]'),'');
    if(grade!=level.toString()&&grade!=String.fromCharCode(0xff10+level))continue;
    final reading=columns[0], spelling=columns[3], meaning=columns[6];
    if(!japanese.hasMatch(reading)||meaning.isEmpty||!japanese.hasMatch(meaning)||reading.contains('\uFFFD')||meaning.contains('\uFFFD'))continue;
    final word=japanese.hasMatch(spelling)?spelling.split('「').first.trim():reading;
    if(word.isEmpty)continue;
    final pitches=RegExp(r'\d+').allMatches(columns[5]).map((m)=>int.parse(m.group(0)!)).where((v)=>v>=0&&v<=30).toSet().toList()..sort();
    out.add({'word':word,'reading':reading,'meaning':meaning,'origin':'旧JLPT $level级词表 · 内山和也编辑','legacyLevel':level,
      'legacySource':legacyStudyUrl(level).toString(),'legacyPitch':pitches,'legacyOriginal':spelling,'legacyNote':columns[4],'legacyOldGrade':columns[2]});
  }
  return mergeStudyDuplicates(out);
}

List<Entry> _decodeLegacy(Map<String,dynamic> args){
  final bytes=List<int>.from(args['bytes'] as List);
  final level=args['level'] as int;
  String text;
  try{text=utf8.decode(bytes);}catch(_){text=html.parse(bytes).outerHtml;}
  return parseLegacyTable(text,level);
}

class LegacyStudyPage extends StatefulWidget{
  final String level;final List<int> legacyLevels;final List<Entry> local;
  final Future<void> Function(Entry) openDetail;final SaveEntry save;
  final void Function(int) openOriginal;
  const LegacyStudyPage({super.key,required this.level,required this.legacyLevels,required this.local,required this.openDetail,required this.save,required this.openOriginal});
  @override State<LegacyStudyPage> createState()=>_LegacyStudyPageState();
}

class _LegacyStudyPageState extends State<LegacyStudyPage>{
  final query=TextEditingController();
  final Map<int,List<Entry>> downloaded={};
  bool busy=false;
  String status='';
  String filter='all';
  List<Entry> merged=[];
  @override void initState(){super.initState();merge();load();}
  @override void dispose(){query.dispose();super.dispose();}
  void merge(){
    merged=mergeStudyDuplicates([...widget.local,...downloaded.values.expand((v)=>v)]);
    merged.sort((a,b){final x=preferredReading(a['reading'],word:a['word'].toString()),y=preferredReading(b['reading'],word:b['word'].toString());return (x.isEmpty?a['word'].toString():x).compareTo(y.isEmpty?b['word'].toString():y);});
  }
  Future<void> load() async{
    if(busy)return;
    setState((){busy=true;status='正在读取补充词表…';});
    final failures=<String>[];
    for(final level in widget.legacyLevels){
      if(!mounted)return;
      if(downloaded.containsKey(level))continue;
      try{
        final response=await http.get(legacyStudyUrl(level)).timeout(const Duration(seconds:25));
        if(response.statusCode!=200)throw Exception('HTTP '+response.statusCode.toString());
        if(response.bodyBytes.length>10*1024*1024)throw Exception('网页超过 10 MB');
        final rows=await compute(_decodeLegacy,<String,dynamic>{'bytes':response.bodyBytes,'level':level});
        if(rows.isEmpty)throw Exception('未识别到有效表格或网页编码不支持');
        if(!mounted)return;
        setState((){downloaded[level]=rows;merge();});
      }catch(e){failures.add('旧$level级：$e');}
    }
    if(mounted)setState((){busy=false;status=failures.isEmpty?'网页词汇已合并':failures.join('\n');});
  }
  @override Widget build(BuildContext context){
    final q=query.text.trim().toLowerCase();
    final visible=merged.where((r)=>(filter=='all'||(filter=='web'?r['legacySource']!=null:r['legacySource']==null||r['source_id']!=null))&&[r['word'],r['reading'],r['meaning'],r['legacyOriginal']].any((v)=>(v??'').toString().toLowerCase().contains(q))).toList();
    return Scaffold(appBar:AppBar(title:Text('JLPT '+widget.level+' 词汇合集'),actions:[IconButton(tooltip:'重新读取网页',onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,16,4),child:TextField(controller:query,onChanged:(_)=>setState((){}),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'搜索原词、假名、中文',suffixIcon:IconButton(tooltip:'清空',onPressed:(){query.clear();setState((){});},icon:const Icon(Icons.close))))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Wrap(spacing:8,children:[for(final item in {'all':'全部','local':'本地','web':'网页补充'}.entries)ChoiceChip(label:Text(item.value),selected:filter==item.key,onSelected:(_)=>setState(()=>filter=item.key))])),
      if(busy)const LinearProgressIndicator(),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:4),child:Align(alignment:Alignment.centerLeft,child:Text('去重后 '+merged.length.toString()+' 词 · 当前 '+visible.length.toString()+' 词',style:Theme.of(context).textTheme.labelMedium))),
      if(status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Text(status,style:Theme.of(context).textTheme.bodySmall,maxLines:3,overflow:TextOverflow.ellipsis)),
      ExpansionTile(title:const Text('旧版词表来源及说明'),subtitle:Text(widget.level=='N3'?'旧2/3级仅作过渡参考':'2002年旧版出题基准参考'),children:[
        const Padding(padding:EdgeInsets.all(12),child:Text('联网读取原网页，临时在本页合并显示，不批量写入词库或安装包。旧版等级不等于现行官方词表。来源：育達商業技術學院课程学生、内山和也编辑。')),
        for(final level in widget.legacyLevels)ListTile(title:Text('旧$level级原网页'),subtitle:Text(downloaded.containsKey(level)?'已识别 '+downloaded[level]!.length.toString()+' 词':'尚未成功读取'),trailing:const Icon(Icons.open_in_new),onTap:()=>widget.openOriginal(level))
      ]),
      Expanded(child:ListView.builder(padding:const EdgeInsets.all(12),itemCount:visible.length,itemBuilder:(c,i){
        final r=visible[i],word=r['word'].toString(),reading=preferredReading(r['reading'],word:r['word'].toString());
        final pitch=r['legacyPitch'];final scheme=Theme.of(c).colorScheme;
        return Card(margin:const EdgeInsets.only(bottom:8),child:ListTile(
          title:Text(word,style:Theme.of(c).textTheme.titleLarge?.copyWith(color:scheme.primary,fontWeight:FontWeight.w700)),
          subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(reading.isNotEmpty)Text(reading,style:TextStyle(color:scheme.tertiary,fontWeight:FontWeight.w600)),
            Text(dictionaryMeaning(r['meaning']),maxLines:3,overflow:TextOverflow.ellipsis),
            if(r['legacySource']!=null)Text('旧版参考'+(pitch is List&&pitch.isNotEmpty?' · 音调 '+pitch.join(' / '):''),style:Theme.of(c).textTheme.labelSmall)
          ]),
          trailing:Wrap(spacing:0,children:[IconButton(tooltip:'朗读',onPressed:()=>speakText(reading.isEmpty?word:reading),icon:const Icon(Icons.volume_up_outlined)),IconButton(tooltip:'收藏',onPressed:()=>widget.save({...r,'legacyStudyLevel':widget.level}),icon:const Icon(Icons.bookmark_add_outlined))]),
          onTap:()=>widget.openDetail({...r,'legacyStudyLevel':widget.level})));
      }))
    ])));
  }
}
