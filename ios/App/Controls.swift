import SwiftUI
struct Kicker:View {let s:String;init(_ s:String){self.s=s};@Environment(\.ink) var ink
    var body:some View{Text(s.uppercased()).font(.system(.caption2,design:.monospaced).weight(.bold)).tracking(1.3).foregroundStyle(ink.quiet)}}
struct TitleText:View{let s:String;init(_ s:String){self.s=s};var body:some View{Text(s).font(.largeTitle.bold()).tracking(-1.3).accessibilityAddTraits(.isHeader)}}
struct Press:ButtonStyle{@Environment(\.accessibilityReduceMotion) var reduced
    func makeBody(configuration:Configuration)->some View{configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.975:1).animation(reduced ? nil:.spring(response:0.26,dampingFraction:0.7),value:configuration.isPressed)}}
struct Control:View{let s:String,primary:Bool,action:()->Void;@Environment(\.ink) var ink;@Environment(\.isEnabled) var enabled
    init(_ s:String,_ primary:Bool=false,action:@escaping()->Void){self.s=s;self.primary=primary;self.action=action}
    var body:some View{Button(action:action){Text(s).fontWeight(.semibold).frame(maxWidth:.infinity,minHeight:48).foregroundStyle(primary ? ink.onAccent:ink.text).background(primary ? ink.accent:ink.surface,in:RoundedRectangle(cornerRadius:9)).overlay{RoundedRectangle(cornerRadius:9).strokeBorder(ink.border)}}.buttonStyle(Press()).opacity(enabled ? 1:0.5)}}
struct Entry:View{
    let s:String;@Binding var value:String;@Environment(\.ink) var ink
    init(_ title:String,_ text:Binding<String>){s=title;_value=text}
    var body:some View{VStack(alignment:.leading,spacing:4){Kicker(s);TextField(s,text:$value).padding(12).background(ink.surface,in:RoundedRectangle(cornerRadius:8)).overlay{RoundedRectangle(cornerRadius:8).strokeBorder(ink.border)}}}
}
struct Pad:View{
    let label:String,limit:Int;@Binding var n:Int;@State private var open=false;@State private var raw="";@Environment(\.ink) var ink
    init(_ s:String,_ value:Binding<Int>,_ limit:Int){label=s;_n=value;self.limit=limit}
    var body:some View{Control(label+"   "+fixed(n)){raw=fixed(n);open=true}.sheet(isPresented:$open){
        VStack(alignment:.leading,spacing:10){Kicker(label);Text(raw.isEmpty ? "0":raw).font(.system(.largeTitle,design:.monospaced))
            ForEach(["123","456","789",".0⌫"],id:\.self){row in HStack{ForEach(Array(row),id:\.self){ch in
                Control(String(ch)){if ch=="⌫"{raw=String(raw.dropLast())}else if ch=="."{if !raw.contains("."){raw=(raw.isEmpty ? "0":raw)+"."}}else if raw.count<12{raw.append(ch)}}}}}
            HStack{Control("Clear"){raw=""};Control("Apply",true){if let x=cents(raw),x<=limit{n=x;open=false}}.disabled(cents(raw).map{$0>limit} ?? true)}
        }.padding(20).presentationDetents([.height(426)]).frame(maxWidth:.infinity,maxHeight:.infinity).background(ink.paper).foregroundStyle(ink.text)
    }}
}
struct Recorder:View{
    @ObservedObject var capture:Capture;let start:()->Void,stop:()->Void
    @Environment(\.ink) var ink;@State private var held=false;@State private var bars=[CGFloat](repeating:0.035,count:32)
    let timer=Timer.publish(every:1/60,on:.main,in:.common).autoconnect()
    var body:some View{VStack{
        Canvas{ctx,size in for (i,h) in bars.enumerated(){let x=(CGFloat(i)+0.5)*size.width/32,half=max(1.5,h*size.height*0.47);var p=Path();p.move(to:.init(x:x,y:size.height/2-half));p.addLine(to:.init(x:x,y:size.height/2+half));ctx.stroke(p,with:.color(ink.onAccent),style:StrokeStyle(lineWidth:3,lineCap:.round))}}.frame(height:44)
        Text(capture.active ? "Listening · release to finish":capture.finishing ? "Finishing transcript…":"Hold to record").font(.headline)
    }.frame(maxWidth:.infinity).padding(18).foregroundStyle(ink.onAccent).background(ink.accent,in:RoundedRectangle(cornerRadius:14))
    .contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged{_ in if !held{held=true;start()}}.onEnded{_ in held=false;stop()})
    .onReceive(timer){_ in if capture.active{bars.removeFirst();bars.append(max(0.035,capture.level))}}
    .onChange(of:capture.active){_,v in if !v{bars=Array(repeating:0.035,count:32)}}
    .accessibilityElement(children:.ignore).accessibilityLabel(capture.active ? "Stop recording":"Start recording").accessibilityAddTraits(.isButton).accessibilityAction{if capture.active{stop()}else{start()}}}
}
struct ReviewEditor:View{
    @Binding var b:Bill;let book:Book,append:()->Void,submit:(Bool)->Void
    var body:some View{VStack(alignment:.leading,spacing:14){
        Kicker("02   /   REVIEW   ·   "+b.number);TitleText("Invoice draft")
        Entry("Client name",$b.client)
        if b.client.isEmpty{ForEach(Array(book.clients.prefix(3)),id:\.self){s in Button(s){b.client=s}}}
        Entry("Due date (YYYY-MM-DD)",$b.due);Kicker("Items   /   "+b.issuer.currency);if b.lines.contains(where:{$0.unitCents == 0}){Text("An item has a zero rate. Check the amounts before sharing.").font(.footnote)}
        ForEach(b.lines.indices,id:\.self){i in
            if b.lines.indices.contains(i){Divider();Entry("Item \(i+1)",$b.lines[i].label)
                HStack{Pad("Qty",$b.lines[i].qty100,1000000);Pad("Rate",$b.lines[i].unitCents,100000000)}
                if b.lines.count>1{Button("Remove item \(i+1)"){b.lines.remove(at:i)}}}
        }
        if b.lines.count<100{Control("Add line"){b.lines.append(Line())};Control("Add by voice",action:append)}
        Pad("Tax %",$b.taxBps,10000);ForEach(Array(book.taxPresets.filter{$0 != b.taxBps}.prefix(3)),id:\.self){n in Button("Use \(fixed(n))% preset"){b.taxBps=n}}
        Text("Subtotal \(fixed(b.subtotal))     Tax \(fixed(b.tax))").monospacedDigit()
        TitleText(b.issuer.currency+" "+fixed(b.total));Control(b.paid ? "Status · Paid":"Status · Unpaid"){b.paid.toggle()}
        Control("Save invoice",true){submit(false)};Control("Save & share PDF"){submit(true)}
    }}
}
struct ProfileEditor:View{
    @Binding var p:Profile;let save:()->Void
    var body:some View{VStack(alignment:.leading,spacing:14){
        Kicker("SETTINGS   /   ISSUER");TitleText("Business card")
        Entry("Business name",$p.business);Entry("Trade title",$p.trade);Entry("Email or phone",$p.contact)
        Entry("Business mark (up to 8 characters)",$p.mark);Entry("Payment instructions",$p.payment)
        Picker("Currency",selection:$p.currency){ForEach(currencies,id:\.self){Text($0).tag($0)}}.pickerStyle(.menu)
        Pad("Default tax %",$p.taxBps,10000);Control("Save profile",true,action:save)
    }}
}
