package studio.invoice
import studio.invoice.domain.*
import java.io.File
import java.time.LocalDate
import org.junit.Test
import org.junit.Assert.*
import com.google.gson.JsonParser
class DomainTests{
    @Test fun sharedExamples(){
        val sample=File("../../ios/Core/Tests/Fixtures/dictation.json")
        JsonParser.parseString(sample.readText()).asJsonArray.forEach{el->
            val x=el.asJsonObject;val d=LocalDate.of(2026,1,1);val b=Dictation.parse(x["text"].asString,Profile(),d)
            assertEquals(x["client"].asString,b.client);assertEquals(x["labels"].asJsonArray.map{it.asString},b.lines.map{it.label})
            assertEquals(x["qty"].asJsonArray.map{it.asLong},b.lines.map{it.qty100});assertEquals(x["unit"].asJsonArray.map{it.asLong},b.lines.map{it.unitCents})
            assertEquals(x["tax"].asLong,b.taxBps);assertEquals(x["total"].asLong,b.total);assertEquals(d.plusDays(x["days"].asLong).toString(),b.due)
        }
    }
    @Test fun archiveIsPortable(){val b=Book().put(Dictation.parse("Invoice Ada 10 dollars for parts",Profile()));assertEquals(b,Vault.decode(Vault.gson.toJson(b)));assertEquals(b,b.merge(b))}
    @Test fun invalidImportsFail(){listOf("{}","{\"version\":2}",Vault.gson.toJson(Book()).replace("\"sounds\": true","\"sounds\": 1"),Vault.gson.toJson(Book()).replace("\"taxBps\": 0","\"taxBps\": -1")).forEach{assertThrows(Exception::class.java){Vault.decode(it)}}}
    @Test fun roundHalfUp(){val b=Bill(lines=listOf(Line("time",150,101)),taxBps=1000);assertEquals(152,b.subtotal);assertEquals(15,b.tax);assertEquals(167,b.total)}
}
