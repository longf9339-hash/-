import 'dart:async';
import 'morphology.dart';
import 'package:kana_kit/kana_kit.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:epubx/epubx.dart';
import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

typedef Entry = Map<String,dynamic>;
typedef SaveEntry = void Function(Entry entry);
void Function(String)? translateSelection;
void Function(String)? analyzeSelection;

class DictionaryStore {
  static final DictionaryStore instance = DictionaryStore._();
  DictionaryStore._();
  Future<Database>? _builtin, _custom;
  Future<Database> builtin() => _builtin ??= _openBuiltin();
  Future<Database> custom() => _custom ??= _openCustom();
  Future<Database> _openBuiltin() async {
    final dir=await getDatabasesPath();
    await Directory(dir).create(recursive:true);
    final file=File('$dir/kotoba_zh_v7.sqlite');
    if(!await file.exists()){
      final asset=await rootBundle.load('assets/dictionary.sqlite');
      final tmp=File(file.path+'.tmp');
      await tmp.writeAsBytes(asset.buffer.asUint8List(asset.offsetInBytes,asset.lengthInBytes),flush:true);
      await tmp.rename(file.path);
    }
    return openDatabase(file.path,readOnly:true);
  }
  Future<Database> _openCustom() async {
    final dir=await getDatabasesPath();
    return openDatabase('$dir/kotoba_custom.sqlite',version:1,onCreate:(db,v) async {
      await db.execute('CREATE TABLE custom (origin TEXT NOT NULL, word TEXT NOT NULL, reading TEXT NOT NULL, meaning TEXT NOT NULL, PRIMARY KEY(origin,word,reading))');
      await db.execute('CREATE INDEX custom_word ON custom(word)');
    });
  }
  String _like(String q)=>q.replaceAll(r'\',r'\\').replaceAll('%',r'\%').replaceAll('_',r'\_');
  Future<List<Entry>> search(String term) async {
    final raw=term.trim();
    final q=RegExp(r'^[a-zA-Z]+$').hasMatch(raw)?const KanaKit().toHiragana(raw):raw;
    if(q.isEmpty)return [];
    final p=_like(q);
    final customDb=await custom();
    final mine=await customDb.rawQuery("SELECT * FROM custom WHERE word LIKE ? ESCAPE '\\' OR reading LIKE ? ESCAPE '\\' OR meaning LIKE ? ESCAPE '\\' ORDER BY CASE WHEN word=? OR reading=? THEN 0 ELSE 1 END, length(word) LIMIT 60",['$p%','$p%','%$p%',q,q]);
    final db=await builtin();
    final results=await db.rawQuery("SELECT e.* FROM entries e JOIN (SELECT entry_id, MIN(CASE WHEN form=? THEN 0 ELSE 1 END) AS rank FROM forms WHERE form LIKE ? ESCAPE '\\' GROUP BY entry_id ORDER BY rank LIMIT 200) f ON e.rowid=f.entry_id ORDER BY f.rank, CASE WHEN e.origin LIKE 'Tomoshi%' THEN 0 ELSE 1 END,length(e.word) LIMIT 80",[q,'$p%']);
    final zh=await db.rawQuery("SELECT * FROM entries WHERE meaning LIKE ? ESCAPE '\\' LIMIT 40",['%$p%']);
    final out=<Entry>[], seen=<String>{};
    for(final r in [...results,...mine,...zh]){
      final id=[r['origin'],r['word'],r['reading'],r['meaning']].join('\u0000');
      if(seen.add(id))out.add(Map<String,dynamic>.from(r));
    }
    if(results.isEmpty&&RegExp(r'[ぁ-ん]').hasMatch(q)){
      final candidates=<String>{};
      const endings={'られなかった':['る'],'られない':['る'],'なかった':['る','う','く','ぐ','す','つ','ぬ','ぶ','む'],'っている':['う','つ','る'],'った':['う','つ','る'],'いて':['く'],'いた':['く'],'いで':['ぐ'],'いだ':['ぐ'],'んで':['む','ぶ','ぬ'],'んだ':['む','ぶ','ぬ'],'して':['す','する'],'した':['す','する'],'ました':['る'],'ません':['る'],'て':['る'],'た':['る']};
      for(final e in endings.entries){if(q.endsWith(e.key)&&q.length>e.key.length){final stem=q.substring(0,q.length-e.key.length);for(final suffix in e.value){candidates.add(stem+suffix);}}}
      for(final candidate in candidates){final matches=await db.rawQuery('SELECT e.* FROM entries e JOIN forms f ON e.rowid=f.entry_id WHERE f.form=? LIMIT 8',[candidate]);for(final r in matches){final id=[r['origin'],r['word'],r['reading'],r['meaning']].join('|');if(seen.add(id))out.insert(0,{...r,'matchedFrom':q});}}
    }
    return out;
  }
  // Longest-match extraction from the bundled vocabulary; preserves original OCR separately.
  static bool valuable(Entry entry,{bool full=false}){
    final word=(entry['word']??'').toString().trim();
    final meaning=(entry['meaning']??'').toString().trim();
    if(word.isEmpty||meaning.isEmpty||!RegExp(r'[\u3040-\u30ff\u3400-\u9fff]').hasMatch(word))return false;
    if(full)return true;
    const stop={'は','が','を','に','で','と','も','の','へ','や','か','ね','よ','な','さ','て','た','だ','です','ます','ない','ある','いる','する','なる','こと','もの','これ','それ','あれ','ここ','そこ','ため','よう','から','まで','など','だけ','そして','しかし','という','について','今日','明日','昨日','私','僕','彼','彼女','さん','様','ちゃん','いい','良い','見る','行く','来る','思う','言う','できる','何','人','今','時','日','年','月','日本','中国','フォロー','いいね','コメント','シェア','保存','投稿','続きを読む','小紅書'};
    if(stop.contains(word)||word.length<2)return false;
    final pos=(entry['pos']??'').toString().toLowerCase();
    if(RegExp(r'^(particle|助詞|助動詞|auxiliary|pronoun|代名詞)([;；, ]|$)').hasMatch(pos))return false;
    return true;
  }
  Future<List<Entry>> extractWords(String text,{int limit=100,bool full=false}) async {
    text=text.replaceAll(RegExp(r'https?://\S+|[@#＠＃][^\s]+'),' ').replaceAll(RegExp(r'^\s*(?:小红书|小紅書|フォロー|いいね|点赞|关注|复制链接|打开APP)[\s\d:：]*$',multiLine:true),' ');
    final db=await builtin();
    if(!full){
      try{
        final tokens=await Morphology.analyze(text);
        final result=<Entry>[],seen=<String>{};
        final terms=<String>{};
        for(final t in tokens){if(Morphology.meaningful(t)){final base=Morphology.base(t);if(base.isNotEmpty)terms.add(base);}}
        final lookup=<String,Entry>{};
        final list=terms.toList();
        for(int offset=0;offset<list.length;offset+=200){
          final batch=list.skip(offset).take(200).toList();
          final sql='SELECT f.form,e.* FROM forms f JOIN entries e ON e.rowid=f.entry_id WHERE f.form IN ('+List.filled(batch.length,'?').join(',')+') ORDER BY CASE WHEN e.word=f.form THEN 0 ELSE 1 END,e.rowid';
          for(final r in await db.rawQuery(sql,batch)){final key=r['form'].toString();final item=Map<String,dynamic>.from(r)..remove('form');if(valuable(item))lookup.putIfAbsent(key,()=>item);}
        }
        for(final t in tokens){
          if(!Morphology.meaningful(t))continue;
          final base=Morphology.base(t),item=lookup[base];
          if(item!=null&&seen.add(item['word'].toString()+'|'+item['reading'].toString()))result.add({...item,'matchedFrom':t['surface_form'],'morphologyPos':t['pos']});
          if(result.length>=limit)break;
        }
        if(result.isNotEmpty)return result;
      }catch(e){debugPrint('Morphology fallback: '+e.toString());}
    }
    final fragments=RegExp(r'[\u3040-\u30ff\u3400-\u9fff々ー]+').allMatches(text).map((m)=>m.group(0)!).take(120);
    final phrases=<String>[];
    for(final f in fragments){if(f.length>300){phrases.add(f.substring(0,300));}else{phrases.add(f);}}
    final candidates=<String>{};
    for(final phrase in phrases){for(int i=0;i<phrase.length&&candidates.length<12000;i++){for(int n=1;n<=14&&i+n<=phrase.length;n++){candidates.add(phrase.substring(i,i+n));}}}
    final found=<String,Entry>{};
    final all=candidates.toList();
    for(int offset=0;offset<all.length;offset+=250){
      final batch=all.skip(offset).take(250).toList();
      final sql='SELECT f.form,e.* FROM forms f JOIN entries e ON e.rowid=f.entry_id WHERE f.form IN ('+List.filled(batch.length,'?').join(',')+') ORDER BY CASE WHEN f.form=e.word THEN 0 ELSE 1 END,e.rowid';
      for(final r in await db.rawQuery(sql,batch)){final term=r['form'].toString();found.putIfAbsent(term,()=>Map<String,dynamic>.from(r)..remove('form'));}
    }
    final out=<Entry>[],seen=<String>{};
    for(final phrase in phrases){
      int i=0;
      while(i<phrase.length&&out.length<limit){
        Entry? match;int size=1;
        for(int n=14;n>=1;n--){if(i+n<=phrase.length){final candidate=found[phrase.substring(i,i+n)];if(candidate!=null){match=candidate;size=n;break;}}}
        if(match!=null&&valuable(match,full:full)&&seen.add(match['word'].toString()+'|'+match['reading'].toString()))out.add(match);
        i+=size;
      }
    }
    return out;
  }
  Future<List<Map<String,dynamic>>> rubySegments(Entry entry) async{
    try{
      final db=await builtin(),word=entry['word']?.toString()??'',reading=entry['reading']?.toString()??'';
      final rows=await db.rawQuery('SELECT reading,segments FROM ruby_data WHERE word=? ORDER BY reading=? DESC LIMIT 8',[word,reading]);
      if(rows.isEmpty)return [];
      final selected=rows.where((r)=>reading.split(' / ').contains(r['reading'])).firstOrNull;
      if(selected==null&&rows.length>1)return [];
      final data=jsonDecode((selected??rows.first)['segments'].toString()) as List;
      return data.whereType<Map>().map((r)=>Map<String,dynamic>.from(r)).toList();
    }catch(_){return [];}
  }
  Future<List<String>> kanjiStrokes(String char) async{
    final db=await builtin();
    final cols=(await db.rawQuery('PRAGMA table_info(kanji_strokes)')).map((r)=>r['name'].toString()).toSet();
    final keys=['kanji','literal','character','char','word','codepoint','unicode','id'].where(cols.contains).toList();
    if(keys.isEmpty)return [];
    final code=char.runes.first,hex=char.runes.first.toRadixString(16);
    final conditions=keys.map((k)=>'"$k" IN (?,?,?,?)').join(' OR ');
    final args=<Object?>[for(final k in keys)...[char,code,hex,hex.padLeft(5,'0')]];
    final order=['stroke_index','stroke_order','stroke_no','stroke_num','idx','seq','n','ordinal','position'].where(cols.contains).firstOrNull;
    final rows=await db.rawQuery('SELECT * FROM kanji_strokes WHERE '+conditions+(order==null?'':' ORDER BY "$order"')+' LIMIT 100',args);
    final result=<String>[];
    final pattern=RegExp(r'^[Mm][0-9.,\s+\-EeMmLlHhVvCcSsQqTtAaZz]+$');
    void collect(dynamic value){
      if(value is List){for(final v in value){collect(v);}}
      else if(value is Map){for(final e in value.entries){if(['d','path','paths','strokes','stroke_paths','data','svg_path'].contains(e.key.toString()))collect(e.value);}}
      else if(value is String){
        final v=value.trim();
        if(pattern.hasMatch(v)){result.add(v);return;}
        if(v.startsWith('[')||v.startsWith('{')){try{collect(jsonDecode(v));}catch(_){}}
        else if(v.contains('<path')){for(final m in RegExp(r'''<path\b[^>]*\bd=["']([^"']+)["']''').allMatches(v)){collect(m.group(1));}}
      }
    }
    for(final row in rows){for(final key in ['d','path','paths','strokes','stroke_paths','data','svg','svg_path']){if(row[key]!=null)collect(row[key]);}}
    return result.toSet().toList();
  }
  Future<Map<String,List<Map<String,Object?>>>> enrichment(Entry entry) async {
    final db=await builtin(), id=entry['source_id']?.toString()??'', word=entry['word']?.toString()??'';
    final out=<String,List<Map<String,Object?>>>{};
    for(final t in {'jpn_defs':'日语释义','zh_variant_note':'写法辨析','word_relations_analysis':'近义词及语体辨析','verb_pairs':'自他动词配对','verb_pairs_note':'自他动词辨析','vocab_jlpt':'JLPT 参考等级','freq_rank':'词频参考','cn_contrast':'中日词汇辨析'}.entries){
      try{
        final cols=(await db.rawQuery('PRAGMA table_info("'+t.key+'")')).map((r)=>r['name'].toString()).toSet();
        final conditions=<String>[],args=<Object?>[];
        if(id.isNotEmpty){for(final c in ['entry_id','id','from_id','to_id','transitive_id','intransitive_id','trans_id','intrans_id','entry_id_a','entry_id_b','source_id','target_id']){if(cols.contains(c)){conditions.add('"$c" IN (?,?)');args.addAll([id,int.tryParse(id)??id]);}}}
        for(final c in ['word','term','ja','keyword','headword']){if(cols.contains(c)&&word.isNotEmpty){conditions.add('"$c"=?');args.add(word);}}
        if(conditions.isEmpty)continue;
        final rows=await db.rawQuery('SELECT * FROM "'+t.key+'" WHERE '+conditions.join(' OR ')+' LIMIT 4',args);
        if(rows.isNotEmpty)out[t.value]=rows;
      }catch(_){}
    }
    return out;
  }
  Future<void> insert(String origin,List<Entry> entries) async {
    final db=await custom();
    await db.transaction((txn) async {
      final batch=txn.batch();
      for(final row in entries){
        final word=(row['word']??'').toString().trim(), reading=(row['reading']??'').toString().trim(), meaning=(row['meaning']??'').toString().trim();
        if(word.isEmpty||meaning.isEmpty)continue;
        if(word.length>200||reading.length>200||meaning.length>30000)continue;
        batch.insert('custom',{'origin':origin,'word':word,'reading':reading,'meaning':meaning},conflictAlgorithm:ConflictAlgorithm.replace);
      }
      await batch.commit(noResult:true);
    });
  }
  Future<List<Map<String,Object?>>> groups() async => (await custom()).rawQuery('SELECT origin,COUNT(*) AS count FROM custom GROUP BY origin ORDER BY origin');
  Future<void> remove(String origin) async {await (await custom()).delete('custom',where:'origin=?',whereArgs:[origin]);}
  static List<Entry> parse(String input,String extension) {
    final s=input.replaceFirst('\uFEFF','');
    final out=<Entry>[];
    if(extension=='json'){
      final data=jsonDecode(s);
      if(data is List){
        for(final v in data){if(v is Map&&v['word'] is String&&v['meaning'] is String)out.add({'word':v['word'],'reading':v['reading']?.toString()??'','meaning':v['meaning']});}
      } else if(data is Map){
        for(final e in data.entries){
          if(e.value is! String)continue;
          final text=(e.value as String).trim();
          final m=RegExp(r'^[(（]([^）)]+)[)）]\s*(.+)$',dotAll:true).firstMatch(text);
          out.add({'word':e.key.toString(),'reading':m?.group(1)??'','meaning':m?.group(2)??text});
        }
      }else{throw const FormatException('需要 JSON 对象或词条数组');}
    }else{
      for(final line in const LineSplitter().convert(s)){
        if(line.trim().isEmpty)continue;
        final fields=line.split('\t');
        if(fields.length<2||fields.first.toLowerCase()=='word'||fields.first=='单词')continue;
        out.add({'word':fields[0],'reading':fields.length>=3?fields[1]:'','meaning':fields.length>=3?fields.skip(2).join('\t'):fields[1]});
      }
    }
    final clean=out.where((r)=>(r['word'] as String).trim().isNotEmpty&&(r['meaning'] as String).trim().isNotEmpty&&(r['word'] as String).length<=200&&(r['reading'] as String).length<=200&&(r['meaning'] as String).length<=30000).toList();
    if(clean.isEmpty)throw const FormatException('没有可导入的词条');
    if(clean.length>250000)throw const FormatException('单次最多导入 25 万词条');
    return clean;
  }
}

class DictionaryPage extends StatefulWidget{
  final SaveEntry onSave;
  final String initial;
  const DictionaryPage({super.key,required this.onSave,this.initial=''});
  @override State<DictionaryPage> createState()=>_DictionaryPageState();
}
class _DictionaryPageState extends State<DictionaryPage>{
  late final TextEditingController input;
  final store=DictionaryStore.instance;
  Timer? debounce;
  int request=0;
  bool working=false, searching=false;
  String error='';
  List<Entry> results=[];
  @override void initState(){super.initState();input=TextEditingController(text:widget.initial);if(widget.initial.isNotEmpty)unawaited(search());}
  @override void dispose(){debounce?.cancel();input.dispose();super.dispose();}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> search() async {
    final n=++request, term=input.text.trim();
    if(!mounted)return;
    setState((){searching=term.isNotEmpty;error='';if(term.isEmpty)results=[];});
    if(term.isEmpty)return;
    try{final r=await store.search(term);if(mounted&&request==n)setState(()=>results=r);}
    catch(e){if(mounted&&request==n)setState(()=>error='辞书查询失败：$e');}
    finally{if(mounted&&request==n)setState(()=>searching=false);}
  }
  Future<void> importWords() async {
    setState(()=>working=true);
    try{
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json','tsv','txt'],withData:false);
      if(picked==null)return;
      final f=picked.files.single;
      if(f.size>50*1024*1024||f.path==null)throw Exception('请选择 50 MB 以内的本地词库');
      final entries=DictionaryStore.parse(await File(f.path!).readAsString(),(f.extension??'').toLowerCase());
      await store.insert('自定义 · '+f.name,entries);
      message('已处理 '+entries.length.toString()+' 条词汇，重复词条自动覆盖');
      await search();
    }catch(e){message('导入失败：$e');}finally{if(mounted)setState(()=>working=false);}
  }
  Future<void> addWord() async {
    final w=TextEditingController(text:input.text.trim()),r=TextEditingController(),m=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('添加自定义词条'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:w,decoration:const InputDecoration(labelText:'日语单词')),
      TextField(controller:r,decoration:const InputDecoration(labelText:'假名')),
      TextField(controller:m,minLines:2,maxLines:5,decoration:const InputDecoration(labelText:'释义'))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('保存'))]));
    final entry={'word':w.text.trim(),'reading':r.text.trim(),'meaning':m.text.trim()};
    w.dispose();r.dispose();m.dispose();
    if(ok!=true||!mounted)return;
    if(entry['word']!.isEmpty||entry['meaning']!.isEmpty||entry['word']!.length>200||entry['reading']!.length>200||entry['meaning']!.length>30000){message('请输入有效单词及释义');return;}
    try{await store.insert('自定义 · 我的辞书',[entry]);if(!mounted)return;input.text=entry['word']!;await search();message('已保存到我的辞书');}catch(e){message('保存失败：$e');}
  }
  Future<void> manage() async {
    try{
      final groups=await store.groups();
      if(!mounted)return;
      final selected=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('词库管理'),children:[
        const ListTile(title:Text('内置中日辞书'),subtitle:Text('内置，不可删除')),
        if(groups.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('尚未导入自定义词库')),
        ...groups.map((g)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,g['origin'].toString()),child:ListTile(contentPadding:EdgeInsets.zero,title:Text(g['origin'].toString()),subtitle:Text(g['count'].toString()+' 条'),trailing:const Icon(Icons.delete_outline)))),
        SimpleDialogOption(onPressed:()=>Navigator.pop(c),child:const Text('关闭'))
      ]));
      if(selected==null||!mounted)return;
      final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('删除此自定义词库？'),content:Text(selected),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('删除'))]));
      if(yes==true){await store.remove(selected);await search();}
    }catch(e){message('操作失败：$e');}
  }
  Future<void> online() async {
    final q=input.text.trim();if(q.isEmpty){message('请输入要查询的单词');return;}
    try{final uri=Uri.https('www.bing.com','/search',{'q':'$q 日语 辞典 意味 中文'});
      if(!await launchUrl(uri,mode:LaunchMode.externalApplication))message('无法打开浏览器');
    }catch(e){message('无法打开在线查询');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('辞書 · 离线辞书'),actions:[
    IconButton(tooltip:'词库管理',onPressed:working?null:manage,icon:const Icon(Icons.settings_outlined)),
    IconButton(tooltip:'导入词库',onPressed:working?null:importWords,icon:const Icon(Icons.file_download_outlined))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:working?null:addWord,icon:const Icon(Icons.add),label:const Text('添加词条')),
    body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:TextField(controller:input,textInputAction:TextInputAction.search,onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),onSubmitted:(_){FocusManager.instance.primaryFocus?.unfocus();search();},onChanged:(_){debounce?.cancel();request++;debounce=Timer(const Duration(milliseconds:300),search);},decoration:InputDecoration(prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(onPressed:(){input.clear();search();},icon:const Icon(Icons.clear)),hintText:'日语、假名或中文（中文词库）',border:OutlineInputBorder(borderRadius:BorderRadius.circular(16))))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[Expanded(child:OutlinedButton.icon(onPressed:online,icon:const Icon(Icons.language),label:const Text('在线搜索'))),const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:working?null:importWords,icon:const Icon(Icons.upload_file),label:const Text('导入辞书')))])),
      if(working||searching)const LinearProgressIndicator(),
      if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(error)),
      Expanded(child:ListView(keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,padding:const EdgeInsets.fromLTRB(12,8,12,88),children:[
        if(input.text.trim().isEmpty)const Card(child:ListTile(title:Text('内置中日辞书'),subtitle:Text('无需网络或 AI 密钥。可导入日中 JSON / TSV。在线搜索将打开浏览器。'))),
        if(input.text.trim().isNotEmpty&&!searching&&error.isEmpty&&results.isEmpty)const ListTile(title:Text('本地没有找到词条'),subtitle:Text('试试原形、假名，或者使用在线搜索。')),
        ...results.map((r)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(r['word'].toString(),style:Theme.of(context).textTheme.titleLarge)),IconButton(tooltip:'加入单词本',onPressed:()=>widget.onSave(r),icon:const Icon(Icons.bookmark_add_outlined))]),
          if((r['reading']??'').toString().isNotEmpty)Text(r['reading'].toString(),style:TextStyle(color:Theme.of(context).colorScheme.primary)),
          const SizedBox(height:6),SelectableText(r['meaning'].toString(),contextMenuBuilder:(c,state){
          final sel=state.textEditingValue.selection;
          final selected=sel.isValid&&!sel.isCollapsed?sel.textInside(state.textEditingValue.text):'';
          return AdaptiveTextSelectionToolbar.buttonItems(anchors:state.contextMenuAnchors,buttonItems:[
            ...state.contextMenuButtonItems,
            if(selected.isNotEmpty)ContextMenuButtonItem(label:'翻译',onPressed:(){ContextMenuController.removeAny();translateSelection?.call(selected);}),
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'句子分析',onPressed:(){ContextMenuController.removeAny();analyzeSelection?.call(selected);}),
            if(selected.isNotEmpty)ContextMenuButtonItem(label:'查辞书',onPressed:(){ContextMenuController.removeAny();Navigator.push(context,MaterialPageRoute(builder:(_)=>DictionaryPage(onSave:widget.onSave,initial:selected)));})
          ]);
        }),const SizedBox(height:8),Text(r['origin'].toString(),style:Theme.of(context).textTheme.bodySmall)
        ])))),
        const Padding(padding:EdgeInsets.all(8),child:Text('KotobaNote 中文基础词库 · 支持自定义中日词库。')),
        Align(alignment:Alignment.centerLeft,child:TextButton(onPressed:()=>launchUrl(Uri.parse('https://www.edrdg.org/edrdg/licence.html'),mode:LaunchMode.externalApplication),child:const Text('辞书许可与来源')))
      ]))
    ])));
}

