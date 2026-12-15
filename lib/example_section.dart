import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'library.dart';
import 'local_features.dart';
import 'morphology.dart';

class ExampleSection extends StatefulWidget{
  final Entry entry;
  final SaveEntry onSave;
  const ExampleSection({super.key,required this.entry,required this.onSave});
  @override State<ExampleSection> createState()=>_ExampleSectionState();
}
class _ExampleSectionState extends State<ExampleSection>{
  late Future<List<Entry>> future;
  bool expanded=false;
  @override void initState(){super.initState();future=DictionaryStore.instance.examples(widget.entry);}
  @override Widget build(BuildContext context)=>FutureBuilder<List<Entry>>(future:future,builder:(c,s){
    if(s.hasError)return const Padding(padding:EdgeInsets.symmetric(vertical:8),child:Text('本地例句读取失败，请重试或检查词库版本。'));
    if(!s.hasData)return const LinearProgressIndicator();
    final examples=s.data!;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Divider(),
      Row(children:[Icon(Icons.format_quote,color:Theme.of(context).colorScheme.primary),const SizedBox(width:8),Text('实用例句',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700,color:Theme.of(context).colorScheme.primary))]),
      if(examples.isEmpty)const Text('本地语料暂无此词的例句，可使用下方 AI 用法解析补充。'),
      for(final e in examples.take(expanded?examples.length:3))ExampleItem(key:ValueKey(e['id']),entry:e,onSave:widget.onSave),
      if(examples.length>3)Center(child:TextButton.icon(onPressed:()=>setState(()=>expanded=!expanded),icon:Icon(expanded?Icons.expand_less:Icons.expand_more),label:Text(expanded?'收起例句':'查看更多例句（'+examples.length.toString()+'）'))),
      if(examples.isNotEmpty)const Text('来源：Tatoeba 贡献者（CC BY 2.0 FR）及 JMdict 编辑例句索引。中文为直接关联译文，可能存在表达差异；例句义项仅供参考。',style:TextStyle(fontSize:11))
    ]);
  });
}
class ExampleItem extends StatefulWidget{
  final Entry entry;
  final SaveEntry onSave;
  const ExampleItem({super.key,required this.entry,required this.onSave});
  @override State<ExampleItem> createState()=>_ExampleItemState();
}
class _ExampleItemState extends State<ExampleItem>{
  String translated='',error='';
  List<Map<String,dynamic>> tokens=[];
  bool segmenting=false;
  Future<void> segment() async{setState(()=>segmenting=true);try{final result=await Morphology.analyze(value('japanese'));if(mounted)setState(()=>tokens=result);}catch(e){if(mounted)setState(()=>error='分词失败：'+e.toString());}finally{if(mounted)setState(()=>segmenting=false);}}
  bool busy=false;
  String value(String key)=>widget.entry[key]?.toString()??'';
  Future<void> translate() async{
    setState((){busy=true;error='';});
    try{final text=await translateOffline(value('japanese'),true);if(mounted)setState(()=>translated=text);}
    catch(e){if(mounted)setState(()=>error='离线翻译失败：'+e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  TextSpan highlighted(BuildContext context){
    final text=value('japanese'),surface=value('surface');
    final style=Theme.of(context).textTheme.bodyLarge;
    if(surface.isEmpty||!text.contains(surface))return TextSpan(text:text,style:style);
    final parts=text.split(surface);
    return TextSpan(style:style,children:[for(int i=0;i<parts.length;i++)...[
      if(i>0)TextSpan(text:surface,style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.bold)),
      TextSpan(text:parts[i])
    ]]);
  }
  Future<void> source(String id) async{if(id.isNotEmpty)await launchUrl(Uri.https('tatoeba.org','/en/sentences/show/'+id),mode:LaunchMode.externalApplication);}
  @override Widget build(BuildContext context){
    final ja=value('japanese'),cn=value('chinese'),en=value('english'),sense=value('sense');
    final meaning=cn.isNotEmpty?cn:translated.isNotEmpty?translated:en;
    return Container(margin:const EdgeInsets.only(top:12),padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerLow,borderRadius:BorderRadius.circular(16),border:Border.all(color:Theme.of(context).colorScheme.outlineVariant)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      SelectableText.rich(highlighted(context)),
      if(tokens.isNotEmpty)Wrap(spacing:3,runSpacing:4,children:[for(final token in tokens)ActionChip(label:Column(mainAxisSize:MainAxisSize.min,children:[if(Morphology.reading(token).isNotEmpty)Text(Morphology.reading(token),style:Theme.of(context).textTheme.labelSmall),Text(token['surface_form']?.toString()??'')]),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DictionaryPage(onSave:widget.onSave,initial:Morphology.base(token)))))]),
      TextButton.icon(onPressed:segmenting?null:tokens.isEmpty?segment:()=>setState(()=>tokens=[]),icon:const Icon(Icons.touch_app_outlined),label:Text(segmenting?'分词中…':tokens.isEmpty?'逐词查词 / 假名':'收起逐词查词')),
      if(cn.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:SelectableText(cn,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,height:1.5)))else...[
        if(en.isNotEmpty)Text(en,style:Theme.of(context).textTheme.bodySmall),
        if(translated.isNotEmpty)SelectableText('机器翻译：'+translated),
        if(translated.isEmpty)TextButton(onPressed:busy?null:translate,child:Text(busy?'翻译中…':'离线翻译为中文')),
        if(error.isNotEmpty)Text(error)
      ],
      if(sense.isNotEmpty)Text('JMdict 义项参考：'+sense,style:Theme.of(context).textTheme.bodySmall),
      Wrap(spacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[
        IconButton(tooltip:'朗读例句',onPressed:()=>speakText(ja),icon:const Icon(Icons.volume_up_outlined)),
        IconButton(tooltip:'复制例句',onPressed:()=>Clipboard.setData(ClipboardData(text:[ja,meaning].where((v)=>v.isNotEmpty).join('\n'))),icon:const Icon(Icons.copy_outlined)),
        IconButton(tooltip:'收藏例句',onPressed:()=>widget.onSave({'word':ja,'reading':'','meaning':meaning.isEmpty?'日语例句':meaning,'origin':'Tatoeba · '+value('id')+(translated.isNotEmpty&&cn.isEmpty?' · 机器翻译':''),'exampleSourceId':value('id')}),icon:const Icon(Icons.bookmark_add_outlined)),
        IconButton(tooltip:'句子分析及假名',onPressed:()=>analyzeSelection?.call(ja),icon:const Icon(Icons.segment)),
        TextButton(onPressed:()=>source(value('id')),child:Text(value('ja_author').isEmpty?'原句来源':'原句：'+value('ja_author'))),
        if(value('zh_id').isNotEmpty)TextButton(onPressed:()=>source(value('zh_id')),child:Text(value('zh_author').isEmpty?'译文来源':'译文：'+value('zh_author')))
      ]),
    ]));
  }
}
