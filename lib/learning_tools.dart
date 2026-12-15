import 'dart:convert';
import 'package:kana_kit/kana_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'library.dart';
import 'dictionary_display.dart';
import 'morphology.dart';
import 'local_features.dart';

class SentenceAnalysisPage extends StatefulWidget{
  final String initial;
  final Future<void> Function(List<Entry>) onSave;
  final Future<void> Function(String) lookup;
  const SentenceAnalysisPage({super.key,this.initial='',required this.onSave,required this.lookup});
  @override State<SentenceAnalysisPage> createState()=>_SentenceAnalysisPageState();
}
class _SentenceAnalysisPageState extends State<SentenceAnalysisPage>{
  late final TextEditingController input;
  bool loading=false,furigana=true;
  String error='',original='';
  List<Map<String,dynamic>> tokens=[];
  List<Entry> words=[];
  final chosen=<int>{};
  @override void initState(){super.initState();input=TextEditingController(text:widget.initial);if(widget.initial.trim().isNotEmpty)run();}
  @override void dispose(){input.dispose();super.dispose();}
  Future<void> run() async{
    final text=input.text.trim();if(text.isEmpty||loading)return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){loading=true;error='';original=text;tokens=[];words=[];chosen.clear();});
    try{
      List<Map<String,dynamic>> result=[];
      try{result=await Morphology.analyze(text);}catch(e){if(mounted)setState(()=>error='形态分析不可用，已回退辞书匹配：'+e.toString());}
      final matches=await DictionaryStore.instance.extractWords(text,limit:60);
      if(mounted)setState((){tokens=result;words=matches;chosen.addAll(List.generate(words.length,(i)=>i));});
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('离线句子分析')),body:ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:input,minLines:3,maxLines:8,decoration:const InputDecoration(labelText:'日语原文',border:OutlineInputBorder())),
    FilledButton(onPressed:loading?null:run,child:const Text('分析词汇、原形及假名')),
    if(loading)const LinearProgressIndicator(),
    if(error.isNotEmpty)Text(error),
    if(original.isNotEmpty)SelectableText(original),
    SwitchListTile(value:furigana,onChanged:(v)=>setState(()=>furigana=v),title:const Text('显示假名辅助')),
    if(tokens.isNotEmpty)Wrap(spacing:5,runSpacing:8,children:[for(final t in tokens)InkWell(onTap:()=>widget.lookup(Morphology.base(t)),child:Container(padding:const EdgeInsets.symmetric(horizontal:5,vertical:4),decoration:BoxDecoration(color:Morphology.meaningful(t)?Theme.of(context).colorScheme.primaryContainer:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(6)),child:Column(mainAxisSize:MainAxisSize.min,children:[if(furigana&&Morphology.reading(t).isNotEmpty&&Morphology.reading(t)!=const KanaKit().toHiragana(t['surface_form']?.toString()??''))Text(Morphology.reading(t),style:Theme.of(context).textTheme.labelSmall),Text(t['surface_form']?.toString()??''),if(Morphology.base(t)!=t['surface_form'])Text(Morphology.base(t),style:Theme.of(context).textTheme.labelSmall)])))]),
    if(original.isNotEmpty)Wrap(children:[TextButton.icon(onPressed:()=>translateSelection?.call(original),icon:const Icon(Icons.translate),label:const Text('全文翻译')),TextButton.icon(onPressed:()=>speakText(original),icon:const Icon(Icons.volume_up),label:const Text('朗读')),TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:original)),icon:const Icon(Icons.copy),label:const Text('复制'))]),
    const Divider(),Text('推荐学习词汇 ('+words.length.toString()+')'),
    for(int i=0;i<words.length;i++)CheckboxListTile(value:chosen.contains(i),onChanged:(v)=>setState((){if(v==true){chosen.add(i);}else{chosen.remove(i);}}),title:Text(words[i]['word'].toString()),subtitle:Text([preferredReading(words[i]['reading'],word:words[i]['word'].toString()),dictionaryMeaning(words[i]['meaning'])].where((v)=>v.isNotEmpty).join('  ')),secondary:IconButton(onPressed:()=>widget.lookup(words[i]['word'].toString()),icon:const Icon(Icons.search))),
    if(words.isNotEmpty)TextButton(onPressed:chosen.isEmpty?null:()async{await widget.onSave(chosen.map((i)=>words[i]).toList());},child:const Text('收藏选中词汇')),
    const Text('假名、分词及原形由 IPADIC / Kuromoji 自动分析，专有名词、错字及歧义可能需要人工核对。')
  ]));
}