String chapterText(String source){
  final doc=html.parse(source);
  for(final e in doc.querySelectorAll('script,style,head,rt,rp,noscript')){e.remove();}
  final b=StringBuffer();
  const blocks={'p','div','section','article','h1','h2','h3','h4','h5','h6','li','blockquote','pre','tr','br','hr'};
  void visit(dom.Node n){
    if(n is dom.Text){b.write(n.data);return;}
    final block=n is dom.Element&&blocks.contains(n.localName);
    if(block)b.write('\n');
    for(final child in n.nodes){visit(child);}
    if(block)b.write('\n');
  }
  if(doc.body!=null)visit(doc.body!);
  return b.toString().replaceAll(RegExp(r'[ \t]+'),' ').replaceAll(RegExp(r'\n[ \t]+'),'\n').replaceAll(RegExp(r'\n{3,}'),'\n\n').trim();
}

class BooksPage extends StatefulWidget{
  final SaveEntry onSave;
  const BooksPage({super.key,required this.onSave});
  @override State<BooksPage> createState()=>_BooksPageState();
}
class _BooksPageState extends State<BooksPage>{
  List<Entry> books=[];bool busy=true;String error='';
  Future<Directory> folder() async {final base=await getApplicationDocumentsDirectory();return Directory(base.path+'/kotoba_books').create(recursive:true);}
  @override void initState(){super.initState();unawaited(refresh());}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> refresh() async{
    try{final root=await folder(), list=<Entry>[];
      await for(final e in root.list(followLinks:false)){
        if(e is! Directory||e.path.endsWith('.tmp'))continue;
        final meta=File(e.path+'/meta.json');
        if(await meta.exists()){try{final m=Map<String,dynamic>.from(jsonDecode(await meta.readAsString()) as Map);m['path']=e.path;list.add(m);}catch(_){}}
      }
      list.sort((a,b)=>(b['created'] as int).compareTo(a['created'] as int));
      if(mounted)setState((){books=list;error='';});
    }catch(e){if(mounted)setState(()=>error='读取书架失败：$e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> importBook() async{
    setState(()=>busy=true);
    Directory? temp;
    try{
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['epub'],withData:false);
      if(picked==null)return;
      final f=picked.files.single;
      if(f.path==null||f.size>40*1024*1024)throw Exception('请选择 40 MB 以内的无 DRM EPUB');
      final bytes=await File(f.path!).readAsBytes();
      final book=await EpubReader.readBook(bytes);
      final chapters=<Entry>[];
      int total=0;
      final seen=<String>{};
      void append(String title,String? content){
        if(content==null||content.isEmpty)return;
        final text=chapterText(content);
        if(text.isEmpty||!seen.add(text))return;
        total+=text.length;if(total>8000000||chapters.length>=10000)throw Exception('书籍正文过大');
        final parts=<String>[];var offset=0;
        while(offset<text.length){var end=offset+18000;if(end>=text.length)end=text.length;else{final cut=text.lastIndexOf('\n',end);if(cut>offset+4000)end=cut+1;else if(end>offset&&text.codeUnitAt(end-1)>=0xD800&&text.codeUnitAt(end-1)<=0xDBFF)end--;}
          parts.add(text.substring(offset,end));offset=end;
        }
        for(var i=0;i<parts.length;i++){chapters.add({'title':parts.length>1?title+' ('+(i+1).toString()+'/'+parts.length.toString()+')':title,'text':parts[i]});}
      }
      void visit(List<EpubChapter>? nodes){
        for(final node in nodes??<EpubChapter>[]){append(node.Title??'章节',node.HtmlContent);visit(node.SubChapters);}
      }
      visit(book.Chapters);
      if(chapters.isEmpty){
        final files=book.Content?.Html;
        if(files!=null){for(final e in files.entries){append(e.key,e.value.Content);}}
      }
      if(chapters.isEmpty)throw Exception('未找到可阅读的文字，可能为扫描版、加密书籍或不支持的版式');
      final root=await folder();
      final id='book_'+DateTime.now().microsecondsSinceEpoch.toString();
      temp=await Directory(root.path+'/$id.tmp').create();
      final title=(book.Title??'').trim();
      final meta={'id':id,'title':title.isEmpty?f.name:title,'author':book.Author??'','created':DateTime.now().millisecondsSinceEpoch,'count':chapters.length};
      await File(temp.path+'/original.epub').writeAsBytes(bytes,flush:true);
      await File(temp.path+'/chapters.json').writeAsString(jsonEncode(chapters),flush:true);
      await File(temp.path+'/meta.json').writeAsString(jsonEncode(meta),flush:true);
      await temp.rename(root.path+'/$id');temp=null;
      message('已导入，可以离线阅读');await refresh();
    }catch(e){message('导入失败：$e');}
    finally{if(temp!=null&&await temp.exists())await temp.delete(recursive:true);if(mounted)setState(()=>busy=false);}
  }
  Future<void> open(Entry book) async {
    try{final data=jsonDecode(await File(book['path'].toString()+'/chapters.json').readAsString()) as List;
      if(data.isEmpty)throw Exception('书籍无正文');
      final prefs=await SharedPreferences.getInstance();if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>ReaderPage(book:book,chapters:data.map((v)=>Map<String,dynamic>.from(v as Map)).toList(),prefs:prefs,onSave:widget.onSave)));
      if(mounted)setState((){});
    }catch(e){message('打开失败：$e');}
  }
  Future<void> remove(Entry book) async{
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('删除本地书籍？'),content:Text(book['title'].toString()),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('删除'))]));
    if(yes!=true||!mounted)return;
    try{await Directory(book['path'].toString()).delete(recursive:true);await refresh();}catch(e){message('删除失败：$e');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('本地书架')),floatingActionButton:FloatingActionButton.extended(onPressed:busy?null:importBook,icon:const Icon(Icons.add),label:const Text('导入 EPUB')),body:SafeArea(child:Column(children:[
    if(busy)const LinearProgressIndicator(),
    if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(error)),
    const Padding(padding:EdgeInsets.all(12),child:Text('书籍保存在设备中，不需要网络。支持无 DRM 文字版 EPUB。')),
    Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(12,0,12,88),children:[
      if(books.isEmpty&&!busy)const Card(child:ListTile(leading:Icon(Icons.menu_book),title:Text('书架还是空的'),subtitle:Text('点击导入，选择手机里的 .epub 文件。'))),
      ...books.map((b)=>Card(child:ListTile(leading:const Icon(Icons.book_outlined),title:Text(b['title'].toString()),subtitle:Text([b['author'],b['count'].toString()+' 个章节/段落'].where((v)=>v.toString().isNotEmpty).join(' · ')),onTap:busy?null:()=>open(b),trailing:IconButton(tooltip:'删除',onPressed:busy?null:()=>remove(b),icon:const Icon(Icons.delete_outline)))))
    ]))
  ])));
}

