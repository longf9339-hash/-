import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotoba_note/dictionary_display.dart';
import 'package:kotoba_note/pitch_diagram.dart';
import 'package:kotoba_note/yomitan_import.dart';
import 'package:kotoba_note/study_extras.dart';

void main(){
  test('study duplicate display merges kana variants and distinct senses',(){
    final result=mergeStudyDuplicates([
      {'word':'食べる','reading':'たべる','meaning':'吃','origin':'A'},
      {'word':'食べる','reading':'タベル','meaning':'吃\n进食','origin':'B'},
      {'word':'開く','reading':'あく','meaning':'打开'},
      {'word':'開く','reading':'ひらく','meaning':'举行'},
    ]);
    expect(result.length,3);
    expect(result.first['meaning'],'吃\n进食');
    expect(result.first['origin'],'A / B');
  });
  test('subtitle cleanup and TSV exchange',(){
    expect(subtitleText('WEBVTT\n\n00:00:01.000 --> 00:00:03.000\n<v A>こんにちは</v>\nこんにちは\n'), 'こんにちは');
    final rows=parseStudyTsv('#separator:tab\n食べる\tたべる\t吃\n食べる\tたべる\t吃\n');
    expect(rows.length,1);expect(rows.first['reading'],'たべる');
    expect(exportStudyTsv(rows), '#separator:tab\n食べる\tたべる\t吃');
    expect(textAgreement('こんにちは','こんにちは'),100);
    expect(textAgreement('あいう','あい'),67);
  });
  test('one kana display, distinct readings retained',(){
    expect(distinctReadings('たべる / タベル',word:'食べる'),['たべる']);
    expect(preferredReading('コーヒー / こーひー',word:'コーヒー'),'コーヒー');
    expect(distinctReadings('あく / ひらく',word:'開く'),['あく','ひらく']);
  });
  test('known POS and structured definitions rendered without IDs',(){
    expect(posLabel('v1;vt'),'一段动词 · 他动词');
    expect(cleanDictionaryText('{"gloss":"吃；进食","entry_id":123}'),'吃；进食');
  });
  test('mora count combines small kana, retains long vowels and sokuon',(){
    expect(splitMora('きょう'),['きょ','う']);
    expect(splitMora('カップ'),['カ','ッ','プ']);
    expect(splitMora('コーヒー'),['コ','ー','ヒ','ー']);
  });
  test('Yomitan v3 textual ZIP merges duplicate senses',(){
    final archive=Archive();
    void file(String name,Object data){
      final bytes=utf8.encode(jsonEncode(data));
      archive.addFile(ArchiveFile(name,bytes.length,bytes));
    }
    file('index.json',{'title':'Test Dictionary','format':3});
    file('term_bank_1.json',[
      ['食べる','たべる','','',1,['吃'],1,''],
      ['食べる','たべる','','',1,[{'type':'structured-content','content':{'tag':'div','content':'进食'}}],1,'']
    ]);
    final result=parseYomitan(Uint8List.fromList(ZipEncoder().encode(archive)!));
    expect(result['title'],'Test Dictionary');
    expect(result['entries'],[{'word':'食べる','reading':'たべる','meaning':'吃\n\n进食'}]);
  });
  test('reject malformed ZIP',(){
    expect(()=>parseYomitan(Uint8List.fromList([1,2,3])),throwsFormatException);
  });
}
