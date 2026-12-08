package studio.invoice

import androidx.compose.runtime.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import studio.invoice.domain.*

data class Ink(val paper:Color,val surface:Color,val text:Color,val quiet:Color,val accent:Color,val onAccent:Color,val border:Color)
private fun c(v:Int)=Color(0xff000000 or v.toLong())
fun palette(name:String):Ink {
    val a=when(name){
        themes[1]->listOf(0x17201f,0x222d2b,0xf3f0e6,0xb7c4bb,0xf5bc60,0x17201f,0x495550)
        themes[2]->listOf(0x102640,0x193450,0xf6f5eb,0xb4cce2,0x9dd3f5,0x112a42,0x3d5973)
        themes[3]->listOf(0xffffff,0xffffff,0x090b09,0x393e37,0xffce35,0x090b09,0x696e67)
        else->listOf(0xf5f2e9,0xfffcf4,0x22302d,0x56615a,0xf1b344,0x22302d,0xcfcbbf)
    }.map(::c)
    return Ink(a[0],a[1],a[2],a[3],a[4],a[5],a[6])
}
val LocalInk=staticCompositionLocalOf { palette(themes[0]) }
@Composable fun Kicker(s:String){Text(s.uppercase(),color=LocalInk.current.quiet,fontFamily=FontFamily.Monospace,fontWeight=FontWeight.Bold,fontSize=11.sp,letterSpacing=1.2.sp)}
@Composable fun Head(s:String){Text(s,color=LocalInk.current.text,fontSize=32.sp,lineHeight=37.sp,fontWeight=FontWeight.Bold,letterSpacing=(-1).sp)}
@Composable fun Body(s:String){Text(s,color=LocalInk.current.quiet,fontSize=15.sp,lineHeight=21.sp)}
@Composable fun Action(s:String,primary:Boolean=false,enabled:Boolean=true,click:()->Unit){
    val p=LocalInk.current
    Surface(onClick=click,enabled=enabled,shape=RoundedCornerShape(9.dp),color=if(primary)p.accent else p.surface,
        border=BorderStroke(1.dp,p.border),modifier=Modifier.fillMaxWidth().heightIn(min=48.dp)){
        Box(Modifier.padding(12.dp),contentAlignment=Alignment.Center){Text(s,color=(if(primary)p.onAccent else p.text).copy(alpha=if(enabled)1f else .5f),fontWeight=FontWeight.SemiBold)}
    }
}
@Composable fun Field(title:String,value:String,decimal:Boolean=false,onChange:(String)->Unit){
    OutlinedTextField(value,onChange,label={Text(title)},modifier=Modifier.fillMaxWidth(),singleLine=true,
        keyboardOptions=KeyboardOptions(keyboardType=if(decimal) KeyboardType.Decimal else KeyboardType.Text))
}
@Composable fun Mark(size:Int=40){
    val p=LocalInk.current
    Canvas(Modifier.size(size.dp).background(p.accent,RoundedCornerShape(8.dp))){
        val w=this.size.width
        listOf(.18f,.42f,.65f,.34f,.18f).forEachIndexed { i,h->
            val x=(.25f+i*.125f)*w;drawLine(p.onAccent,Offset(x,w*(.5f-h/2)),Offset(x,w*(.5f+h/2)),w*.065f,StrokeCap.Round)
        }
    }
}
