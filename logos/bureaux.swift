import AppKit
import SwiftUI
extension Color { init(_ h: UInt32) { self.init(.sRGB, red: Double(h>>16&255)/255, green: Double(h>>8&255)/255, blue: Double(h&255)/255) } }
func deg(_ a: UInt32,_ b: UInt32) -> LinearGradient { LinearGradient(colors:[Color(a),Color(b)],startPoint:.top,endPoint:.bottom) }
/// Fond commun : grille d'Apple, 824 sur 1024.
struct Fond<C: View>: View { let haut: UInt32, bas: UInt32; @ViewBuilder let c: C
  var body: some View { let f = RoundedRectangle(cornerRadius:186,style:.continuous)
    ZStack { f.fill(deg(haut,bas)); c }.frame(width:824,height:824).clipShape(f)
      .overlay(f.inset(by:1.5).stroke(LinearGradient(colors:[.white.opacity(0.5),.white.opacity(0.06),.white.opacity(0.18)],startPoint:.top,endPoint:.bottom),lineWidth:3))
      .compositingGroup().shadow(color:.black.opacity(0.32),radius:16,y:10).frame(width:1024,height:1024) } }
/// Matière de verre : claire en haut, avec un liseré.
struct Verre<F: InsettableShape>: View { let f: F; var force = 1.0
  var body: some View { f.fill(LinearGradient(colors:[.white.opacity(0.34*force),.white.opacity(0.16*force)],startPoint:.top,endPoint:.bottom))
    .overlay(f.strokeBorder(LinearGradient(colors:[.white.opacity(0.75*force),.white.opacity(0.12*force),.white.opacity(0.35*force)],startPoint:.top,endPoint:.bottom),lineWidth:5))
    .shadow(color:.black.opacity(0.28),radius:24,y:16) } }
struct Disque: View { let a: UInt32, b: UInt32, d: CGFloat; var body: some View { Circle().fill(deg(a,b)).frame(width:d,height:d).shadow(color:.black.opacity(0.22),radius:12,y:8) } }
let bleu:(UInt32,UInt32)=(0x4FB0FF,0x0A7BFF), rouge:(UInt32,UInt32)=(0xFF7A70,0xFF3B30), jaune:(UInt32,UInt32)=(0xFFE04A,0xFFC400), indigo:(UInt32,UInt32)=(0x8E8BFF,0x5B55F0)
// 1. La barre : une app, une mesure, un widget
struct Logo1: View { var body: some View { Fond(haut:0x3A3D46,bas:0x15161A) {
  ZStack { Verre(f:Capsule(),force:1.1).frame(width:704,height:268)
    HStack(spacing:42){ RoundedRectangle(cornerRadius:46,style:.continuous).fill(deg(0x5CC0FF,0x0A7BFF)).frame(width:164,height:164).shadow(color:.black.opacity(0.22),radius:12,y:8)
      ZStack { Circle().stroke(Color(0x30D158).opacity(0.28),lineWidth:36); Circle().trim(from:0,to:0.7).stroke(deg(0x6BEB8B,0x30D158),style:StrokeStyle(lineWidth:36,lineCap:.round)).rotationEffect(.degrees(-90)) }.frame(width:130,height:130).padding(17)
      Disque(a:0xFFB35C,b:0xFF8A1E,d:164) } } } } }
// 2. L'anneau de mesure posé sur la barre
struct Logo2: View { var body: some View { Fond(haut:0x34364A,bas:0x12131C) {
  ZStack { Circle().stroke(Color(indigo.0).opacity(0.24),lineWidth:78).frame(width:352,height:352).offset(y:-70)
    Circle().trim(from:0,to:0.7).stroke(AngularGradient(colors:[Color(0x57C2FF),Color(0x6E7BFF),Color(0x8E6BFF)],center:.center,startAngle:.degrees(0),endAngle:.degrees(252)),style:StrokeStyle(lineWidth:78,lineCap:.round)).rotationEffect(.degrees(-90)).frame(width:352,height:352).offset(y:-70)
    Verre(f:Capsule(),force:1.5).frame(width:560,height:92).offset(y:236) } } } }