class ReaderPage extends StatefulWidget{
  final Entry book;
  final List<Entry> chapters;
  final SharedPreferences prefs;
  final SaveEntry onSave;
  const ReaderPage({super.key,required this.book,required this.chapters,required this.prefs,required this.onSave});
  @override State<ReaderPage> createState()=>_ReaderPageState();
}
class _ReaderPageState extends State<ReaderPage>{
  late int index;late double font;
  final scroll=ScrollController();
  Timer? timer;
  String get key=>'reader_'+widget.book['id'].toString();
  @override void initState(){
    super.initState();
    index=(widget.prefs.getInt(key+'_chapter')??0).clamp(0,widget.chapters.length-1).toInt();
    font=(widget.prefs.getDouble(key+'_font')??19).clamp(14,32).toDouble();
    WidgetsBinding.instance.addPostFrameCallback((_){restore();});
    scroll.addListener(()=>schedule());
  }
  void restore(){if(!mounted||!scroll.hasClients)return;final offset=widget.prefs.getDouble(key+'_offset')??0;scroll.jumpTo(offset.clamp(0,scroll.position.maxScrollExtent).toDouble());}
  void schedule(){timer?.cancel();timer=Timer(const Duration(milliseconds:350),save);}
  void save(){unawaited(widget.prefs.setInt(key+'_chapter',index));unawaited(widget.prefs.setDouble(key+'_font',font));if(scroll.hasClients)unawaited(widget.prefs.setDouble(key+'_offset',scroll.offset));}
  @override void dispose(){timer?.cancel();save();scroll.dispose();super.dispose();}
  void go(int value){if(value<0||value>=widget.chapters.length)return;timer?.cancel();setState(()=>index=value);if(scroll.hasClients)scroll.jumpTo(0);save();}
  Future<void> toc() async {
    final chosen=await showModalBottomSheet<int>(context:context,builder:(c)=>ListView.builder(itemCount:widget.chapters.length,itemBuilder:(_,i)=>ListTile(selected:index==i,title:Text(widget.chapters[i]['title'].toString()),onTap:()=>Navigator.pop(c,i))));
    if(chosen!=null&&mounted)go(chosen);
  }
  void lookup(String term){final q=term.trim();if(q.isEmpty)return;Navigator.push(context,MaterialPageRoute(builder:(_)=>DictionaryPage(onSave:widget.onSave,initial:q)));}
  @override Widget build(BuildContext context){
    final chapter=widget.chapters[index], text=chapter['text'].toString();
    return Scaffold(appBar:AppBar(title:Text(widget.book['title'].toString(),maxLines:1,overflow:TextOverflow.ellipsis),actions:[
      IconButton(tooltip:'目录',onPressed:toc,icon:const Icon(Icons.list)),
      IconButton(tooltip:'缩小字号',onPressed:font<=14?null:(){setState(()=>font-=1);save();},icon:const Icon(Icons.text_decrease)),
      IconButton(tooltip:'放大字号',onPressed:font>=32?null:(){setState(()=>font+=1);save();},icon:const Icon(Icons.text_increase))
    ]),body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,16,8),child:Text(chapter['title'].toString(),style:Theme.of(context).textTheme.titleMedium,maxLines:2,overflow:TextOverflow.ellipsis)),
      Expanded(child:SingleChildScrollView(controller:scroll,padding:const EdgeInsets.fromLTRB(20,10,20,24),child:SelectableText(text,key:ValueKey(index),style:TextStyle(fontSize:font,height:1.85),contextMenuBuilder:(c,state){
        final sel=state.textEditingValue.selection;
        final selected=sel.isValid&&!sel.isCollapsed&&sel.start>=0&&sel.end<=text.length?sel.textInside(text):'';
        return AdaptiveTextSelectionToolbar.buttonItems(anchors:state.contextMenuAnchors,buttonItems:[
          ...state.contextMenuButtonItems,
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'翻译',onPressed:(){ContextMenuController.removeAny();translateSelection?.call(selected);}),
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'句子分析',onPressed:(){ContextMenuController.removeAny();analyzeSelection?.call(selected);}),
          if(selected.trim().isNotEmpty&&selected.length<=200)ContextMenuButtonItem(label:'查辞书',onPressed:(){ContextMenuController.removeAny();lookup(selected);})
        ]);
      }))),
      const Divider(height:1),
      Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
        TextButton.icon(onPressed:index==0?null:()=>go(index-1),icon:const Icon(Icons.chevron_left),label:const Text('上一章')),
        Text((index+1).toString()+' / '+widget.chapters.length.toString()),
        TextButton.icon(onPressed:index==widget.chapters.length-1?null:()=>go(index+1),icon:const Icon(Icons.chevron_right),label:const Text('下一章'))
      ])
    ])));
  }
}
,multiLine:true),' ');
    final db=await builtin();
    if(!full){
      try{
        final tokens=await Morphology.analyze(text);
        final result=<Entry>[],seen=<String>{};
        final terms=<String>{};
        for(final t in tokens){if(Morphology.meaningful(t)){final base=Morphology.base(t);if(base.isNotEmpty)terms.add(base);}}
        final lookup=<String,Entry>{};
        final list=terms.toList();
        for(int offset=0;offset<list.length;offset+=200){
          final batch=list.skip(offset).take(200).toList();
          final sql='SELECT f.form,e.* FROM forms f JOIN entries e ON e.rowid=f.entry_id WHERE f.form IN ('+List.filled(batch.length,'?').join(',')+') ORDER BY CASE WHEN e.word=f.form THEN 0 ELSE 1 END,e.rowid';
          for(final r in await db.rawQuery(sql,batch)){final key=r['form'].toString();final item=Map<String,dynamic>.from(r)..remove('form');if(valuable(item))lookup.putIfAbsent(key,()=>item);}
        }
        for(final t in tokens){
          if(!Morphology.meaningful(t))continue;
          final base=Morphology.base(t),item=lookup[base];
          if(item!=null&&seen.add(item['word'].toString()+'|'+item['reading'].toString()))result.add({...item,'matchedFrom':t['surface_form'],'morphologyPos':t['pos']});
          if(result.length>=limit)break;
        }
        if(result.isNotEmpty)return result;
      }catch(e){debugPrint('Morphology fallback: '+e.toString());}
    }
    final fragments=RegExp(r'[\u3040-\u30ff\u3400-\u9fff々ー]+').allMatches(text).map((m)=>m.group(0)!).take(120);
    final phrases=<String>[];
    for(final f in fragments){if(f.length>300){phrases.add(f.substring(0,300));}else{phrases.add(f);}}
    final candidates=<String>{};
    for(final phrase in phrases){for(int i=0;i<phrase.length&&candidates.length<12000;i++){for(int n=1;n<=14&&i+n<=phrase.length;n++){candidates.add(phrase.substring(i,i+n));}}}
    final found=<String,Entry>{};
    final all=candidates.toList();
    for(int offset=0;offset<all.length;offset+=250){
      final batch=all.skip(offset).take(250).toList();
      final sql='SELECT f.form,e.* FROM forms f JOIN entries e ON e.rowid=f.entry_id WHERE f.form IN ('+List.filled(batch.length,'?').join(',')+') ORDER BY CASE WHEN f.form=e.word THEN 0 ELSE 1 END,e.rowid';
      for(final r in await db.rawQuery(sql,batch)){final term=r['form'].toString();found.putIfAbsent(term,()=>Map<String,dynamic>.from(r)..remove('form'));}
    }
    final out=<Entry>[],seen=<String>{};
    for(final phrase in phrases){
      int i=0;
      while(i<phrase.length&&out.length<limit){
        Entry? match;int size=1;
        for(int n=14;n>=1;n--){if(i+n<=phrase.length){final candidate=found[phrase.substring(i,i+n)];if(candidate!=null){match=candidate;size=n;break;}}}
        if(match!=null&&valuable(match,full:full)&&seen.add(match['word'].toString()+'|'+match['reading'].toString()))out.add(match);
        i+=size;
      }
    }
    return out;
  }
  Future<List<String>> kanjiStrokes(String char) async{
    final db=await builtin();
    final cols=(await db.rawQuery('PRAGMA table_info(kanji_strokes)')).map((r)=>r['name'].toString()).toSet();
    final keys=['kanji','literal','character','char','word','codepoint','unicode','id'].where(cols.contains).toList();
    if(keys.isEmpty)return [];
    final code=char.runes.first,hex=char.runes.first.toRadixString(16);
    final conditions=keys.map((k)=>'"$k" IN (?,?,?,?)').join(' OR ');
    final args=<Object?>[for(final k in keys)...[char,code,hex,hex.padLeft(5,'0')]];
    final order=['stroke_index','stroke_order','stroke_no','stroke_num','idx','seq','n','ordinal','position'].where(cols.contains).firstOrNull;
    final rows=await db.rawQuery('SELECT * FROM kanji_strokes WHERE '+conditions+(order==null?'':' ORDER BY "$order"')+' LIMIT 100',args);
    final result=<String>[];
    final pattern=RegExp(r'^[Mm][0-9.,\s+\-EeMmLlHhVvCcSsQqTtAaZz]+$');
    void collect(dynamic value){
      if(value is List){for(final v in value){collect(v);}}
      else if(value is Map){for(final e in value.entries){if(['d','path','paths','strokes','stroke_paths','data','svg_path'].contains(e.key.toString()))collect(e.value);}}
      else if(value is String){
        final v=value.trim();
        if(pattern.hasMatch(v)){result.add(v);return;}
        if(v.startsWith('[')||v.startsWith('{')){try{collect(jsonDecode(v));}catch(_){}}
        else if(v.contains('<path')){for(final m in RegExp(r'''<path\b[^>]*\bd=["']([^"']+)["']''').allMatches(v)){collect(m.group(1));}}
      }
    }
    for(final row in rows){for(final key in ['d','path','paths','strokes','stroke_paths','data','svg','svg_path']){if(row[key]!=null)collect(row[key]);}}
    return result.toSet().toList();
  }
  Future<Map<String,List<Map<String,Object?>>>> enrichment(Entry entry) async {
    final db=await builtin(), id=entry['source_id']?.toString()??'', word=entry['word']?.toString()??'';
    final out=<String,List<Map<String,Object?>>>{};
    for(final t in {'jpn_defs':'日语释义','zh_variant_note':'写法辨析','word_relations_analysis':'近义词及语体辨析','verb_pairs':'自他动词配对','verb_pairs_note':'自他动词辨析','vocab_jlpt':'JLPT 参考等级','freq_rank':'词频参考','cn_contrast':'中日词汇辨析'}.entries){
      try{
        final cols=(await db.rawQuery('PRAGMA table_info("'+t.key+'")')).map((r)=>r['name'].toString()).toSet();
        final conditions=<String>[],args=<Object?>[];
        if(id.isNotEmpty){for(final c in ['entry_id','id','from_id','to_id','transitive_id','intransitive_id','trans_id','intrans_id','entry_id_a','entry_id_b','source_id','target_id']){if(cols.contains(c)){conditions.add('"$c" IN (?,?)');args.addAll([id,int.tryParse(id)??id]);}}}
        for(final c in ['word','term','ja','keyword','headword']){if(cols.contains(c)&&word.isNotEmpty){conditions.add('"$c"=?');args.add(word);}}
        if(conditions.isEmpty)continue;
        final rows=await db.rawQuery('SELECT * FROM "'+t.key+'" WHERE '+conditions.join(' OR ')+' LIMIT 4',args);
        if(rows.isNotEmpty)out[t.value]=rows;
      }catch(_){}
    }
    return out;
  }
  Future<void> insert(String origin,List<Entry> entries) async {
    final db=await custom();
    await db.transaction((txn) async {
      final batch=txn.batch();
      for(final row in entries){
        final word=(row['word']??'').toString().trim(), reading=(row['reading']??'').toString().trim(), meaning=(row['meaning']??'').toString().trim();
        if(word.isEmpty||meaning.isEmpty)continue;
        if(word.length>200||reading.length>200||meaning.length>30000)continue;
        batch.insert('custom',{'origin':origin,'word':word,'reading':reading,'meaning':meaning},conflictAlgorithm:ConflictAlgorithm.replace);
      }
      await batch.commit(noResult:true);
    });
  }
  Future<List<Map<String,Object?>>> groups() async => (await custom()).rawQuery('SELECT origin,COUNT(*) AS count FROM custom GROUP BY origin ORDER BY origin');
  Future<void> remove(String origin) async {await (await custom()).delete('custom',where:'origin=?',whereArgs:[origin]);}
  static List<Entry> parse(String input,String extension) {
    final s=input.replaceFirst('\uFEFF','');
    final out=<Entry>[];
    if(extension=='json'){
      final data=jsonDecode(s);
      if(data is List){
        for(final v in data){if(v is Map&&v['word'] is String&&v['meaning'] is String)out.add({'word':v['word'],'reading':v['reading']?.toString()??'','meaning':v['meaning']});}
      } else if(data is Map){
        for(final e in data.entries){
          if(e.value is! String)continue;
          final text=(e.value as String).trim();
          final m=RegExp(r'^[(（]([^）)]+)[)）]\s*(.+)$',dotAll:true).firstMatch(text);
          out.add({'word':e.key.toString(),'reading':m?.group(1)??'','meaning':m?.group(2)??text});
        }
      }else{throw const FormatException('需要 JSON 对象或词条数组');}
    }else{
      for(final line in const LineSplitter().convert(s)){
        if(line.trim().isEmpty)continue;
        final fields=line.split('\t');
        if(fields.length<2||fields.first.toLowerCase()=='word'||fields.first=='单词')continue;
        out.add({'word':fields[0],'reading':fields.length>=3?fields[1]:'','meaning':fields.length>=3?fields.skip(2).join('\t'):fields[1]});
      }
    }
    final clean=out.where((r)=>(r['word'] as String).trim().isNotEmpty&&(r['meaning'] as String).trim().isNotEmpty&&(r['word'] as String).length<=200&&(r['reading'] as String).length<=200&&(r['meaning'] as String).length<=30000).toList();
    if(clean.isEmpty)throw const FormatException('没有可导入的词条');
    if(clean.length>250000)throw const FormatException('单次最多导入 25 万词条');
    return clean;
  }
}

