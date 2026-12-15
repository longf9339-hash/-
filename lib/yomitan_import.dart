import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Imports the textual part of Yomitan term-bank v3. No files are extracted
/// to disk, and HTML, external resources, images and scripts are not executed.
Map<String,dynamic> parseYomitan(Uint8List bytes){
  const maxExpanded=160*1024*1024;
  if(bytes.length>50*1024*1024)throw const FormatException('ZIP 超过 50 MB');
  final d=ByteData.sublistView(bytes);
  int end=-1;
  for(int p=bytes.length-22;p>=0&&p>=bytes.length-65557;p--){
    if(d.getUint32(p,Endian.little)==0x06054b50&&p+22+d.getUint16(p+20,Endian.little)==bytes.length){end=p;break;}
  }
  if(end<0)throw const FormatException('无效 ZIP');
  final count=d.getUint16(end+10,Endian.little),size=d.getUint32(end+12,Endian.little),offset=d.getUint32(end+16,Endian.little);
  if(count>10000||offset+size>end||d.getUint16(end+4,Endian.little)!=0||d.getUint16(end+6,Endian.little)!=0)throw const FormatException('不支持此 ZIP 结构');
  int p=offset,total=0;
  for(int i=0;i<count;i++){
    if(p+46>end||d.getUint32(p,Endian.little)!=0x02014b50)throw const FormatException('ZIP 目录损坏');
    final n=d.getUint32(p+24,Endian.little);
    if((d.getUint16(p+8,Endian.little)&1)!=0||n>32*1024*1024)throw const FormatException('不支持加密或超大 ZIP 条目');
    total+=n;
    if(total>maxExpanded)throw const FormatException('解压后词库过大');
    p+=46+d.getUint16(p+28,Endian.little)+d.getUint16(p+30,Endian.little)+d.getUint16(p+32,Endian.little);
  }
  if(p!=offset+size)throw const FormatException('ZIP 目录长度错误');
  final archive=ZipDecoder().decodeBytes(bytes,verify:true);
  final index=archive.files.where((f)=>f.isFile&&f.name=='index.json').firstOrNull;
  if(index==null)throw const FormatException('未找到 Yomitan index.json');
  dynamic parse(ArchiveFile file)=>jsonDecode(utf8.decode(file.content as List<int>));
  final meta=parse(index);
  if(meta is! Map||!(meta['format']==3||meta['version']==3))throw const FormatException('仅支持 Yomitan v3 词库');
  final title=(meta['title']??'Yomitan').toString().trim();
  final banks=archive.files.where((f)=>f.isFile&&RegExp(r'^term_bank_\d+\.json$').hasMatch(f.name)).toList();
  if(banks.isEmpty)throw const FormatException('无 term_bank 词条；暂不支持纯音调、词频或汉字词库');
  final grouped=<String,Map<String,dynamic>>{};
  final glosses=<String,Set<String>>{};
  String text(dynamic v,int depth){
    if(depth>20||v==null)return '';
    if(v is String)return v.trim();
    if(v is List)return v.map((x)=>text(x,depth+1)).where((x)=>x.isNotEmpty).join('\n');
    if(v is Map){
      if(v['type']=='image'||v['tag']=='img'||v['tag']=='script'||v['tag']=='style')return '';
      return text(v['content']??v['text'],depth+1);
    }
    return '';
  }
  for(final bank in banks){
    final rows=parse(bank);
    if(rows is! List)throw const FormatException('词条 JSON 无效');
    for(final row in rows){
      if(row is! List||row.length<8||row[0] is! String||row[1] is! String||row[5] is! List)continue;
      final word=(row[0] as String).trim(),reading=(row[1] as String).trim();
      if(word.isEmpty||word.length>200||reading.length>200)continue;
      final meaning=text(row[5],0);
      if(meaning.isEmpty||meaning.length>30000)continue;
      final key=word+'\u0000'+reading;
      grouped.putIfAbsent(key,()=>{'word':word,'reading':reading});
      glosses.putIfAbsent(key,()=>{}).add(meaning);
      if(grouped.length>250000)throw const FormatException('单次最多 25 万词条');
    }
  }
  final entries=<Map<String,dynamic>>[];
  for(final e in grouped.entries){
    final meaning=glosses[e.key]!.join('\n\n');
    entries.add({...e.value,'meaning':meaning.length>30000?meaning.substring(0,30000):meaning});
  }
  if(entries.isEmpty)throw const FormatException('没有可导入的文本词条');
  return {'title':title.isEmpty?'Yomitan':String.fromCharCodes(title.runes.take(100)),'entries':entries};
}
