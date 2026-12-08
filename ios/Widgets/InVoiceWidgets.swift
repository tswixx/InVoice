import SwiftUI
import WidgetKit
struct DeskEntry:TimelineEntry{let date:Date,book:Book?}
struct Provider:TimelineProvider {
    func placeholder(in context:Context)->DeskEntry{DeskEntry(date:Date(),book:Book())}
    func getSnapshot(in context:Context,completion:@escaping(DeskEntry)->Void){completion(DeskEntry(date:Date(),book:try? Disk.load()))}
    func getTimeline(in context:Context,completion:@escaping(Timeline<DeskEntry>)->Void){completion(Timeline(entries:[DeskEntry(date:Date(),book:try? Disk.load())],policy:.after(Date().addingTimeInterval(1800))))}
}
struct WidgetFace:View{
    let entry:DeskEntry,mode:String
    @Environment(\.widgetFamily) var family
    var base:String{String((Bundle.main.bundleIdentifier ?? "studio.invoice.mobile.widgets").dropLast(".widgets".count))}
    var body:some View{
        let book=entry.book ?? Book(),ink=Ink(book.theme)
        VStack(alignment:.leading,spacing:5){
            if family == .accessoryCircular || family == .accessoryRectangular {
                HStack{Mark(size:28);if family == .accessoryRectangular {Text("Record a job").font(.headline)}}
            }else if mode=="quick"{Mark(size:40);Spacer();Text("InVoice").font(.caption.monospaced());Text("Record a job").font(.headline)}
            else if entry.book==nil {Text("Open InVoice to access your ledger.")}
            else {
                let rows=book.invoices.filter{mode=="unpaid" ? !$0.paid : $0.issued.prefix(7)==Day.format().prefix(7)}
                Text(mode=="unpaid" ? "INVOICE   /   OUTSTANDING":"INVOICE   /   MONTHLY PULSE").font(.caption2.monospaced().bold())
                let sums=Dictionary(grouping:rows,by:{$0.issuer.currency})
                ViewThatFits(in:.vertical){
                    VStack(alignment:.leading){ForEach(sums.isEmpty ? [book.profile.currency]:sums.keys.sorted(),id:\.self){cur in Text(cur+" "+fixed((sums[cur] ?? []).reduce(0){$0+$1.total})).font(.headline.monospacedDigit())}}
                    Text("Balances in \(sums.count) currencies").font(.subheadline)
                }
                if mode=="unpaid"{Text("\(rows.filter{$0.due<Day.format()}.count) overdue · View ledger").font(.caption)}
                else {
                    let paid=rows.filter(\.paid).count
                    ProgressView(value:rows.isEmpty ? 0:Double(paid)/Double(rows.count)).tint(ink.text)
                    Text("\(paid) paid / \(rows.count-paid) pending").font(.caption)
                    ForEach(Array(book.invoices.prefix(3))){b in Button(intent:TogglePayment(b.id)){HStack{Text(b.client).lineLimit(1);Spacer();Text(b.paid ? "Paid":"Unpaid").font(.caption.monospacedDigit())}}.buttonStyle(.plain).padding(.vertical,3)}
                }
            }
        }.privacySensitive(mode != "quick").frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
        .foregroundStyle(ink.text).containerBackground(ink.paper,for:.widget).environment(\.ink,ink)
        .widgetURL(URL(string:base+"://"+(mode=="quick" ? "capture":mode=="unpaid" ? "unpaid":"home")))
    }
}
struct Quick:Widget{let kind="InVoiceQuick"
    var body:some WidgetConfiguration{StaticConfiguration(kind:kind,provider:Provider()){WidgetFace(entry:$0,mode:"quick")}.configurationDisplayName("Quick record").description("Open the InVoice recorder.").supportedFamilies([.systemSmall,.accessoryCircular,.accessoryRectangular])}}
struct Unpaid:Widget{let kind="InVoiceUnpaid"
    var body:some WidgetConfiguration{StaticConfiguration(kind:kind,provider:Provider()){WidgetFace(entry:$0,mode:"unpaid")}.configurationDisplayName("Unpaid ledger").description("See outstanding amounts and overdue invoices.").supportedFamilies([.systemMedium])}}
struct Pulse:Widget{let kind="InVoicePulse"
    var body:some WidgetConfiguration{StaticConfiguration(kind:kind,provider:Provider()){WidgetFace(entry:$0,mode:"pulse")}.configurationDisplayName("Monthly pulse").description("See monthly billing and update payment status.").supportedFamilies([.systemLarge])}}
@main struct FieldWidgets:WidgetBundle{var body:some Widget{Quick();Unpaid();Pulse()}}
