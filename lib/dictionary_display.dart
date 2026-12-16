import 'dart:convert';
import 'package:kana_kit/kana_kit.dart';
import 'package:html/parser.dart' as html;

/// Presentation only: keep the original dictionary values for lookup and
/// inflection, but do not display raw JMdict codes or serialized metadata.
const _posLabels=<String,String>{
'n':'名词','n-adv':'副词性名词','n-pr':'专有名词','n-pref':'名词性前缀','n-suf':'名词性后缀','n-t':'时间名词',
'v1':'一段动词','v1-s':'特殊一段动词','v5':'五段动词','v5b':'五段动词','v5g':'五段动词','v5k':'五段动词','v5k-s':'五段动词（特殊）','v5m':'五段动词','v5n':'五段动词','v5r':'五段动词','v5r-i':'五段动词（特殊）','v5s':'五段动词','v5t':'五段动词','v5u':'五段动词','v5u-s':'五段动词（特殊）','v5aru':'五段动词（特殊）','v5uru':'五段动词（特殊）','vk':'カ变动词','vs':'サ变动词','vs-i':'サ变动词','vs-s':'サ变动词','vs-c':'サ变动词','vz':'ザ变动词','vt':'他动词','vi':'自动词',
'adj-i':'い形容词','adj-ix':'い形容词（特殊）','adj-na':'な形容词','adj-no':'の形容词','adj-pn':'连体词','adj-f':'连体修饰词','adj-t':'タルト型形容动词','adj-ku':'古语形容词','adj-shiku':'古语形容词','adj-nari':'古语形容动词',
'adv':'副词','adv-to':'副词（可接と）','aux':'助词性成分','aux-v':'助动词','aux-adj':'辅助形容词','prt':'助词','pn':'代词','conj':'接续词','int':'感叹词','exp':'惯用表达','pref':'前缀','suf':'后缀','ctr':'量词','num':'数词','cop':'判断词','unc':'词性未分类',
'godan verb':'五段动词','ichidan verb':'一段动词','noun':'名词','transitive verb':'他动词','intransitive verb':'自动词','adverb':'副词','particle':'助词','pronoun':'代词','interjection':'感叹词','conjunction':'接续词','expression':'惯用表达','i-adjective':'い形容词','na-adjective':'な形容词'
};
String posLabel(dynamic raw){
 final out=<String>{};
 void add(dynamic x){
   if(x is List){for(final v in x){add(v);}return;}
   if(x is Map){for(final v in x.values){add(v);}return;}
   final v=(x??'').toString().trim();if(v.isEmpty)return;
   if(v.startsWith('[')||v.startsWith('{')){try{add(jsonDecode(v));return;}catch(_){}}
   for(final token in v.split(RegExp(r'[；;,/\n|]+'))){
     final t=token.trim().replaceAll(RegExp(r'^[&\[\("]+|[&\]\)"]+$'),'');
     if(t.isEmpty)continue;
     final label=_posLabels[t.toLowerCase()];
     if(label!=null){out.add(label);continue;}
     if(RegExp(r'[\u3040-\u30ff\u3400-\u9fff]').hasMatch(t)&&!RegExp(r'[\{\}\[\]":]').hasMatch(t))out.add(t);
   }
 }
 add(raw);return out.join(' · ');
}
String cleanDictionaryText(dynamic raw){
 final out=<String>{};
 void walk(dynamic x,{int depth=0}){
   if(x==null||depth>12||x is num||x is bool)return;
   if(x is List){for(final v in x){walk(v,depth:depth+1);}return;}
   if(x is Map){
     const readable={'text','gloss','glosses','definition','definitions','meaning','meanings','note','notes','explanation','description','summary','translation','translations','ja','jp','zh','japanese','chinese','reading','word','headword','example','examples','sentence','collocation','collocations','register','group','pitfall','items','data','senses','sense','synonyms','antonyms','variants','pairs','analysis','content','label','term','value','transitive','intransitive','on','kun'};
     for(final e in x.entries){if(readable.contains(e.key.toString().toLowerCase()))walk(e.value,depth:depth+1);}
     return;
   }
   var v=x.toString().trim();if(v.isEmpty)return;
   if(v.startsWith('[')||v.startsWith('{')||v.startsWith('"')){try{final decoded=jsonDecode(v);if(decoded!=v){walk(decoded,depth:depth+1);return;}}catch(_){}}
   v=v.replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'),(m)=>String.fromCharCode(int.parse(m.group(1)!,radix:16)));
   if(v.contains('&')||v.contains('<'))v=html.parseFragment(v).text??v;
   v=v.replaceAll(RegExp(r'[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]'),'').replaceAll('\uFFFD','').trim();
   if(v.isEmpty)return;
   // Some earlier imports flattened codes and human-readable glosses into one
   // semicolon-separated string. Only drop whole code tokens, not text inside words.
   if(v.contains('；')||v.contains(';')){
     final parts=v.split(RegExp(r'[；;]')).map((x)=>x.trim()).where((x)=>x.isNotEmpty).toList();
     if(parts.any((x)=>_posLabels.containsKey(x.toLowerCase())||RegExp(r'^&[a-z][a-z0-9-]*;$',caseSensitive:false).hasMatch(x))){
       for(final part in parts){walk(part,depth:depth+1);}return;
     }
   }
   if(_posLabels.containsKey(v.toLowerCase())||RegExp(r'^(?:[a-z]{1,8}[-_]\d+[a-z]?|0x[0-9a-f]+|[0-9a-f]{16,}|[0-9]+|n[1-5]|true|false|null)$',caseSensitive:false).hasMatch(v))return;
   if(RegExp(r'^(?:[a-zA-Z0-9_-]+[=:])').hasMatch(v)&&!RegExp(r'[\u3040-\u30ff\u3400-\u9fff]').hasMatch(v))return;
   if((v.contains('{')||v.contains('['))&&RegExp(r'"\w+"\s*:').hasMatch(v))return;
   out.add(v);
 }
 walk(raw);return out.join('\n');
}
String dictionaryMeaning(dynamic raw){
 final text=cleanDictionaryText(raw);
 return text.isEmpty?'暂无可显示释义':text;
}
String detailSection(String section,Map<String,Object?> row){
 final pieces=<String>{};
 if(section=='JLPT 参考等级'){
   for(final k in ['jlpt','level','jlpt_level','data']){
     final raw=row[k]?.toString()??'';
     final m=RegExp(r'^N?([1-5])$',caseSensitive:false).firstMatch(raw.trim());
     if(m!=null)pieces.add('N'+m.group(1)!);
   }
 }else if(section=='词频参考'){
   for(final k in ['rank','freq_rank','frequency_rank']){final n=int.tryParse(row[k]?.toString()??'');if(n!=null&&n>0)pieces.add('词频排名：'+n.toString());}
 }else{
   const keys={'data','json','definition','definitions','gloss','glosses','meaning','notes','note','explanation','analysis','items','text','word','reading','ja','zh','japanese','chinese','transitive','intransitive','collocations','register','pitfall','example','examples','summary','content','description','synonyms','antonyms','variants','pairs'};
   for(final e in row.entries){if(keys.contains(e.key.toLowerCase())){final t=cleanDictionaryText(e.value);if(t.isNotEmpty)pieces.add(t);}}
 }
 return pieces.join('\n\n');
}