class KanjiStrokePage extends StatefulWidget{
  final String character;
  const KanjiStrokePage({super.key,required this.character});
  @override State<KanjiStrokePage> createState()=>_KanjiStrokePageState();
}
class _KanjiStrokePageState extends State<KanjiStrokePage>{
  late final Future<List<String>> paths;
  WebViewController? controller;
  @override void initState(){super.initState();paths=DictionaryStore.instance.kanjiStrokes(widget.character);}
  WebViewController browser(List<String> paths){
    if(controller!=null)return controller!;
    final data=jsonEncode(paths);
    final html='''<!doctype html><html><meta name="viewport" content="width=device-width,initial-scale=1"><style>body{margin:0;background:#fff;display:flex;justify-content:center;align-items:center;height:100vh}svg{width:90vw;height:90vw;max-height:90vh}.stroke{fill:none;stroke:#245ab8;stroke-width:3.3;stroke-linecap:round;stroke-linejoin:round}.ghost{stroke:#dce3ef}</style><svg id="board" viewBox="0 0 109 109"><path d="M54.5 2V107M2 54.5H107" stroke="#ddd" stroke-dasharray="3 3" fill="none"/></svg><script>
const paths=$data, svg=document.querySelector('#board'), ns='http://www.w3.org/2000/svg'; let timer=0,shown=[];
for(const d of paths){let p=document.createElementNS(ns,'path');p.setAttribute('d',d);p.setAttribute('class','stroke ghost');svg.append(p);}
for(const d of paths){let p=document.createElementNS(ns,'path');p.setAttribute('d',d);p.setAttribute('class','stroke');p.style.visibility='hidden';svg.append(p);shown.push(p);}
function replay(){clearTimeout(timer);shown.forEach(p=>{p.getAnimations().forEach(a=>a.cancel());p.style.visibility='hidden';});let i=0;function step(){if(i>=shown.length)return;let p=shown[i++],len=p.getTotalLength();p.style.visibility='visible';p.style.strokeDasharray=len;p.animate([{strokeDashoffset:len},{strokeDashoffset:0}],{duration:500,fill:'forwards'});timer=setTimeout(step,700);}step();}
replay();
</script></html>''';
    controller=WebViewController()..setJavaScriptMode(JavaScriptMode.unrestricted)..setNavigationDelegate(NavigationDelegate(onNavigationRequest:(r)=>r.url.startsWith('about:')||r.url.startsWith('data:')?NavigationDecision.navigate:NavigationDecision.prevent))..loadHtmlString(html);
    return controller!;
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.character+' · 汉字笔顺')),body:FutureBuilder<List<String>>(future:paths,builder:(c,s){
    if(s.hasError)return Center(child:Text('笔顺读取失败：'+s.error.toString()));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    if(s.data!.isEmpty)return const Center(child:Text('本地数据没有此字的可用笔顺'));
    return Column(children:[Expanded(child:WebViewWidget(controller:browser(s.data!))),Text('共 '+s.data!.length.toString()+' 笔'),FilledButton.icon(onPressed:()=>controller?.runJavaScript('replay()'),icon:const Icon(Icons.replay),label:const Text('重播笔顺')),const Padding(padding:EdgeInsets.all(12),child:Text('KanjiVG © Ulrich Apel · CC BY-SA 3.0'))]);
  }));
}