class DictionaryPage extends StatefulWidget{
  final SaveEntry onSave;
  final String initial;
  const DictionaryPage({super.key,required this.onSave,this.initial=''});
  @override State<DictionaryPage> createState()=>_DictionaryPageState();
}
class _DictionaryPageState extends State<DictionaryPage>{
  late final TextEditingController input;
  final store=DictionaryStore.instance;
  Timer? debounce;
  int request=0;
  bool working=false, searching=false;
  String error='';
  List<Entry> results=[];
  @override void initState(){super.initState();input=TextEditingController(text:widget.initial);if(widget.initial.isNotEmpty)unawaited(search());}
  @override void dispose(){debounce?.cancel();input.dispose();super.dispose();}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> search() async {
    final n=++request, term=input.text.trim();
    if(!mounted)return;
    setState((){searching=term.isNotEmpty;error='';if(term.isEmpty)results=[];});
    if(term.isEmpty)return;
    try{final r=await store.search(term);if(mounted&&request==n)setState(()=>results=r);}
    catch(e){if(mounted&&request==n)setState(()=>error='辞书查询失败：$e');}
    finally{if(mounted&&request==n)setState(()=>searching=false);}
  }
  Future<void> importWords() async {
    setState(()=>working=true);
    try{
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json','tsv','txt'],withData:false);
      if(picked==null)return;
      final f=picked.files.single;
      if(f.size>50*1024*1024||f.path==null)throw Exception('请选择 50 MB 以内的本地词库');
      final entries=DictionaryStore.parse(await File(f.path!).readAsString(),(f.extension??'').toLowerCase());
      await store.insert('自定义 · '+f.name,entries);
      message('已处理 '+entries.length.toString()+' 条词汇，重复词条自动覆盖');
      await search();
    }catch(e){message('导入失败：$e');}finally{if(mounted)setState(()=>working=false);}
  }
  Future<void> addWord() async {
    final w=TextEditingController(text:input.text.trim()),r=TextEditingController(),m=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('添加自定义词条'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:w,decoration:const InputDecoration(labelText:'日语单词')),
      TextField(controller:r,decoration:const InputDecoration(labelText:'假名')),
      TextField(controller:m,minLines:2,maxLines:5,decoration:const InputDecoration(labelText:'释义'))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('保存'))]));
    final entry={'word':w.text.trim(),'reading':r.text.trim(),'meaning':m.text.trim()};
    w.dispose();r.dispose();m.dispose();
    if(ok!=true||!mounted)return;
    if(entry['word']!.isEmpty||entry['meaning']!.isEmpty||entry['word']!.length>200||entry['reading']!.length>200||entry['meaning']!.length>30000){message('请输入有效单词及释义');return;}
    try{await store.insert('自定义 · 我的辞书',[entry]);if(!mounted)return;input.text=entry['word']!;await search();message('已保存到我的辞书');}catch(e){message('保存失败：$e');}
  }
  Future<void> manage() async {
    try{
      final groups=await store.groups();
      if(!mounted)return;
      final selected=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('词库管理'),children:[
        const ListTile(title:Text('内置中日辞书'),subtitle:Text('内置，不可删除')),
        if(groups.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('尚未导入自定义词库')),
        ...groups.map((g)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,g['origin'].toString()),child:ListTile(contentPadding:EdgeInsets.zero,title:Text(g['origin'].toString()),subtitle:Text(g['count'].toString()+' 条'),trailing:const Icon(Icons.delete_outline)))),
        SimpleDialogOption(onPressed:()=>Navigator.pop(c),child:const Text('关闭'))
      ]));
      if(selected==null||!mounted)return;
      final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('删除此自定义词库？'),content:Text(selected),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('删除'))]));
      if(yes==true){await store.remove(selected);await search();}
    }catch(e){message('操作失败：$e');}
  }
  Future<void> online() async {
    final q=input.text.trim();if(q.isEmpty){message('请输入要查询的单词');return;}
    try{final uri=Uri.https('www.bing.com','/search',{'q':'$q 日语 辞典 意味 中文'});
      if(!await launchUrl(uri,mode:LaunchMode.externalApplication))message('无法打开浏览器');
    }catch(e){message('无法打开在线查询');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('辞書 · 离线辞书'),actions:[
    IconButton(tooltip:'词库管理',onPressed:working?null:manage,icon:const Icon(Icons.settings_outlined)),
    IconButton(tooltip:'导入词库',onPressed:working?null:importWords,icon:const Icon(Icons.file_download_outlined))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:working?null:addWord,icon:const Icon(Icons.add),label:const Text('添加词条')),
    body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:TextField(controller:input,textInputAction:TextInputAction.search,onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),onSubmitted:(_){FocusManager.instance.primaryFocus?.unfocus();search();},onChanged:(_){debounce?.cancel();request++;debounce=Timer(const Duration(milliseconds:300),search);},decoration:InputDecoration(prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(onPressed:(){input.clear();search();},icon:const Icon(Icons.clear)),hintText:'日语、假名或中文（中文词库）',border:OutlineInputBorder(borderRadius:BorderRadius.circular(16))))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[Expanded(child:OutlinedButton.icon(onPressed:online,icon:const Icon(Icons.language),label:const Text('在线搜索'))),const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:working?null:importWords,icon:const Icon(Icons.upload_file),label:const Text('导入辞书')))])),
      if(working||searching)const LinearProgressIndicator(),
      if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(error)),
      Expanded(child:ListView(keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,padding:const EdgeInsets.fromLTRB(12,8,12,88),children:[
        if(input.text.trim().isEmpty)const Card(child:ListTile(title:Text('内置中日辞书'),subtitle:Text('无需网络或 AI 密钥。可导入日中 JSON / TSV。在线搜索将打开浏览器。'))),
        if(input.text.trim().isNotEmpty&&!searching&&error.isEmpty&&results.isEmpty)const ListTile(title:Text('本地没有找到词条'),subtitle:Text('试试原形、假名，或者使用在线搜索。')),
        ...results.map((r)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(r['word'].toString(),style:Theme.of(context).textTheme.titleLarge)),IconButton(tooltip:'加入单词本',onPressed:()=>widget.onSave(r),icon:const Icon(Icons.bookmark_add_outlined))]),
          if((r['reading']??'').toString().isNotEmpty)Text(r['reading'].toString(),style:TextStyle(color:Theme.of(context).colorScheme.primary)),
          const SizedBox(height:6),SelectableText(r['meaning'].toString(),contextMenuBuilder:(c,state){
          final sel=state.textEditingValue.selection;
          final selected=sel.isValid&&!sel.isCollapsed?sel.textInside(state.textEditingValue.text):'';
          return AdaptiveTextSelectionToolbar.buttonItems(anchors:state.contextMenuAnchors,buttonItems:[
            ...state.contextMenuButtonItems,
            if(selected.isNotEmpty)ContextMenuButtonItem(label:'翻译',onPressed:(){ContextMenuController.removeAny();translateSelection?.call(selected);}),
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'句子分析',onPressed:(){ContextMenuController.removeAny();analyzeSelection?.call(selected);}),
            if(selected.isNotEmpty)ContextMenuButtonItem(label:'查辞书',onPressed:(){ContextMenuController.removeAny();Navigator.push(context,MaterialPageRoute(builder:(_)=>DictionaryPage(onSave:widget.onSave,initial:selected)));})
          ]);
        }),const SizedBox(height:8),Text(r['origin'].toString(),style:Theme.of(context).textTheme.bodySmall)
        ])))),
        const Padding(padding:EdgeInsets.all(8),child:Text('KotobaNote 中文基础词库 · 支持自定义中日词库。')),
        Align(alignment:Alignment.centerLeft,child:TextButton(onPressed:()=>launchUrl(Uri.parse('https://www.edrdg.org/edrdg/licence.html'),mode:LaunchMode.externalApplication),child:const Text('辞书许可与来源')))
      ]))
    ])));
}

