import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'library.dart';

final appearance=ValueNotifier<ThemeMode>(ThemeMode.system);
final textScale=ValueNotifier<double>(1);
final speech=FlutterTts();
const secureStore=FlutterSecureStorage();
Future<void> speakText(String text,{bool japanese=true}) async {
  await speech.setLanguage(japanese?'ja-JP':'zh-CN');
  await speech.setSpeechRate(0.45);
  await speech.speak(text);
}
Future<String> translateOffline(String text,bool japanese) async {
  final source=japanese?TranslateLanguage.japanese:TranslateLanguage.chinese;
  final target=japanese?TranslateLanguage.chinese:TranslateLanguage.japanese;
  final manager=OnDeviceTranslatorModelManager();
  for(final lang in [source,target]){
    if(!await manager.isModelDownloaded(lang.bcpCode)){
      if(!await manager.downloadModel(lang.bcpCode,isWifiRequired:true))throw Exception('语言包下载失败，请连接 Wi-Fi 后重试');
    }
  }
  final translator=OnDeviceTranslator(sourceLanguage:source,targetLanguage:target);
  try{return await translator.translateText(text);}finally{await translator.close();}
}

class ChatPanel extends StatefulWidget {
  final SharedPreferences prefs;
  final void Function(String,Map<String,dynamic>?) openWeb;
  final void Function(String) lookup;
  final SaveEntry onSave;
  const ChatPanel({super.key,required this.prefs,required this.openWeb,required this.lookup,required this.onSave});
  @override State<ChatPanel> createState()=>_ChatPanelState();
}
class _ChatPanelState extends State<ChatPanel>{
  final input=TextEditingController(),scroll=ScrollController();
  final List<Map<String,dynamic>> sessions=[];
  int active=0;
  bool loading=false, webMode=false;
  WebViewController? webController;
  String provider='deepseek',model='deepseek-chat',endpoint='',key='',error='';
  String? photo;
  List<Map<String,dynamic>> get messages=>(sessions[active]['messages'] as List).cast<Map<String,dynamic>>();
  @override void initState(){
    super.initState();
    try{sessions.addAll((jsonDecode(widget.prefs.getString('chatSessions')??'[]') as List).map((v)=>Map<String,dynamic>.from(v as Map)));}catch(_){}
    if(sessions.isEmpty)sessions.add({'title':'新对话','messages':<Map<String,dynamic>>[]});
    provider=widget.prefs.getString('chatProvider')??'deepseek';
    model=widget.prefs.getString('chatModel')??'deepseek-chat';
    endpoint=widget.prefs.getString('chatEndpoint')??'';
    secureStore.read(key:'chatKey').then((v){if(mounted)setState(()=>key=v??'');}).catchError((Object e){if(mounted)setState(()=>error='无法读取安全存储，请重新设置密钥');});
  }
  @override void dispose(){input.dispose();scroll.dispose();super.dispose();}
  Future<void> persist() async {await widget.prefs.setString('chatSessions',jsonEncode(sessions));}
  void bottom(){WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&scroll.hasClients)scroll.jumpTo(scroll.position.maxScrollExtent);});}
  Future<void> settings() async{
    String p=provider,k=key,m=model,u=endpoint;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,refresh)=>AlertDialog(title:const Text('AI 对话模型设置'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButton<String>(value:p,isExpanded:true,items:const [DropdownMenuItem(value:'deepseek',child:Text('DeepSeek')),DropdownMenuItem(value:'doubao',child:Text('豆包 / 火山方舟')),DropdownMenuItem(value:'gemini',child:Text('Gemini')),DropdownMenuItem(value:'custom',child:Text('OpenAI 兼容接口'))],onChanged:(v){if(v!=null)refresh((){p=v;k='';m=v=='deepseek'?'deepseek-chat':'';});}),
      TextFormField(key:ValueKey(p+'model'),initialValue:m,onChanged:(v)=>m=v,decoration:const InputDecoration(labelText:'模型 ID')),
      TextFormField(key:ValueKey(p+'key'),initialValue:k,onChanged:(v)=>k=v,obscureText:true,decoration:const InputDecoration(labelText:'API Key')),
      if(p=='custom')TextFormField(initialValue:u,onChanged:(v)=>u=v,decoration:const InputDecoration(labelText:'完整 HTTPS chat/completions 地址')),
      const Text('密钥保存于系统安全存储；发送的对话及图片将传输至选定模型服务商。')
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('保存'))])));
    if(ok!=true||!mounted)return;
    final uri=Uri.tryParse(u.trim());
    if(m.trim().isEmpty||(p=='custom'&&(uri?.scheme!='https'||uri!.host.isEmpty||uri.userInfo.isNotEmpty))){setState(()=>error='请填写有效模型及 HTTPS 接口');return;}
    try{await secureStore.write(key:'chatKey',value:k.trim());}catch(e){if(mounted)setState(()=>error='安全存储失败，未保存密钥：'+e.toString());return;}
    await widget.prefs.setString('chatProvider',p);await widget.prefs.setString('chatModel',m.trim());await widget.prefs.setString('chatEndpoint',u.trim());
    if(mounted)setState((){provider=p;key=k.trim();model=m.trim();endpoint=u.trim();error='';});
  }
  Future<void> send({bool retry=false}) async{
    if(loading)return;
    if(key.isEmpty){await settings();return;}
    final value=input.text.trim();
    if(!retry&&value.isEmpty&&photo==null)return;
    if(retry&&messages.isEmpty)return;
    final image=retry?null:photo;
    if(!retry){
      if(messages.isEmpty)sessions[active]['title']=value.isEmpty?'图片对话':String.fromCharCodes(value.runes.take(22));
      messages.add({'role':'user','content':value.isEmpty?'请解释这张图片中的日语内容。':value});
      input.clear();
    }else if(messages.last['role']=='assistant'){messages.removeLast();}
    setState((){loading=true;error='';photo=null;});bottom();
    await persist();
    try{
      final contextMessages=messages.skip(messages.length>40?messages.length-40:0).map((m)=>{'role':m['role'],'content':m['content']}).toList();
      final system='你是中日语言学习助手。用简体中文解释日语，给出自然例句。';
      String? base64Image;
      if(image!=null)base64Image=image;
      final mime=base64Image?.startsWith('iVBOR')==true?'image/png':'image/jpeg';
      late http.Response response;
      if(provider=='gemini'){
        final contents=contextMessages.map((m)=>{'role':m['role']=='assistant'?'model':'user','parts':<Map<String,dynamic>>[{'text':m['content']}] }).toList();
        if(base64Image!=null){(contents.last['parts'] as List).add({'inline_data':{'mime_type':mime,'data':base64Image}});}
        response=await http.post(Uri.https('generativelanguage.googleapis.com','/v1beta/models/'+model+':generateContent'),headers:{'x-goog-api-key':key,'Content-Type':'application/json'},body:jsonEncode({'system_instruction':{'parts':[{'text':system}]},'contents':contents})).timeout(const Duration(seconds:120));
      }else{
        final uri=provider=='deepseek'?Uri.https('api.deepseek.com','/chat/completions'):provider=='doubao'?Uri.https('ark.cn-beijing.volces.com','/api/v3/chat/completions'):Uri.parse(endpoint);
        final req=<Map<String,dynamic>>[{'role':'system','content':system},...contextMessages];
        if(base64Image!=null)req.last['content']=[{'type':'text','text':req.last['content']},{'type':'image_url','image_url':{'url':'data:'+mime+';base64,'+base64Image}}];
        response=await http.post(uri,headers:{'Authorization':'Bearer '+key,'Content-Type':'application/json'},body:jsonEncode({'model':model,'messages':req,'stream':false})).timeout(const Duration(seconds:120));
      }
      if(response.statusCode!=200)throw Exception('服务返回 HTTP '+response.statusCode.toString()+'，请检查模型、密钥、额度及图片支持情况');
      final result=jsonDecode(response.body) as Map;
      final answer=provider=='gemini'?(result['candidates'][0]['content']['parts'] as List).where((p)=>p['thought']!=true).map((p)=>p['text']??'').join('\n'):result['choices'][0]['message']['content']?.toString()??'';
      if(answer.trim().isEmpty)throw Exception('模型未返回文字');
      messages.add({'role':'assistant','content':answer});await persist();
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);bottom();}
  }
  @override Widget build(BuildContext context)=>Column(children:[
    Row(children:[Expanded(child:Text(provider+' · '+model,overflow:TextOverflow.ellipsis)),IconButton(tooltip:'模型设置',onPressed:loading?null:settings,icon:const Icon(Icons.settings_outlined)),IconButton(tooltip:'新对话',onPressed:loading?null:(){setState((){sessions.add({'title':'新对话','messages':<Map<String,dynamic>>[]});active=sessions.length-1;error='';});persist();},icon:const Icon(Icons.add)),PopupMenuButton<int>(tooltip:'会话历史',enabled:!loading,onSelected:(v){setState((){active=v;error='';});bottom();},itemBuilder:(_)=>[for(var i=0;i<sessions.length;i++)PopupMenuItem(value:i,child:Text(sessions[i]['title'].toString()))])]),
    Wrap(children:[ChoiceChip(label:const Text('原生 API 对话'),selected:!webMode,onSelected:(_)=>setState(()=>webMode=false)),ChoiceChip(label:const Text('DeepSeek 账号登录'),selected:webMode,onSelected:(_){webController??=WebViewController()..setJavaScriptMode(JavaScriptMode.unrestricted)..setNavigationDelegate(NavigationDelegate(onNavigationRequest:(r)=>Uri.tryParse(r.url)?.scheme=='https'?NavigationDecision.navigate:NavigationDecision.prevent))..loadRequest(Uri.parse('https://chat.deepseek.com/'));setState(()=>webMode=true);}),TextButton(onPressed:()=>widget.openWeb('Gemini',null),child:const Text('Gemini 网页版'))]),
    if(webMode)...[const Text('官方网页直接嵌在本标签页，登录由 DeepSeek 处理；不是原生 API 授权。'),Expanded(child:WebViewWidget(controller:webController!))]else...[
    Expanded(child:ListView(controller:scroll,padding:const EdgeInsets.all(10),children:[
      for(final m in messages)Align(alignment:m['role']=='user'?Alignment.centerRight:Alignment.centerLeft,child:Container(margin:const EdgeInsets.symmetric(vertical:6),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:m['role']=='user'?Theme.of(context).colorScheme.primaryContainer:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        SelectableText(m['content'].toString(),contextMenuBuilder:(c,state){final selection=state.textEditingValue.selection;final v=selection.isValid&&!selection.isCollapsed?selection.textInside(state.textEditingValue.text):'';return AdaptiveTextSelectionToolbar.buttonItems(anchors:state.contextMenuAnchors,buttonItems:[...state.contextMenuButtonItems,if(v.isNotEmpty)ContextMenuButtonItem(label:'查词',onPressed:(){ContextMenuController.removeAny();widget.lookup(v);}),if(v.isNotEmpty)ContextMenuButtonItem(label:'句子分析',onPressed:(){ContextMenuController.removeAny();analyzeSelection?.call(v);}),if(v.isNotEmpty)ContextMenuButtonItem(label:'收藏',onPressed:(){ContextMenuController.removeAny();widget.onSave({'word':v});})]);}),
        if(m['role']=='assistant')Wrap(children:[IconButton(tooltip:'复制',onPressed:()=>Clipboard.setData(ClipboardData(text:m['content'].toString())),icon:const Icon(Icons.copy,size:18)),IconButton(tooltip:'朗读',onPressed:()=>speakText(m['content'].toString(),japanese:false),icon:const Icon(Icons.volume_up,size:18))])
      ]))) ,
      if(loading)const LinearProgressIndicator(),if(error.isNotEmpty)Text(error),
      if(!loading&&messages.isNotEmpty)TextButton(onPressed:()=>send(retry:true),child:const Text('重新生成'))
    ])),
    if(photo!=null)ListTile(title:const Text('已附加图片（发送后不会保存在聊天历史中）'),trailing:IconButton(onPressed:()=>setState(()=>photo=null),icon:const Icon(Icons.close))),
    Row(children:[IconButton(tooltip:'附加图片',onPressed:loading?null:()async{try{final image=await ImagePicker().pickImage(source:ImageSource.gallery,maxWidth:1280);if(image==null)return;final bytes=await image.readAsBytes();if(bytes.length>4*1024*1024)throw Exception('请选择小于4MB的图片');if(mounted)setState(()=>photo=base64Encode(bytes));}catch(e){if(mounted)setState(()=>error=e.toString());}},icon:const Icon(Icons.add_photo_alternate_outlined)),Expanded(child:TextField(controller:input,minLines:1,maxLines:4,decoration:const InputDecoration(hintText:'输入问题…'),onSubmitted:(_)=>send())),IconButton(onPressed:loading?null:()=>send(),icon:const Icon(Icons.send))])
    ]
  ]);
}

