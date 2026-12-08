package studio.invoice.domain

import java.time.LocalDate

object Dictation {
    private val names="zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(" ").mapIndexed { n,s -> s to n }.toMap()+
        listOf("twenty","thirty","forty","fifty","sixty","seventy","eighty","ninety").mapIndexed { n,s->s to (20+10*n) }.toMap()
    private val word="(?:"+ (names.keys+listOf("hundred","thousand")).joinToString("|") +")"
    private val words=Regex("""\b$word(?:(?:[ -]+(?:and )?)$word)*\b""",RegexOption.IGNORE_CASE)
    fun numbers(s:String)=words.replace(s) { match->
        var sum=0L; var group=0L
        match.value.lowercase().split(Regex("[ -]+")).forEach { w-> when(w) {
            "hundred" -> group=group.coerceAtLeast(1)*100
            "thousand" -> {sum+=group.coerceAtLeast(1)*1000;group=0}
            else -> group+=(names[w]?:0)
        } }
        (sum+group).toString()
    }
    fun parse(raw:String, p:Profile, today:LocalDate=LocalDate.now()):Bill {
        var text=numbers(raw.take(6000)).trim().trimEnd('.',',')
        val due=Regex("""(?i)\b(?:due\s+(?:in\s+)?|net\s+)(\d{1,3})\s*(?:days?)?\b""").find(text)
        val tax=Regex("""(?i)(?:\b(?:tax|vat)\s+(?:at\s+)?(\d+(?:\.\d+)?)\s*(?:percent|%)?|(\d+(?:\.\d+)?)\s*(?:percent|%)\s*(?:tax|vat))""").find(text)
        val rate=tax?.groupValues?.drop(1)?.firstOrNull { it.isNotEmpty() }?.let(::cents)?.takeIf { it in 0..10000 } ?: p.taxBps
        val days=due?.groupValues?.get(1)?.toLongOrNull()?:7
        listOfNotNull(due,tax).sortedByDescending { it.range.first }.forEach { text=text.removeRange(it.range) }
        text=text.trim().trimEnd(',', ' ','.').replace(Regex("""(?i)\s+(plus|and|with)$"""),"").trim()
        val who=Regex("""(?i)^(?:invoice|bill)\s+(?:for\s+)?(.+?)(?=\s*[,;]|\s+for\s+|\s+[$£€]?\d|$)""").find(text)
        val client=who?.groupValues?.get(1)?.trim().orEmpty()
        if(who!=null) text=text.substring(who.range.last+1).trimStart(' ',',',';').replace(Regex("(?i)^for\\s+"),"")
        val parts=text.split(Regex("""(?i)\s+(?:plus|and(?=\s+[$£€]?\d))\s+|[;\n]|,\s*(?=[$£€]?\d)""")).map{it.trim(' ','.',',')}.filter{it.isNotEmpty()}
        val amount="""[$£€]?\s*(\d+(?:\.\d{1,2})?)\s*(?:dollars?|rands?|pounds?|euros?|USD|ZAR|GBP|EUR)?"""
        val lines=parts.take(100).map { item ->
            val many=Regex("""(?i)^(\d+(?:\.\d{1,2})?)\s+(.+?)\s+(?:at|@)\s*$amount(?:\s+(?:each|per\s+\w+))?$""").matchEntire(item)
            val first=Regex("""(?i)^$amount\s+(?:for\s+)?(.+)$""").matchEntire(item)
            val last=Regex("""(?i)^(.+?)\s+(?:for|at|@)\s*$amount$""").matchEntire(item)
            when {
                many!=null -> Line(many.groupValues[2],cents(many.groupValues[1])?:100,cents(many.groupValues[3])?:0)
                first!=null -> Line(first.groupValues[2],100,cents(first.groupValues[1])?:0)
                last!=null -> Line(last.groupValues[1],100,cents(last.groupValues[2])?:0)
                else -> Line(item,100,0)
            }
        }
        return Bill(client=client,issued=today.toString(),due=today.plusDays(days).toString(),issuer=p,taxBps=rate,lines=lines.ifEmpty { listOf(Line()) })
    }
}