List<String> distinctReadings(dynamic raw,{String word=''}){
 final values=<String>[],seen=<String>{};
 final kana=const KanaKit();
 final katakana=RegExp(r'^[\u30a1-\u30faー・]+$').hasMatch(word);
 for(final item in cleanDictionaryText(raw).split(RegExp(r'[/／、,，;；\n]+'))){
   final value=item.trim();
   if(!RegExp(r'^[\u3041-\u309f\u30a1-\u30faー・\s]+$').hasMatch(value))continue;
   // Convert script without expanding the prolonged sound mark (ー).
   final normalized=String.fromCharCodes(value.runes.map((c)=>c>=0x30a1&&c<=0x30f6?c-0x60:c));
   final key=kana.toHiragana(normalized);
   if(seen.add(key)){
     values.add(katakana?String.fromCharCodes(normalized.runes.map((c)=>c>=0x3041&&c<=0x3096?c+0x60:c)):normalized);
   }
 }
 return values;
}
String preferredReading(dynamic raw,{String word=''})=>distinctReadings(raw,word:word).firstOrNull??'';

/// Merge visible duplicates without deleting source dictionary records.
/// Different established readings remain separate.
List<Map<String,dynamic>> mergeStudyDuplicates(Iterable<Map<String,dynamic>> entries){
  final groups=<String,Map<String,dynamic>>{};
  final senses=<String,Set<String>>{}, sources=<String,Set<String>>{};
  for(final row in entries){
    final word=(row['word']??'').toString().trim();
    if(word.isEmpty)continue;
    final readings=distinctReadings(row['reading'],word:word).map((v)=>const KanaKit().toHiragana(v)).toSet().toList()..sort();
    final key=jsonEncode([word,readings]);
    final item=groups.putIfAbsent(key,()=>{...row});
    final meanings=senses.putIfAbsent(key,()=> <String>{});
    meanings.addAll(cleanDictionaryText(row['meaning']).split('\n').map((v)=>v.trim()).where((v)=>v.isNotEmpty));
    final origins=sources.putIfAbsent(key,()=> <String>{});
    final origin=(row['origin']??'').toString().trim();
    if(origin.isNotEmpty)origins.add(origin);
    for(final field in ['example','translation','synonyms','antonyms','collocations','extra','pos']){
      if(cleanDictionaryText(item[field]).isEmpty&&cleanDictionaryText(row[field]).isNotEmpty)item[field]=row[field];
    }
    for(final field in ['legacyLevel','legacySource','legacyPitch','legacyOriginal','legacyNote','legacyOldGrade']){
      if(row[field]!=null&&(item[field]==null||item[field].toString().isEmpty))item[field]=row[field];
    }
    item['meaning']=meanings.join('\n');
    if(origins.isNotEmpty)item['origin']=origins.join(' / ');
  }
  return groups.values.toList();
}