String chapterText(String source){
  final doc=html.parse(source);
  for(final e in doc.querySelectorAll('script,style,head,rt,rp,noscript')){e.remove();}
  final b=StringBuffer();
  const blocks={'p','div','section','article','h1','h2','h3','h4','h5','h6','li','blockquote','pre','tr','br','hr'};
  void visit(dom.Node n){
    if(n is dom.Text){b.write(n.data);return;}
    final block=n is dom.Element&&blocks.contains(n.localName);
    if(block)b.write('\n');
    for(final child in n.nodes){visit(child);}
    if(block)b.write('\n');
  }
  if(doc.body!=null)visit(doc.body!);
  return b.toString().replaceAll(RegExp(r'[ \t]+'),' ').replaceAll(RegExp(r'\n[ \t]+'),'\n').replaceAll(RegExp(r'\n{3,}'),'\n\n').trim();
}

class BooksPage extends StatefulWidget{
  final SaveEntry onSave;
  const BooksPage({super.key,required this.onSave});
  @override State<BooksPage> createState()=>_BooksPageState();
}
class _BooksPageState extends State<BooksPage>{
  List<Entry> books=[];bool busy=true;String error='';
  Future<Directory> folder() async {final base=await getApplicationDocumentsDirectory();return Directory(base.path+'/kotoba_books').create(recursive:true);}
  @override void initState(){super.initState();unawaited(refresh());}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> refresh() async{
    try{final root=await folder(), list=<Entry>[];
      await for(final e in root.list(followLinks:false)){
        if(e is! Directory||e.path.endsWith('.tmp'))continue;
        final meta=File(e.path+'/meta.json');
        if(await meta.exists()){try{final m=Map<String,dynamic>.from(jsonDecode(await meta.readAsString()) as Map);m['path']=e.path;list.add(m);}catch(_){}}
      }
      list.sort((a,b)=>(b['created'] as int).compareTo(a['created'] as int));
      if(mounted)setState((){books=list;error='';});
    }catch(e){if(mounted)setState(()=>error='读取书架失败：$e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> importBook() async{
    setState(()=>busy=true);
    Directory? temp;
    try{
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['epub'],withData:false);
      if(picked==null)return;
      final f=picked.files.single;
      if(f.path==null||f.size>40*1024*1024)throw Exception('请选择 40 MB 以内的无 DRM EPUB');
      final bytes=await File(f.path!).readAsBytes();
      final book=await EpubReader.readBook(bytes);
      final chapters=<Entry>[];
      int total=0;
      final seen=<String>{};
      void append(String title,String? content){
        if(content==null||content.isEmpty)return;
        final text=chapterText(content);
        if(text.isEmpty||!seen.add(text))return;
        total+=text.length;if(total>8000000||chapters.length>=10000)throw Exception('书籍正文过大');
        final parts=<String>[];var offset=0;
        while(offset<text.length){var end=offset+18000;if(end>=text.length)end=text.length;else{final cut=text.lastIndexOf('\n',end);if(cut>offset+4000)end=cut+1;else if(end>offset&&text.codeUnitAt(end-1)>=0xD800&&text.codeUnitAt(end-1)<=0xDBFF)end--;}
          parts.add(text.substring(offset,end));offset=end;
        }
        for(var i=0;i<parts.length;i++){chapters.add({'title':parts.length>1?title+' ('+(i+1).toString()+'/'+parts.length.toString()+')':title,'text':parts[i]});}
      }
      void visit(List<EpubChapter>? nodes){
        for(final node in nodes??<EpubChapter>[]){append(node.Title??'章节',node.HtmlContent);visit(node.SubChapters);}
      }
      visit(book.Chapters);
      if(chapters.isEmpty){
        final files=book.Content?.Html;
        if(files!=null){for(final e in files.entries){append(e.key,e.value.Content);}}
      }
      if(chapters.isEmpty)throw Exception('未找到可阅读的文字，可能为扫描版、加密书籍或不支持的版式');
      final root=await folder();
      final id='book_'+DateTime.now().microsecondsSinceEpoch.toString();
      temp=await Directory(root.path+'/$id.tmp').create();
      final title=(book.Title??'').trim();
      final meta={'id':id,'title':title.isEmpty?f.name:title,'author':book.Author??'','created':DateTime.now().millisecondsSinceEpoch,'count':chapters.length};
      await File(temp.path+'/original.epub').writeAsBytes(bytes,flush:true);
      await File(temp.path+'/chapters.json').writeAsString(jsonEncode(chapters),flush:true);
      await File(temp.path+'/meta.json').writeAsString(jsonEncode(meta),flush:true);
      await temp.rename(root.path+'/$id');temp=null;
      message('已导入，可以离线阅读');await refresh();
    }catch(e){message('导入失败：$e');}
    finally{if(temp!=null&&await temp.exists())await temp.delete(recursive:true);if(mounted)setState(()=>busy=false);}
  }
  Future<void> open(Entry book) async {
    try{final data=jsonDecode(await File(book['path'].toString()+'/chapters.json').readAsString()) as List;
      if(data.isEmpty)throw Exception('书籍无正文');
      final prefs=await SharedPreferences.getInstance();if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>ReaderPage(book:book,chapters:data.map((v)=>Map<String,dynamic>.from(v as Map)).toList(),prefs:prefs,onSave:widget.onSave)));
      if(mounted)setState((){});
    }catch(e){message('打开失败：$e');}
  }
  Future<void> remove(Entry book) async{
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('删除本地书籍？'),content:Text(book['title'].toString()),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('删除'))]));
    if(yes!=true||!mounted)return;
    try{await Directory(book['path'].toString()).delete(recursive:true);await refresh();}catch(e){message('删除失败：$e');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('本地书架')),floatingActionButton:FloatingActionButton.extended(onPressed:busy?null:importBook,icon:const Icon(Icons.add),label:const Text('导入 EPUB')),body:SafeArea(child:Column(children:[
    if(busy)const LinearProgressIndicator(),
    if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(error)),
    const Padding(padding:EdgeInsets.all(12),child:Text('书籍保存在设备中，不需要网络。支持无 DRM 文字版 EPUB。')),
    Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(12,0,12,88),children:[
      if(books.isEmpty&&!busy)const Card(child:ListTile(leading:Icon(Icons.menu_book),title:Text('书架还是空的'),subtitle:Text('点击导入，选择手机里的 .epub 文件。'))),
      ...books.map((b)=>Card(child:ListTile(leading:const Icon(Icons.book_outlined),title:Text(b['title'].toString()),subtitle:Text([b['author'],b['count'].toString()+' 个章节/段落'].where((v)=>v.toString().isNotEmpty).join(' · ')),onTap:busy?null:()=>open(b),trailing:IconButton(tooltip:'删除',onPressed:busy?null:()=>remove(b),icon:const Icon(Icons.delete_outline)))))
    ]))
  ])));
}

