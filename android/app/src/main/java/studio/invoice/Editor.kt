package studio.invoice

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.ui.*
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.*
import studio.invoice.domain.*
import java.time.LocalDate

@Composable fun NumberPad(label:String,value:Long,limit:Long,changed:(Long)->Unit) {
    var open by remember{mutableStateOf(false)}
    var raw by rememberSaveable{mutableStateOf("")}
    Action(label+"   "+fixed(value)){raw=fixed(value);open=true}
    if(open) AlertDialog(onDismissRequest={open=false},title={Text(label)},text={
        Column(verticalArrangement=Arrangement.spacedBy(4.dp)){
            Text(raw.ifBlank{"0"},fontSize=26.sp,fontFamily=FontFamily.Monospace)
            listOf("123","456","789",".0⌫").forEach{row->Row{row.forEach{c->TextButton(onClick={when(c){'⌫'->raw=raw.dropLast(1);'.'->if('.' !in raw)raw=raw.ifBlank{"0"}+".";else->if(raw.length<12)raw+=c}},modifier=Modifier.weight(1f)){Text(c.toString())}}}}
            TextButton(onClick={raw=""}){Text("Clear")}
        }
    },confirmButton={TextButton(enabled=cents(raw)?.let{it<=limit}==true,onClick={changed(cents(raw)!!);open=false}){Text("Apply")}},dismissButton={TextButton(onClick={open=false}){Text("Cancel")}})
}
@Composable fun Editor(original:Bill,book:Book,append:(Bill)->Unit,save:(Bill,Boolean)->Unit,err:(String)->Unit){
    var raw by rememberSaveable(original.id){mutableStateOf(Vault.gson.toJson(original))}
    val b=remember(raw){Vault.gson.fromJson(raw,Bill::class.java)}
    fun set(v:Bill){raw=Vault.gson.toJson(v)}
    fun update(i:Int,line:Line){set(b.copy(lines=b.lines.toMutableList().apply{this[i]=line}))}
    fun submit(share:Boolean){
        when{
            b.client.isBlank()->err("Enter a client name.")
            b.lines.any{it.label.isBlank()||it.qty100<=0}->err("Give each item a description and a positive quantity.")
            runCatching{LocalDate.parse(b.due)>=LocalDate.parse(b.issued)}.getOrDefault(false)==false->err("Enter a due date on or after the issue date, using YYYY-MM-DD.")
            else->save(b,share)
        }
    }
    Kicker("02   /   REVIEW   ·   "+b.number);Head("Invoice draft")
    Field("Client name",b.client){set(b.copy(client=it.take(120)))}
    if(b.client.isBlank())book.clients.take(3).forEach{TextButton(onClick={set(b.copy(client=it))}){Text(it)}}
    Field("Due date (YYYY-MM-DD)",b.due){set(b.copy(due=it.take(10)))}
    Kicker("Items   /   "+b.issuer.currency);if(b.lines.any{it.unitCents==0L})Body("An item has a zero rate. Check the amounts before sharing.")
    b.lines.forEachIndexed{i,line->
        HorizontalDivider();Field("Item "+(i+1),line.label){update(i,line.copy(label=it.take(160)))}
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)){Box(Modifier.weight(1f)){NumberPad("Qty",line.qty100,1000000){update(i,line.copy(qty100=it))}};Box(Modifier.weight(1.4f)){NumberPad("Rate",line.unitCents,100000000){update(i,line.copy(unitCents=it))}}}
        if(b.lines.size>1)TextButton(onClick={set(b.copy(lines=b.lines.filterIndexed{j,_->j!=i}))}){Text("Remove item "+(i+1))}
    }
    if(b.lines.size<100){Action("Add line"){set(b.copy(lines=b.lines+Line()))};Action("Add by voice"){append(b)}}
    NumberPad("Tax %",b.taxBps,10000){set(b.copy(taxBps=it))}
    book.taxPresets.filter{it!=b.taxBps}.take(3).forEach{TextButton(onClick={set(b.copy(taxBps=it))}){Text("Use "+fixed(it)+"% preset")}}
    Body("Subtotal "+fixed(b.subtotal)+"     Tax "+fixed(b.tax));Head(b.issuer.currency+" "+fixed(b.total))
    Action(if(b.paid)"Status · Paid" else "Status · Unpaid"){set(b.copy(paid=!b.paid))}
    Action("Save invoice",true){submit(false)};Action("Save & share PDF"){submit(true)}
}
@Composable fun ProfileEditor(original:Profile,save:(Profile)->Unit,err:(String)->Unit){
    var json by rememberSaveable{mutableStateOf(Vault.gson.toJson(original))}
    val p=Vault.gson.fromJson(json,Profile::class.java)
    fun set(v:Profile){json=Vault.gson.toJson(v)}
    Kicker("SETTINGS   /   ISSUER");Head("Business card")
    Field("Business name",p.business){set(p.copy(business=it.take(100)))}
    Field("Trade title",p.trade){set(p.copy(trade=it.take(100)))}
    Field("Email or phone",p.contact){set(p.copy(contact=it.take(240)))}
    Field("Business mark (up to 8 characters)",p.mark){set(p.copy(mark=it.take(8)))}
    Field("Payment instructions",p.payment){set(p.copy(payment=it.take(500)))}
    Kicker("Currency");Row{currencies.chunked(3).forEach{col->Column(Modifier.weight(1f)){col.forEach{c->TextButton(onClick={set(p.copy(currency=c))}){Text(if(c==p.currency)"[$c]" else c)}}}}}
    NumberPad("Default tax %",p.taxBps,10000){set(p.copy(taxBps=it))}
    Action("Save profile",true){if(p.business.isBlank())err("Enter your business name.")else save(p)}
}