Future<String> translateOfficial(String engine,String text,bool japanese) async{
  if(engine=='google'){
    final key=await secureStore.read(key:'translateGoogleKey')??'';
    if(key.isEmpty)throw Exception('请先配置 Google Cloud Translation API Key');
    final response=await http.post(Uri.https('translation.googleapis.com','/language/translate/v2',{'key':key}),headers:{'Content-Type':'application/json'},body:jsonEncode({'q':text,'source':japanese?'ja':'zh-CN','target':japanese?'zh-CN':'ja','format':'text'})).timeout(const Duration(seconds:30));
    if(response.statusCode!=200)throw Exception('Google 翻译 HTTP '+response.statusCode.toString());
    final data=jsonDecode(response.body);
    return data['data']['translations'][0]['translatedText'].toString();
  }
  if(engine=='baidu'){
    final appid=await secureStore.read(key:'translateBaiduAppId')??'', secret=await secureStore.read(key:'translateBaiduSecret')??'';
    if(appid.isEmpty||secret.isEmpty)throw Exception('请配置百度翻译 APP ID 和密钥');
    final salt=Random.secure().nextInt(2147483647).toString();
    final sign=md5.convert(utf8.encode(appid+text+salt+secret)).toString();
    final res=await http.post(Uri.https('fanyi-api.baidu.com','/api/trans/vip/translate'),body:{'q':text,'from':japanese?'jp':'zh','to':japanese?'zh':'jp','appid':appid,'salt':salt,'sign':sign}).timeout(const Duration(seconds:30));
    if(res.statusCode!=200)throw Exception('百度翻译 HTTP '+res.statusCode.toString());
    final data=jsonDecode(res.body);
    if(data['error_code']!=null)throw Exception('百度翻译错误 '+data['error_code'].toString());
    return (data['trans_result'] as List).map((r)=>r['dst'].toString()).join('\n');
  }
  return translateOffline(text,japanese);
}

