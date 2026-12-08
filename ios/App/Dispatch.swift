import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AVKit

struct ShareFile:Identifiable {let id=UUID(), url:URL}
struct ShareSheet:UIViewControllerRepresentable {
    let file:URL
    func makeUIViewController(context:Context)->UIActivityViewController{UIActivityViewController(activityItems:[file],applicationActivities:nil)}
    func updateUIViewController(_ view:UIActivityViewController,context:Context){}
}
struct BackupFile:FileDocument {
    static var readableContentTypes:[UTType]{[.json]}
    var data:Data
    init(_ data:Data){self.data=data}
    init(configuration:ReadConfiguration)throws{guard let d=configuration.file.regularFileContents else{throw Fault.archive};data=d}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:data)}
}
enum PDF {
    static func render(_ b:Bill)throws -> URL {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(b.number+".pdf")
        let page=CGRect(x:0,y:0,width:595,height:842)
        try UIGraphicsPDFRenderer(bounds:page).writePDF(to:file){ctx in
            var y:CGFloat=50,number=0
            let ink=UIColor(red:0.13,green:0.18,blue:0.16,alpha:1)
            func draw(_ s:String,_ x:CGFloat,_ pos:CGFloat,_ size:CGFloat=12,bold:Bool=false,mono:Bool=false){
                let font=mono ? UIFont.monospacedSystemFont(ofSize:size,weight:.regular) : UIFont.systemFont(ofSize:size,weight:bold ? .bold : .regular)
                (s as NSString).draw(at:CGPoint(x:x,y:pos),withAttributes:[.font:font,.foregroundColor:ink])
            }
            func newPage(){ctx.beginPage();number+=1;y=48;draw("InVoice   /   \(b.number)     ·     \(number)",45,803,9,mono:true)}
            func room(_ h:CGFloat){if y+h>778{newPage()}}
            func paragraph(_ s:String,_ size:CGFloat=12,bold:Bool=false){
                let font=UIFont.systemFont(ofSize:size,weight:bold ? .bold : .regular)
                var rest=s[...]
                while !rest.isEmpty {
                    var width:CGFloat=0,i=rest.startIndex,space:String.Index?
                    while i<rest.endIndex{let ch=rest[i];if ch=="\n"{break}
                        let w=(String(ch) as NSString).size(withAttributes:[.font:font]).width
                        if width+w>492{if let space{i=space};break};width+=w;if ch==" "{space=i};i=rest.index(after:i)}
                    if i==rest.startIndex && rest[i] != "\n" {i=rest.index(after:i)}
                    room(size+8);draw(String(rest[..<i]),45,y,size,bold:bold);y+=size+8
                    rest=rest[i...];while rest.first==" " || rest.first=="\n"{rest=rest.dropFirst()}
                }
            }
            func amount(_ val:Int){let str=fixed(val);let w=(str as NSString).size(withAttributes:[.font:UIFont.monospacedSystemFont(ofSize:12,weight:.regular)]).width;draw(str,550-w,y,12,mono:true)}
            newPage();paragraph(b.issuer.mark+"    /    "+(b.issuer.business.isEmpty ? "InVoice" : b.issuer.business),18,bold:true);paragraph(b.issuer.trade);paragraph(b.issuer.contact)
            y+=16;paragraph("INVOICE",32,bold:true);paragraph(b.number);paragraph("Issued \(b.issued)     /     Due \(b.due)");y+=14;paragraph("BILL TO",10);paragraph(b.client,18,bold:true);y+=16
            for item in b.lines {room(55);paragraph(item.label,14,bold:true);room(26);draw(fixed(item.qty100)+" × "+fixed(item.unitCents),45,y,12,mono:true);amount(item.total);y+=25;ctx.cgContext.setStrokeColor(UIColor.lightGray.cgColor);ctx.cgContext.stroke(CGRect(x:45,y:y-5,width:505,height:0.4))}
            room(100);y+=10
            for (label,val) in [("Subtotal",b.subtotal),("Tax (\(fixed(b.taxBps))%)",b.tax),("Total · "+b.issuer.currency,b.total)]{draw(label,45,y,14,bold:true);amount(val);y+=24}
            if !b.issuer.payment.isEmpty {room(60);y+=15;paragraph("PAYMENT INSTRUCTIONS",11,bold:true);paragraph(b.issuer.payment)}
        };return file
    }
}
struct GuideView:View {
    @State var index=0
    var body:some View{VStack(alignment:.leading,spacing:14){
        Kicker("FIELD GUIDE   /   0\(index+1)");TitleText(["Capture a job","Check the draft","Send the invoice"][index])
        Clip(name:["capture","review","dispatch"][index]).id(index).aspectRatio(16/9,contentMode:.fit)
        Text(["Hold to dictate the client, work, prices and payment terms.","Check every line and adjust your rates before saving.","Share a local PDF using an app you choose."][index])
        Control(index==2 ? "Replay guide":"Next step"){index=(index+1)%3}
    }}
}
struct Clip:UIViewRepresentable {
    let name:String
    class PlayerView:UIView {
        override class var layerClass:AnyClass{AVPlayerLayer.self}
        var player:AVQueuePlayer?,looper:AVPlayerLooper?
        func setup(_ url:URL){let p=AVQueuePlayer();player=p;looper=AVPlayerLooper(player:p,templateItem:AVPlayerItem(url:url));(layer as? AVPlayerLayer)?.player=p;p.isMuted=true;p.play()
            addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(toggle)));isAccessibilityElement=true;accessibilityTraits = .button;accessibilityLabel="Field guide video. Tap to pause or play."}
        @objc func toggle(){if player?.rate==0{player?.play()}else{player?.pause()}}
        override func accessibilityActivate()->Bool{toggle();return true}
    }
    func makeUIView(context:Context)->PlayerView{let v=PlayerView();if let u=Bundle.main.url(forResource:name,withExtension:"mp4"){v.setup(u)};return v}
    func updateUIView(_ v:PlayerView,context:Context){}
    static func dismantleUIView(_ v:PlayerView,coordinator:()){v.player?.pause();v.looper=nil;v.player=nil}
}