// 3. Le bureau : un fond d'écran et la barre qui flotte en bas
nonisolated struct Colline: Shape { let h: CGFloat, p: CGFloat; func path(in r: CGRect) -> Path { var q=Path(); q.move(to:CGPoint(x:0,y:r.height*h))
  q.addCurve(to:CGPoint(x:r.width,y:r.height*(h-p)),control1:CGPoint(x:r.width*0.35,y:r.height*(h-p*1.9)),control2:CGPoint(x:r.width*0.6,y:r.height*(h+p*1.2)))
  q.addLine(to:CGPoint(x:r.width,y:r.height)); q.addLine(to:CGPoint(x:0,y:r.height)); q.closeSubpath(); return q } }
struct Logo3: View { var body: some View { Fond(haut:0x7FD6FF,bas:0x2F8BFF) {
  ZStack { Colline(h:0.5,p:0.16).fill(deg(0x4AA2FF,0x2A62F0)); Colline(h:0.68,p:-0.14).fill(deg(0x5B62F5,0x3A2FC4))
    ZStack { Verre(f:Capsule(),force:1.7).frame(width:640,height:196)
      HStack(spacing:44){ ForEach(0..<3){ _ in Circle().fill(.white).frame(width:104,height:104) } } }.offset(y:210) } } } }
// 4. Le L, fait de deux capsules, et sa pastille
struct Logo4: View { var body: some View { Fond(haut:0x3A3D46,bas:0x15161A) {
  ZStack { UnevenL().fill(deg(0xFFFFFF,0xD5D9E3)).shadow(color:.black.opacity(0.3),radius:20,y:12)
    Disque(a:0xFFB35C,b:0xFF8A1E,d:212).offset(x:98,y:-38) } } } }
nonisolated struct UnevenL: Shape { func path(in r: CGRect) -> Path { let e:CGFloat=134, x=r.midX-232, y=r.midY-262
  return Path(roundedRect:CGRect(x:x,y:y,width:e,height:524),cornerRadius:e/2,style:.circular).union(Path(roundedRect:CGRect(x:x,y:y+524-e,width:464,height:e),cornerRadius:e/2,style:.circular)) } }
@MainActor func png(_ v: some View,_ p: String,_ e: CGFloat = 1){ let r = ImageRenderer(content:v); r.scale=e; r.allowedDynamicRange = .standard
  var sortie: CGImage?
  r.render { t, dessiner in
    let c=CGContext(data:nil,width:Int(t.width*e),height:Int(t.height*e),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:e,y:e); dessiner(c); sortie=c.makeImage() }
  try! NSBitmapImageRep(cgImage:sortie!).representation(using:.png,properties:[:])!.write(to:URL(filePath:p)) }
/// Le fond d'écran, et la barre de verre dépoli qui le floute, avec trois points.
struct Bureau<F: View>: View { let haut: UInt32, bas: UInt32; var points: (UInt32,UInt32) = (0xFFFFFF,0xF1F5FF); var voile = 0.24; @ViewBuilder let fond: F
  var plein: some View { ZStack { Rectangle().fill(deg(haut,bas)); fond }.frame(width:824,height:824) }
  var body: some View { Fond(haut:haut,bas:bas) { ZStack { fond
    let forme = Capsule()
    ZStack { forme.fill(Color(0x0A1E5A).opacity(0.16)).frame(width:600,height:176).blur(radius:22).offset(y:16)
      plein.offset(y:-206).frame(width:616,height:184).clipShape(forme)
      plein.blur(radius:34).offset(y:-206).frame(width:616,height:184).clipShape(forme)
      forme.fill(LinearGradient(colors:[.white.opacity(voile+0.12),.white.opacity(voile)],startPoint:.top,endPoint:.bottom))
      forme.strokeBorder(LinearGradient(colors:[.white.opacity(0.85),.white.opacity(0.2),.white.opacity(0.45)],startPoint:.top,endPoint:.bottom),lineWidth:4)
      HStack(spacing:50){ ForEach(0..<3){ _ in Circle().fill(deg(points.0,points.1)).frame(width:96,height:96) } } }
      .frame(width:616,height:184).offset(y:206) } } } }
