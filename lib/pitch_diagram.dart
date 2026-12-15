import 'package:flutter/material.dart';

List<String> splitMora(String reading){
  final result=<String>[];
  const small='ゃゅょぁぃぅぇぉゎャュョァィゥェォヮ';
  for(final rune in reading.runes){
    final c=String.fromCharCode(rune);
    if(c.trim().isEmpty||c=='・')continue;
    if(result.isNotEmpty&&small.contains(c)){result[result.length-1]+=c;}else{result.add(c);}
  }
  return result;
}
class PitchDiagram extends StatelessWidget{
  final String reading;
  final int position;
  const PitchDiagram({super.key,required this.reading,required this.position});
  @override Widget build(BuildContext context){
    final mora=splitMora(reading);
    if(mora.isEmpty||position<0||position>mora.length)return const SizedBox.shrink();
    final color=Theme.of(context).colorScheme.primary;
    final style=Theme.of(context).textTheme.bodyMedium;
    final high=List<bool>.generate(mora.length+1,(i){
      if(position==1)return i==0;
      if(i==0)return false;
      return position==0||i<position;
    });
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(position==0?'0 · 平板型':position==1?'1 · 头高型':position==mora.length?'$position · 尾高型':'$position · 中高型'),
      SizedBox(height:68,child:CustomPaint(painter:_PitchPainter(high,color),child:const SizedBox.expand())),
      Row(children:[for(final c in [...mora,'助词'])Expanded(child:Text(c,textAlign:TextAlign.center,style:style))])
    ]);
  }
}
class _PitchPainter extends CustomPainter{
  final List<bool> high;
  final Color color;
  _PitchPainter(this.high,this.color);
  @override void paint(Canvas canvas,Size size){
    final points=List.generate(high.length,(i)=>Offset(size.width*(i+.5)/high.length,high[i]?15:49));
    final paint=Paint()..color=color..strokeWidth=2..style=PaintingStyle.stroke;
    for(int i=1;i<points.length;i++){canvas.drawLine(points[i-1],points[i],paint);}
    paint.style=PaintingStyle.fill;
    for(final p in points){canvas.drawCircle(p,4,paint);}
  }
  @override bool shouldRepaint(covariant _PitchPainter oldDelegate)=>oldDelegate.color!=color||oldDelegate.high!=high;
}
