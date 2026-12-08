import SwiftUI
struct Ink {
    let paper,surface,text,quiet,accent,onAccent,border:Color
    init(_ theme:String) {
        let a:[Int]
        switch theme {
        case themes[1]: a=[0x17201f,0x222d2b,0xf3f0e6,0xb7c4bb,0xf5bc60,0x17201f,0x495550]
        case themes[2]: a=[0x102640,0x193450,0xf6f5eb,0xb4cce2,0x9dd3f5,0x112a42,0x3d5973]
        case themes[3]: a=[0xffffff,0xffffff,0x090b09,0x393e37,0xffce35,0x090b09,0x696e67]
        default: a=[0xf5f2e9,0xfffcf4,0x22302d,0x56615a,0xf1b344,0x22302d,0xcfcbbf]
        }
        let c=a.map{Color(red:Double(($0>>16)&255)/255,green:Double(($0>>8)&255)/255,blue:Double($0&255)/255)}
        (paper,surface,text,quiet,accent,onAccent,border)=(c[0],c[1],c[2],c[3],c[4],c[5],c[6])
    }
}
private struct InkKey:EnvironmentKey {static let defaultValue=Ink(themes[0])}
extension EnvironmentValues { var ink:Ink {get{self[InkKey.self]}set{self[InkKey.self]=newValue}} }
struct Mark:View {
    var size:CGFloat=34
    @Environment(\.ink) var ink
    var body:some View {Canvas{ctx,s in
        for (i,h) in [0.18,0.42,0.65,0.34,0.18].enumerated(){
            let x=s.width*(0.25+CGFloat(i)*0.125),k=CGFloat(h)
            var p=Path();p.move(to:CGPoint(x:x,y:s.height*(0.5-k/2)));p.addLine(to:CGPoint(x:x,y:s.height*(0.5+k/2)))
            ctx.stroke(p,with:.color(ink.onAccent),style:StrokeStyle(lineWidth:s.width*0.065,lineCap:.round))
        }
    }.frame(width:size,height:size).background(ink.accent,in:RoundedRectangle(cornerRadius:8)).accessibilityHidden(true)}
}
