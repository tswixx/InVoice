package studio.invoice.domain

import com.google.gson.*
import java.time.LocalDate
import java.util.UUID
import java.util.Locale
import java.math.BigDecimal

val currencies = listOf("USD","ZAR","EUR","GBP","CAD","AUD")
val themes = listOf("Drafting Paper","Carbon Slate","Blueprint Indigo","High-Sun Field")
fun fixed(n: Long) = "%d.%02d".format(Locale.ROOT, n / 100, n % 100)
fun cents(s: String) = s.trim().takeIf { it.matches(Regex("""\d{1,8}(\.\d{1,2})?""")) }?.let { BigDecimal(it).movePointRight(2).longValueExact() }
fun uid() = UUID.randomUUID().toString().lowercase()
data class Profile(val business:String="", val trade:String="", val contact:String="", val currency:String="USD", val taxBps:Long=0, val payment:String="", val mark:String="IV")
data class Line(val label:String="", val qty100:Long=100, val unitCents:Long=0) {
    val total get() = (qty100*unitCents+50)/100
}
data class Bill(val id:String=uid(), val client:String="", val issued:String=LocalDate.now().toString(), val due:String=LocalDate.now().plusDays(7).toString(), val issuer:Profile=Profile(), val taxBps:Long=issuer.taxBps, val lines:List<Line> = listOf(Line()), val paid:Boolean=false) {
    val subtotal get() = lines.sumOf { it.total }
    val tax get() = subtotal / 10000 * taxBps + (subtotal % 10000 * taxBps + 5000) / 10000
    val total get() = subtotal + tax
    val number get() = "IV-" + id.take(8).uppercase()
}
data class Book(val version:Int=1, val profile:Profile=Profile(), val clients:List<String> = emptyList(), val taxPresets:List<Long> = emptyList(), val invoices:List<Bill> = emptyList(), val theme:String=themes.first(), val sounds:Boolean=true) {
    fun put(b:Bill):Book = copy(invoices=(listOf(b)+invoices.filter { it.id!=b.id }).sortedByDescending { it.issued }, clients=(clients+b.client).distinct(), taxPresets=(taxPresets+b.taxBps).distinct())
    fun merge(incoming:Book):Book = incoming.copy(invoices=(invoices+incoming.invoices).distinctBy { it.id }.sortedByDescending { it.issued }, clients=(clients+incoming.clients).distinct(), taxPresets=(taxPresets+incoming.taxPresets).distinct())
}
object Vault {
    val gson = GsonBuilder().setPrettyPrinting().disableHtmlEscaping().create()
    private fun Profile.check() { require(business.length<=100 && trade.length<=100 && contact.length<=240 && payment.length<=500 && mark.length<=8 && currency in currencies && taxBps in 0..10000) }
    fun validate(b:Book):Book {
        require(b.version==1 && b.theme in themes && b.invoices.size<=10000 && b.clients.size<=20000)
        b.profile.check()
        require(b.clients.all { it.isNotBlank() && it.length<=120 } && b.taxPresets.all { it in 0..10000 })
        require(b.invoices.distinctBy { it.id }.size==b.invoices.size)
        b.invoices.forEach { i ->
            require(i.id.matches(Regex("[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}")))
            i.issuer.check()
            require(i.client.isNotBlank() && i.client.length<=120 && i.taxBps in 0..10000 && !LocalDate.parse(i.due).isBefore(LocalDate.parse(i.issued)))
            require(i.lines.size in 1..100 && i.lines.all { it.label.isNotBlank() && it.label.length<=160 && it.qty100 in 1..1000000 && it.unitCents in 0..100000000 })
        }
        return b
    }
    // Check presence and JSON types before Gson can supply JVM defaults.
    private fun shape(v:JsonElement, sample:JsonElement) {
        when {
            sample.isJsonObject -> { require(v.isJsonObject); sample.asJsonObject.entrySet().forEach { (k,t)->shape(requireNotNull(v.asJsonObject[k]),t) } }
            sample.isJsonArray -> { require(v.isJsonArray); v.asJsonArray.forEach { shape(it,sample.asJsonArray[0]) } }
            sample.asJsonPrimitive.isNumber -> require(v.isJsonPrimitive && v.asJsonPrimitive.isNumber && Regex("""-?\d{1,18}""").matches(v.asString))
            sample.asJsonPrimitive.isString -> require(v.isJsonPrimitive && v.asJsonPrimitive.isString)
            else -> require(v.isJsonPrimitive && v.asJsonPrimitive.isBoolean)
        }
    }
    fun decode(text:String):Book {
        require(text.toByteArray().size<=8*1024*1024)
        val j=JsonParser.parseString(text)
        shape(j,gson.toJsonTree(Book(clients=listOf(""),taxPresets=listOf(0),invoices=listOf(Bill()))))
        return validate(gson.fromJson(j, Book::class.java))
    }
}
