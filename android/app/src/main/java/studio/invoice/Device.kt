package studio.invoice

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.util.AtomicFile
import androidx.core.content.FileProvider
import java.io.File
import studio.invoice.domain.*

class Disk(context:Context) {
    private val file=AtomicFile(File(context.filesDir,"field-book.json"))
    fun load():Book = try { file.openRead().bufferedReader().use { Vault.decode(it.readText()) } }
        catch(e:java.io.FileNotFoundException){ Book() }
    fun save(book:Book) {
        val bytes=Vault.gson.toJson(Vault.validate(book)).toByteArray()
        require(bytes.size<=8*1024*1024) { "This ledger has reached its backup size limit." }
        val stream=file.startWrite()
        try { stream.write(bytes); file.finishWrite(stream) } catch(e:Exception){file.failWrite(stream);throw e}
    }
}

fun sharePdf(context:Context,b:Bill) {
    val dir=File(context.cacheDir,"pdf").apply { mkdirs() }
    val file=File(dir,b.number+".pdf")
    val doc=PdfDocument(); try {
        var pageNo=0
        fun page()=doc.startPage(PdfDocument.PageInfo.Builder(595,842,++pageNo).create())
        var page=page(); var y=64f
        val paint=Paint(Paint.ANTI_ALIAS_FLAG)
        fun line(text:String,x:Float,y:Float,size:Float=12f,bold:Boolean=false,mono:Boolean=false){
            paint.color=Color.rgb(33,45,41); paint.textSize=size
            paint.typeface=Typeface.create(if(mono)"monospace" else "sans-serif",if(bold) Typeface.BOLD else Typeface.NORMAL)
            page.canvas.drawText(text,x,y,paint)
        }
        fun right(text:String,y:Float,size:Float=12f){
            paint.textSize=size;paint.typeface=Typeface.MONOSPACE
            line(text,550-paint.measureText(text),y,size,mono=true)
        }
        fun finish(){line("InVoice   /   "+b.number+"     ·     "+pageNo,45f,811f,9f,mono=true);doc.finishPage(page)}
        fun room(h:Int){if(y+h>775){finish();page=page();y=62f}}
        fun paragraph(s:String,size:Float=12f,width:Float=495f,bold:Boolean=false) {
            s.lines().forEach { src->
                var rest=src
                while(rest.isNotEmpty()){
                    room(23);paint.textSize=size;paint.typeface=Typeface.create("sans-serif",if(bold) Typeface.BOLD else Typeface.NORMAL)
                    var n=paint.breakText(rest,true,width,null).coerceAtLeast(1)
                    if(n<rest.length) rest.lastIndexOf(' ',n-1).takeIf { it>0 }?.let { n=it }
                    line(rest.take(n),45f,y,size,bold); y+=size+6;rest=rest.drop(n).trimStart()
                }
            }
        }
        paragraph(b.issuer.mark+"    /    "+b.issuer.business.ifBlank{"InVoice"},18f,bold=true)
        paragraph(b.issuer.trade);paragraph(b.issuer.contact); y+=20
        paragraph("INVOICE",32f,bold=true);paragraph(b.number);paragraph("Issued "+b.issued+"     /     Due "+b.due)
        y+=16;paragraph("BILL TO",10f);paragraph(b.client,18f,bold=true);y+=14
        b.lines.forEach { row->
            room(65);paragraph(row.label,14f,bold=true);room(24)
            line(fixed(row.qty100)+" × "+fixed(row.unitCents),45f,y,12f,mono=true);right(fixed(row.total),y);y+=22
            paint.color=Color.LTGRAY;page.canvas.drawLine(45f,y-9,550f,y-9,paint)
        }
        y+=12;room(85)
        listOf("Subtotal" to b.subtotal,"Tax ("+fixed(b.taxBps)+"%)" to b.tax,"Total · "+b.issuer.currency to b.total).forEach { (label,n)->
            line(label,45f,y,14f,true);right(fixed(n),y,14f);y+=24
        }
        if(b.issuer.payment.isNotBlank()){y+=18;room(48);paragraph("PAYMENT INSTRUCTIONS",11f,bold=true);paragraph(b.issuer.payment)}
        finish();file.outputStream().use { doc.writeTo(it) }
    }finally{doc.close()}
    val uri=FileProvider.getUriForFile(context,context.packageName+".share",file)
    val share=Intent(Intent.ACTION_SEND).setType("application/pdf").putExtra(Intent.EXTRA_STREAM,uri)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    share.clipData=android.content.ClipData.newRawUri(b.number,uri)
    context.startActivity(Intent.createChooser(share,"Share "+b.number))
}