class ReaderPage extends StatefulWidget{
  final Entry book;
  final List<Entry> chapters;
  final SharedPreferences prefs;
  final SaveEntry onSave;
  const ReaderPage({super.key,required this.book,required this.chapters,required this.prefs,required this.onSave});
  @override State<ReaderPage> createState()=>_ReaderPageState();
}
class _ReaderPageState extends State<ReaderPage>{
  late int index;late double font;
  final scroll=ScrollController();
  Timer? timer;
  String get key=>'reader_'+widget.book['id'].toString();
  @override void initState(){
    super.initState();
    index=(widget.prefs.getInt(key+'_chapter')??0).clamp(0,widget.chapters.length-1).toInt();
    font=(widget.prefs.getDouble(key+'_font')??19).clamp(14,32).toDouble();
    WidgetsBinding.instance.addPostFrameCallback((_){restore();});
    scroll.addListener(()=>schedule());
  }
  void restore(){if(!mounted||!scroll.hasClients)return;final offset=widget.prefs.getDouble(key+'_offset')??0;scroll.jumpTo(offset.clamp(0,scroll.position.maxScrollExtent).toDouble());}
  void schedule(){timer?.cancel();timer=Timer(const Duration(milliseconds:350),save);}
  void save(){unawaited(widget.prefs.setInt(key+'_chapter',index));unawaited(widget.prefs.setDouble(key+'_font',font));if(scroll.hasClients)unawaited(widget.prefs.setDouble(key+'_offset',scroll.offset));}
  @override void dispose(){timer?.cancel();save();scroll.dispose();super.dispose();}
  void go(int value){if(value<0||value>=widget.chapters.length)return;timer?.cancel();setState(()=>index=value);if(scroll.hasClients)scroll.jumpTo(0);save();}
  Future<void> toc() async {
    final chosen=await showModalBottomSheet<int>(context:context,builder:(c)=>ListView.builder(itemCount:widget.chapters.length,itemBuilder:(_,i)=>ListTile(selected:index==i,title:Text(widget.chapters[i]['title'].toString()),onTap:()=>Navigator.pop(c,i))));
    if(chosen!=null&&mounted)go(chosen);
  }
  void lookup(String term){final q=term.trim();if(q.isEmpty)return;Navigator.push(context,MaterialPageRoute(builder:(_)=>DictionaryPage(onSave:widget.onSave,initial:q)));}
  @override Widget build(BuildContext context){
    final chapter=widget.chapters[index], text=chapter['text'].toString();
    return Scaffold(appBar:AppBar(title:Text(widget.book['title'].toString(),maxLines:1,overflow:TextOverflow.ellipsis),actions:[
      IconButton(tooltip:'目录',onPressed:toc,icon:const Icon(Icons.list)),
      IconButton(tooltip:'缩小字号',onPressed:font<=14?null:(){setState(()=>font-=1);save();},icon:const Icon(Icons.text_decrease)),
      IconButton(tooltip:'放大字号',onPressed:font>=32?null:(){setState(()=>font+=1);save();},icon:const Icon(Icons.text_increase))
    ]),body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,16,8),child:Text(chapter['title'].toString(),style:Theme.of(context).textTheme.titleMedium,maxLines:2,overflow:TextOverflow.ellipsis)),
      Expanded(child:SingleChildScrollView(controller:scroll,padding:const EdgeInsets.fromLTRB(20,10,20,24),child:SelectableText(text,key:ValueKey(index),style:TextStyle(fontSize:font,height:1.85),contextMenuBuilder:(c,state){
        final sel=state.textEditingValue.selection;
        final selected=sel.isValid&&!sel.isCollapsed&&sel.start>=0&&sel.end<=text.length?sel.textInside(text):'';
        return AdaptiveTextSelectionToolbar.buttonItems(anchors:state.contextMenuAnchors,buttonItems:[
          ...state.contextMenuButtonItems,
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'翻译',onPressed:(){ContextMenuController.removeAny();translateSelection?.call(selected);}),
          if(selected.trim().isNotEmpty)ContextMenuButtonItem(label:'句子分析',onPressed:(){ContextMenuController.removeAny();analyzeSelection?.call(selected);}),
          if(selected.trim().isNotEmpty&&selected.length<=200)ContextMenuButtonItem(label:'查辞书',onPressed:(){ContextMenuController.removeAny();lookup(selected);})
        ]);
      }))),
      const Divider(height:1),
      Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
        TextButton.icon(onPressed:index==0?null:()=>go(index-1),icon:const Icon(Icons.chevron_left),label:const Text('上一章')),
        Text((index+1).toString()+' / '+widget.chapters.length.toString()),
        TextButton.icon(onPressed:index==widget.chapters.length-1?null:()=>go(index+1),icon:const Icon(Icons.chevron_right),label:const Text('下一章'))
      ])
    ])));
  }
}
