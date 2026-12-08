import SwiftUI
import WidgetKit
import UniformTypeIdentifiers

@main struct InVoiceApp:App {var body:some Scene{WindowGroup{Workspace()}}}
final class FieldDesk:ObservableObject {
    @Published var book=Book();@Published var error="";@Published var blocked=false
    init(){reload()}
    func reload(){do{book=try Disk.load();blocked=false}catch{blocked=true;self.error="Ledger could not be read. Restore a backup before saving."}}
    @discardableResult func change(recover:Bool=false,_ mutate:(inout Book)throws->Void)->Bool{
        do{book=try Disk.edit(recover:recover,mutate);blocked=false;WidgetCenter.shared.reloadAllTimelines();return true}
        catch{self.error=error.localizedDescription;return false}
    }
    let foley=Foley()
}
struct Workspace:View {
    @StateObject private var desk=FieldDesk();@StateObject private var capture=Capture()
    @Environment(\.scenePhase) var phase
    @State private var screen="home";@State private var words="";@State private var adding=false;@State private var unpaid=false;@State private var draft=Bill();@State private var profile=Profile()
    @State private var backup=BackupFile(Data());@State private var exporting=false;@State private var importing=false;@State private var confirm=false
    @State private var incoming:Book?;@State private var share:ShareFile?
    var ink:Ink{Ink(desk.book.theme)}
    func home(){capture.cancel();screen="home";adding=false;desk.error=""}
    func review(_ s:String){
        let b=Dictation.parse(s,desk.book.profile)
        if adding{draft.lines=Array((draft.lines+b.lines).prefix(100))}else{draft=b}
        adding=false;screen="review";desk.error="";desk.foley.play("paper",sound:desk.book.sounds)
    }
    func start(){guard !capture.active && !capture.finishing else{return};desk.error="";desk.foley.play("relay",sound:desk.book.sounds)
        capture.start(partial:{words=$0},done:{review($0)},error:{desk.error=$0;screen="capture"})}
    func release(){capture.stop{desk.error="Dictation timed out. Review the text or try again.";screen="capture"}}
    func save(_ sharePDF:Bool){
        guard draft.valid else{desk.error=Fault.invoice.localizedDescription;return}
        if desk.change({$0.put(draft)}) {
            if sharePDF {do{share=ShareFile(url:try PDF.render(draft));desk.error="";desk.foley.play("paper",sound:desk.book.sounds)}catch{desk.error="Invoice saved. PDF could not be created."}}
            else {home();desk.error="Invoice saved.";desk.foley.play("chime",sound:desk.book.sounds)}
        }
    }
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:10){Mark();Text("InVoice").font(.title2.bold());Spacer()
                Button(screen=="home" ? "Settings":"Close"){
                    if screen=="home"{capture.cancel();desk.error="";screen="settings"}
                    else if screen=="capture" && adding{capture.cancel();adding=false;screen="review"}
                    else{home()}
                }.frame(minHeight:44)
            }.padding(.horizontal,20).padding(.vertical,5);Divider()
            ScrollView{LazyVStack(alignment:.leading,spacing:14){
                if !desk.error.isEmpty{Text(desk.error).padding(12).frame(maxWidth:.infinity,alignment:.leading).background(ink.surface)}
                switch screen{
                case "capture":captureView
                case "review":ReviewEditor(b:$draft,book:desk.book,append:{adding=true;words="";screen="capture"},submit:save)
                case "settings":settings
                case "profile":ProfileEditor(p:$profile){guard profile.valid && !profile.business.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{desk.error="Check the business name, mark and field lengths.";return}
                    if desk.change({b in b.profile=profile;if !b.taxPresets.contains(profile.taxBps){b.taxPresets.append(profile.taxBps)}}){home();desk.error="Profile saved."}}
                case "account":AccountView()
                case "guide":GuideView()
                default:ledger
                }
            }.padding(20).frame(maxWidth:680).frame(maxWidth:.infinity)}.id(screen).scrollDismissesKeyboard(.interactively)
        }.background(ink.paper.ignoresSafeArea()).foregroundStyle(ink.text).tint(ink.text).environment(\.ink,ink)
        .preferredColorScheme([themes[1],themes[2]].contains(desk.book.theme) ? .dark:.light)
        .onChange(of:phase){_,value in if value == .background{capture.cancel()}else if value == .active{desk.reload()}}
        .onOpenURL{url in guard url.scheme==Bundle.main.bundleIdentifier else{return};if url.host=="capture"{home();words="";screen="capture"}else if url.host=="unpaid"{home();unpaid=true}else if url.host=="home"{home();unpaid=false}}
        .sheet(item:$share){ShareSheet(file:$0.url)}
        .fileExporter(isPresented:$exporting,document:backup,contentType:.json,defaultFilename:"InVoice-backup"){r in switch r{case .success:desk.error="Backup saved.";case .failure(let e):desk.error=e.localizedDescription}}
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]){r in do{
            let url=try r.get(),access=url.startAccessingSecurityScopedResource();defer{if access{url.stopAccessingSecurityScopedResource()}}
            let h=try FileHandle(forReadingFrom:url);defer{try? h.close()};let data=try h.read(upToCount:8*1024*1024+1) ?? Data()
            incoming=try Book.decode(data);confirm=true
        }catch{desk.error="Could not import this file. Your ledger is unchanged."}}
        .confirmationDialog("Merge backup?",isPresented:$confirm,titleVisibility:.visible,actions:{Button("Merge backup"){if let incoming,desk.change(recover:true,{$0=$0.merged(incoming)}){desk.error="Backup merged."};incoming=nil};Button("Cancel",role:.cancel){incoming=nil}}
            ,message:{Text("Import \(incoming?.invoices.count ?? 0) invoices and use the backup profile and settings. Existing invoices with matching IDs are kept.")})
    }
    @ViewBuilder var ledger:some View{
        Kicker("FIELD DESK   /   "+Day.format());TitleText("Your ledger")
        VStack(alignment:.leading,spacing:9){
            Kicker("Outstanding")
            let open=desk.book.invoices.filter{!$0.paid}
            let sums=Dictionary(grouping:open,by:{$0.issuer.currency})
            ForEach(sums.isEmpty ? [desk.book.profile.currency] : sums.keys.sorted(),id:\.self){cur in Text(cur+" "+fixed((sums[cur] ?? []).reduce(0){$0+$1.total})).font(.system(.title,design:.monospaced))}
            Text("\(open.count) unpaid invoices").foregroundStyle(ink.quiet)
        }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(ink.surface,in:RoundedRectangle(cornerRadius:12)).overlay{RoundedRectangle(cornerRadius:12).strokeBorder(ink.border)}
        Recorder(capture:capture,start:start,stop:release)
        Control("Type a new invoice"){capture.cancel();adding=false;words="";screen="capture";desk.error=""}
        HStack{Kicker(unpaid ? "Unpaid invoices":"Recent invoices");Spacer();Button(unpaid ? "Show all":"Unpaid only"){unpaid.toggle()}}
        let rows=desk.book.invoices.filter{!unpaid || !$0.paid}
        if rows.isEmpty{Text(desk.book.invoices.isEmpty ? "No invoices yet. Record a job or type the details to create your first one.":"All invoices are paid.").foregroundStyle(ink.quiet)}
        ForEach(rows){b in Button{capture.cancel();draft=b;screen="review";desk.error=""} label:{VStack(alignment:.leading,spacing:5){Kicker(b.number+"   /   "+(b.paid ? "Paid":b.due<Day.format() ? "Overdue":"Unpaid"));Text(b.client).font(.headline);Text("\(b.issuer.currency) \(fixed(b.total))   ·   due \(b.due)").monospacedDigit()}.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(ink.surface,in:RoundedRectangle(cornerRadius:8))}.buttonStyle(Press())}
    }
    @ViewBuilder var captureView:some View {
        Kicker("01   /   CAPTURE");TitleText(adding ? "Add another item":"Speak the job")
        Text("Hold the recorder, say the client, work and price, then release to review.")
        Recorder(capture:capture,start:start,stop:release)
        if capture.active{Control("Finish recording",action:release)}
        Kicker("Job details");TextField("Invoice Marcus Vance 480 dollars for panel repair, plus 95 dollars for parts, due in seven days.",text:$words,axis:.vertical).lineLimit(3...8).padding(12).background(ink.surface,in:RoundedRectangle(cornerRadius:8)).disabled(capture.active || capture.finishing)
        Control("Review items",true){review(words)}.disabled(words.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || capture.active || capture.finishing)
        Control("Enter items manually"){if !adding{draft=Bill(issuer:desk.book.profile,taxBps:desk.book.profile.taxBps)};adding=false;screen="review"}.disabled(capture.active || capture.finishing)
    }
    @ViewBuilder var settings:some View{
        Kicker("FIELD DESK   /   SETTINGS");TitleText("Workshop")
        Control("Business profile & tax"){profile=desk.book.profile;screen="profile";desk.error=""}
        Control("Account"){screen="account";desk.error=""};Control("Field guide"){screen="guide";desk.error=""}
        Kicker("Appearance");ForEach(themes,id:\.self){t in Control((desk.book.theme==t ? "Selected · ":"")+t){desk.change{$0.theme=t}}}
        Control(desk.book.sounds ? "Sound cues on":"Sound cues off"){desk.change{$0.sounds.toggle()}}
        Kicker("Data portability");Text("Backups include client and payment details. Save the file somewhere private.")
        Control("Export JSON backup"){do{backup=BackupFile(try desk.book.data());exporting=true}catch{desk.error=error.localizedDescription}}.disabled(desk.blocked)
        Control("Restore JSON backup"){importing=true}
    }
}