// 1. Vagues : la 3, avec des bleus plus proches et des courbes plus calmes
struct V1: View { var body: some View { Bureau(haut:0x86D3FF,bas:0x4AA3FF) {
  Colline(h:0.5,p:0.1).fill(deg(0x4E9FFF,0x2F74F5)); Colline(h:0.68,p:-0.09).fill(deg(0x3B78F2,0x2A4FD6)) } } }
// 2. Horizon : une seule ligne courbe, comme le bord d'une planète
struct V2: View { var body: some View { Bureau(haut:0x1B2F6B,bas:0x4F8DF5) {
  Circle().fill(deg(0x3D7DF0,0x1A2F86)).overlay(Circle().stroke(LinearGradient(colors:[.white.opacity(0.75),.clear],startPoint:.top,endPoint:.center),lineWidth:5)).frame(width:1500,height:1500).offset(y:750) } } }
// 3. Crépuscule : la même vague, du bleu au violet
struct V3: View { var body: some View { Bureau(haut:0xA9B8FF,bas:0x8A86F7) {
  Colline(h:0.5,p:0.1).fill(deg(0x8580F5,0x5F57E3)); Colline(h:0.68,p:-0.09).fill(deg(0x6259E0,0x4338B8)) } } }
// 4. Clair : fond presque blanc, vagues bleu pâle, points bleus
struct V4: View { var body: some View { Bureau(haut:0xFFFFFF,bas:0xEAF2FF,points:(0x4FA8FF,0x1F7BFF),voile:0.5) {
  Colline(h:0.5,p:0.1).fill(deg(0xD3E6FF,0xB4D3FF)); Colline(h:0.68,p:-0.09).fill(deg(0xAFD0FF,0x86B6FF)) } } }
let logos:[(String,AnyView)] = [("1. Vagues",AnyView(V1())),("2. Horizon",AnyView(V2())),("3. Crépuscule",AnyView(V3())),("4. Clair",AnyView(V4()))]
for (i,l) in logos.enumerated() { png(l.1,"bureau-\(i+1).png") }
func img(_ i:Int)->NSImage { NSImage(contentsOfFile:"bureau-\(i).png")! }
func app(_ p:String)->NSImage { let i=NSWorkspace.shared.icon(forFile:p); i.size=NSSize(width:512,height:512); return i }
struct Rangee: View { let sombre: Bool; let t: CGFloat; var body: some View { HStack(spacing:t*0.22) {
  Image(nsImage:app("/System/Library/CoreServices/Finder.app")).resizable().frame(width:t,height:t)
  ForEach(1..<5){ Image(nsImage:img($0)).resizable().interpolation(.high).frame(width:t,height:t) }
  Image(nsImage:app("/System/Applications/Calendar.app")).resizable().frame(width:t,height:t) }
  .padding(.horizontal,t*0.35).padding(.vertical,t*0.18).background(sombre ? Color(white:0.2) : Color(white:0.97),in:RoundedRectangle(cornerRadius:t*0.42,style:.continuous)) } }
struct Planche: View { var body: some View { VStack(spacing:34) {
  HStack(spacing:30) { ForEach(1..<5){ i in VStack(spacing:8){ Image(nsImage:img(i)).resizable().interpolation(.high).frame(width:264,height:264); Text(logos[i-1].0).font(.system(size:21,weight:.semibold)).foregroundStyle(.white) } } }
  HStack(spacing:40){ Rangee(sombre:true,t:56); Rangee(sombre:false,t:56) }
  HStack(spacing:40){ Rangee(sombre:true,t:28); Rangee(sombre:false,t:28) } }
  .padding(36).background(deg(0x23262F,0x101216)) } }
png(Planche(),"planche-bureau.png",1.6)
