package studio.invoice

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.*
import androidx.glance.*
import androidx.glance.action.*
import androidx.glance.appwidget.*
import androidx.glance.appwidget.action.*
import androidx.glance.layout.*
import androidx.glance.text.*
import androidx.glance.unit.ColorProvider
import studio.invoice.domain.*
import java.time.LocalDate

val idKey=ActionParameters.Key<String>("invoice_id")
class TogglePaid:ActionCallback{
    override suspend fun onAction(context:Context,glanceId:GlanceId,parameters:ActionParameters){
        val id=parameters[idKey]?:return
        val disk=Disk(context);val book=disk.load()
        val bill=book.invoices.firstOrNull{it.id==id}?:return
        disk.save(book.put(bill.copy(paid=!bill.paid)));refreshWidgets(context)
    }
}
suspend fun refreshWidgets(c:Context){listOf("quick","unpaid","pulse").forEach{when(it){"quick"->QuickWidget();"unpaid"->UnpaidWidget();else->PulseWidget()}.updateAll(c)}}
open class FieldWidget(private val mode:String):GlanceAppWidget(){
    override suspend fun provideGlance(context:Context,id:GlanceId){
        provideContent { val data=runCatching{Disk(context).load()}.getOrNull()
            if(data==null)Text("Open InVoice to restore your ledger.") else WidgetBody(context,mode,data) }
    }
}
class QuickWidget:FieldWidget("quick")
class UnpaidWidget:FieldWidget("unpaid")
class PulseWidget:FieldWidget("pulse")
class QuickReceiver:GlanceAppWidgetReceiver(){override val glanceAppWidget=QuickWidget()}
class UnpaidReceiver:GlanceAppWidgetReceiver(){override val glanceAppWidget=UnpaidWidget()}
class PulseReceiver:GlanceAppWidgetReceiver(){override val glanceAppWidget=PulseWidget()}
@Composable private fun WidgetBody(c:Context,mode:String,b:Book){
    val p=palette(b.theme);val today=LocalDate.now().toString()
    fun route(name:String)=actionStartActivity(Intent(c,MainActivity::class.java).putExtra("screen",name).setAction("studio.invoice."+name))
    val rows=b.invoices.filter{if(mode=="unpaid")!it.paid else it.issued.take(7)==today.take(7)}
    Column(GlanceModifier.fillMaxSize().background(ColorProvider(if(mode=="quick")p.accent else p.paper)).padding(12.dp)){
        val color=ColorProvider(if(mode=="quick")p.onAccent else p.text)
        val base=TextStyle(color=color,fontSize=13.sp)
        Text("InVoice",style=TextStyle(color=color,fontWeight=FontWeight.Bold,fontSize=16.sp))
        when(mode){
            "quick"->{Column(GlanceModifier.fillMaxSize().clickable(route("capture")),verticalAlignment=Alignment.CenterVertically){Image(ImageProvider(R.drawable.brand),"Record",GlanceModifier.size(40.dp));Text("Record a job",style=base)}}
            else->{
                Text(if(mode=="unpaid")"Outstanding" else "Monthly pulse",style=base,modifier=GlanceModifier.clickable(route(if(mode=="unpaid")"unpaid" else "home")))
                (rows.groupBy{it.issuer.currency}.ifEmpty{mapOf(b.profile.currency to emptyList())}).forEach{(cur,list)->Text(cur+" "+fixed(list.sumOf{it.total}),style=base)}
                if(mode=="unpaid")Text(rows.count{it.due<today}.toString()+" overdue · View ledger",style=base,modifier=GlanceModifier.clickable(route("unpaid"))) else {
                    LinearProgressIndicator(progress=if(rows.isEmpty())0f else rows.count{it.paid}.toFloat()/rows.size)
                    Text(rows.count{it.paid}.toString()+" paid / "+rows.count{!it.paid}+" pending",style=base)
                    b.invoices.take(3).forEach{i->Text((if(i.paid)"Paid" else "Unpaid")+" · "+i.client,style=base,modifier=GlanceModifier.fillMaxWidth().clickable(actionRunCallback<TogglePaid>(actionParametersOf(idKey to i.id))).padding(vertical=5.dp))}
                }
            }
        }
    }
}
