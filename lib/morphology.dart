import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kuromoji/src/tokenizer.dart';
import 'package:kuromoji/src/dict/dynamic_dictionaries.dart';
import 'package:kana_kit/kana_kit.dart';

/// Kuromoji 1.0.3 has a desktop pub-cache loader. Flutter instead
/// loads its pinned IPADIC resources from application assets.
const files=['base.dat','cc.dat','check.dat','tid_map.dat','tid_pos.dat','tid.dat','unk_char.dat','unk_compat.dat','unk_invoke.dat','unk_map.dat','unk_pos.dat','unk.dat'];
Tokenizer? _workerTokenizer;
List<Map<String,dynamic>> _tokenize(Map<String,dynamic> message){
  final data=<String,Uint8List>{};
  for(final name in files){data[name]=Uint8List.fromList(gzip.decode(message[name] as Uint8List));}
  _workerTokenizer=Tokenizer(DynamicDictionaries(data,message['char.def'] as Uint8List));
  return _workerTokenizer!.tokenize(message['text'] as String);
}
class Morphology{
  static Future<Map<String,Uint8List>>? _assets;
  static Future<Map<String,Uint8List>> load() async{
    final result=<String,Uint8List>{};
    for(final name in [...files,'char.def']){
      final bytes=await rootBundle.load('assets/kuromoji/'+name+(name=='char.def'?'':'.gz'));
      result[name]=bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes);
    }
    return result;
  }
  static Future<List<Map<String,dynamic>>> analyze(String text) async{
    if(text.trim().isEmpty)return [];
    final data=await (_assets??=load());
    return compute(_tokenize,<String,dynamic>{...data,'text':String.fromCharCodes(text.runes.take(6000))});
  }
  static String base(Map<String,dynamic> token){
    final b=(token['basic_form']??'').toString();
    return b.isEmpty||b=='*'?(token['surface_form']??'').toString():b;
  }
  static String reading(Map<String,dynamic> token){
    final r=(token['reading']??'').toString();
    return r=='*'||r.isEmpty?'':const KanaKit().toHiragana(r);
  }
  static bool meaningful(Map<String,dynamic> token){
    final pos=token['pos']?.toString()??'';
    final detail=token['pos_detail_1']?.toString()??'';
    return ['名詞','動詞','形容詞','副詞','連体詞','感動詞'].contains(pos)&&!['非自立','代名詞','数','接尾','接続詞的'].contains(detail);
  }
}