/// Common honorific equivalents curated as a learning reference rather than
/// blindly converting arbitrary sentences (subject and social roles matter).
const honorifics=<List<String>>[
  ['行く・来る・いる','行きます・来ます・います','いらっしゃる','伺う（訪問）・参る（移動）・おる（存在）'],
  ['言う','言います','おっしゃる','申す・申し上げる'],
  ['見る','見ます','ご覧になる','拝見する'],
  ['聞く・尋ねる','聞きます・尋ねます','お聞きになる・お尋ねになる','伺う・拝聴する（聴く）'],
  ['する','します','なさる','いたす'],
  ['食べる・飲む','食べます・飲みます','召し上がる','いただく'],
  ['知っている','知っています','ご存じだ','存じている'],
  ['会う','会います','お会いになる','お目にかかる'],
  ['受け取る','受け取ります','お受け取りになる','頂戴する・いただく'],
  ['くれる','くれます','くださる','—（相手が与える場合）'],
  ['あげる','あげます','お与えになる','差し上げる（相手に与える場合）'],
  ['もらう','もらいます','お受け取りになる','いただく'],
  ['寝る','寝ます','お休みになる','—（通常は丁寧語）'],
  ['待つ','待ちます','お待ちになる','お待ちする'],
  ['読む','読みます','お読みになる','拝読する'],
  ['借りる','借ります','お借りになる','拝借する'],
];
class HonorificPage extends StatefulWidget{
  const HonorificPage({super.key});
  @override State<HonorificPage> createState()=>_HonorificPageState();
}
class _HonorificPageState extends State<HonorificPage>{
  String q='';
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('敬语学习')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('尊敬语用于抬高对方或话题人物的行为；谦让语用于自己的行为，并注意行为对象与关系。不能只按字面替换整句。'),
    TextField(onChanged:(v)=>setState(()=>q=v.trim()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'查询常见动词')),
    for(final r in honorifics.where((r)=>q.isEmpty||r.any((v)=>v.contains(q))))ExpansionTile(title:Text(r[0]),children:[for(int i=1;i<4;i++)ListTile(title:Text(['','丁寧語','尊敬語','謙譲語'][i]),subtitle:SelectableText(r[i]),trailing:IconButton(onPressed:()=>speakText(r[i]),icon:const Icon(Icons.volume_up)))]),
    const ListTile(title:Text('一般规则'),subtitle:Text('尊敬语：お／ご〜になる。谦让语：お／ご〜する・いたす。特殊动词及行为方向需要分别确认。')),
    const ListTile(title:Text('医疗护理例句'),subtitle:Text('患者さんは召し上がりましたか。／こちらで血圧を測らせていただきます。／担当医に申し伝えます。'))
  ]));
}

class GrammarPage extends StatefulWidget{
  const GrammarPage({super.key});
  @override State<GrammarPage> createState()=>_GrammarPageState();
}
class _GrammarPageState extends State<GrammarPage>{
  late final Future<List<Map<String,dynamic>>> data;
  String q='',level='all';
  @override void initState(){super.initState();data=load();}
  Future<List<Map<String,dynamic>>> load() async{
    final value=jsonDecode(await rootBundle.loadString('assets/learning/grammar.json')) as Map;
    return (value['grammar_points'] as List).whereType<Map>().map((r)=>Map<String,dynamic>.from(r)).toList();
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('日语语法学习')),body:Column(children:[
    const Padding(padding:EdgeInsets.all(12),child:Text('开放语法数据：595 条，原文为英语，全部为未经过母语者审核的草稿。JLPT 等级仅供参考。')),
    Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(onChanged:(v)=>setState(()=>q=v.trim().toLowerCase()),decoration:const InputDecoration(hintText:'查询语法或英文释义',prefixIcon:Icon(Icons.search)))),
    DropdownButton<String>(value:level,items:[for(final v in ['all','N5','N4','N3','N2','N1'])DropdownMenuItem(value:v,child:Text(v=='all'?'全部等级':v))],onChanged:(v)=>setState(()=>level=v??'all')),
    Expanded(child:FutureBuilder<List<Map<String,dynamic>>>(future:data,builder:(c,s){
      if(s.hasError)return Center(child:Text('语法数据读取失败：'+s.error.toString()));
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final items=s.data!.where((r)=>(level=='all'||r['level']==level)&&[r['pattern'],r['meaning_en'],r['meaning_detailed']].any((v)=>v.toString().toLowerCase().contains(q))).toList();
      return ListView.builder(itemCount:items.length,itemBuilder:(c,i){final r=items[i];return ExpansionTile(title:Text(r['pattern'].toString()),subtitle:Text(r['level'].toString()+' · '+r['meaning_en'].toString()),children:[Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        SelectableText(r['meaning_detailed']?.toString()??''),const SizedBox(height:8),SelectableText(r['formation']?.toString()??''),
        for(final note in (r['formation_notes'] as List? ?? []))Text('• '+note.toString()),
        for(final e in (r['examples'] as List? ?? []).whereType<Map>())ListTile(contentPadding:EdgeInsets.zero,title:SelectableText(e['japanese'].toString()),subtitle:Text(e['english']?.toString()??''),trailing:IconButton(icon:const Icon(Icons.volume_up),onPressed:()=>speakText(e['japanese'].toString()))),
        TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:r['meaning_detailed']?.toString()??'')),child:const Text('复制英文释义')),
        const Text('Japanese Language Data · Justin Kindrix and contributors · CC BY-SA 4.0')
      ]))]);});
    }))
  ]));
}