Map<String,String> conjugations(Entry entry){
  final w=(entry['word']??'').toString(),p=(entry['pos']??'').toString().toLowerCase();
  if(w.isEmpty)return {};
  final isSuru=w.endsWith('する')&&(p.contains('vs')||p.contains('suru')||p.contains('verb')||w=='する');
  if(isSuru){final base=w.substring(0,w.length-2);return {'原形':w,'ます形':base+'します','否定形':base+'しない','过去形':base+'した','て形':base+'して','可能形':base+'できる','意向形':base+'しよう','被动形':base+'される','使役形':base+'させる'};}
  if(w=='来る'||w=='くる'){return {'原形':w,'ます形':'来ます（きます）','否定形':'来ない（こない）','过去形':'来た（きた）','て形':'来て（きて）','可能形':'来られる（こられる）','意向形':'来よう（こよう）'};}
  if((p.contains('v1')||p.contains('ichidan')||p.contains('一段'))&&w.endsWith('る')){
    final b=w.substring(0,w.length-1);
    return {'原形':w,'ます形':b+'ます','否定形':b+'ない','过去形':b+'た','て形':b+'て','可能形':b+'られる','意向形':b+'よう','被动形':b+'られる','使役形':b+'させる'};
  }
  if(p.contains('v5')||p.contains('godan')||p.contains('五段')){
    final last=w.substring(w.length-1),b=w.substring(0,w.length-1);
    const forms={'う':['わ','い','え','お','って','った'],'く':['か','き','け','こ','いて','いた'],'ぐ':['が','ぎ','げ','ご','いで','いだ'],'す':['さ','し','せ','そ','して','した'],'つ':['た','ち','て','と','って','った'],'ぬ':['な','に','ね','の','んで','んだ'],'ぶ':['ば','び','べ','ぼ','んで','んだ'],'む':['ま','み','め','も','んで','んだ'],'る':['ら','り','れ','ろ','って','った']};
    final f=forms[last];if(f==null)return {};
    final iku=w=='行く'||w=='いく'||w=='逝く';
    if(w=='ある'||w=='有る'||w=='在る')return {'原形':w,'ます形':'あります','否定形':'ない','过去形':'あった','て形':'あって'};
    if(p.contains('v5aru')||p.contains('v5r-i')||p.contains('v5u-s'))return {};
    return {'原形':w,'ます形':b+f[1]+'ます','否定形':b+f[0]+'ない','过去形':b+(iku?'った':f[5]),'て形':b+(iku?'って':f[4]),'可能形':b+f[2]+'る','意向形':b+f[3]+'う','被动形':b+f[0]+'れる','使役形':b+f[0]+'せる'};
  }
  if((p.contains('adj-i')||p.contains('i-adjective')||p.contains('い形容詞'))&&w.endsWith('い')){
    final b=w=='いい'?'よ':w.substring(0,w.length-1);
    return {'原形':w,'礼貌形':w+'です','否定形':b+'くない','过去形':b+'かった','连接形':b+'くて','副词形':b+'く'};
  }
  return {};
}
