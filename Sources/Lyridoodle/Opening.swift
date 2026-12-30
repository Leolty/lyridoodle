import AppKit
import CoreText

/// A short, two-line credit occupies the lead-in only. The artist sits on
/// the future lyric baseline. The dog puts the first spot of ink beside it.
@MainActor final class Opening {
  let layer = CALayer()
  private let title = CALayer(), byline = CALayer(), dab = CAShapeLayer()
  private let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

  init(track: Recording, style: Style, room: Double, scale: Int) {
    let heading = Style(family:"Column",size:min(23,max(20,style.size))).font
    let author = Style(family:"Verse",size:15).font
    func render(_ name:String,_ font:NSFont,into part:CALayer,limit:Double,weight:Double) {
      func shape(_ text:String) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[
          .font:font, kCTForegroundColorFromContextAttributeName as NSAttributedString.Key:true]))
      }
      let original = shape(name)
      let line = CTLineCreateTruncatedLine(original,limit,.end,shape("…")) ?? original
      let w = ceil(min(limit,CTLineGetTypographicBounds(line,nil,nil,nil)))+16
      let h = ceil(font.ascender)+16
      let ctx = CGContext(data:nil,width:Int(w)*scale,height:Int(h)*scale,bitsPerComponent:8,
        bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
      ctx.scaleBy(x:Double(scale),y:Double(scale))
      let point = CGPoint(x:8,y:10)
      ctx.setLineJoin(.round)
      ctx.setLineWidth(weight*2)
      ctx.setStrokeColor(style.edge.withAlphaComponent(0.93).cgColor)
      ctx.setShadow(offset:CGSize(width:0,height:-1),blur:2.8,color:CGColor(gray:0,alpha:0.54))
      ctx.textPosition=point
      ctx.setTextDrawingMode(.stroke)
      CTLineDraw(line,ctx)
      ctx.setShadow(offset:.zero,blur:0,color:nil)
      ctx.setFillColor(Style.color(style.paper).cgColor)
      ctx.textPosition=point
      ctx.setTextDrawingMode(.fill)
      CTLineDraw(line,ctx)
      part.contentsScale=Double(scale)
      part.anchorPoint = .zero
      part.bounds.size=CGSize(width:w,height:h)
      part.contents=ctx.makeImage()
      layer.addSublayer(part)
    }
    render(track.title,heading,into:title,limit:room,weight:0.95)
    render(track.artist,author,into:byline,limit:room-16,weight:0.8)
    layer.isHidden = true
    layer.anchorPoint = .zero
    layer.bounds.size = CGSize(width:room+16,height:70)
    let mark = CGMutablePath()
    mark.move(to:CGPoint(x:-2.7,y:-1.8))
    mark.addCurve(to:CGPoint(x:4.1,y:3.4),control1:CGPoint(x:-5.4,y:2.4),control2:CGPoint(x:0,y:2.8))
    mark.addCurve(to:CGPoint(x:-2.7,y:-1.8),control1:CGPoint(x:3.3,y:-1.6),control2:CGPoint(x:-0.2,y:-4.2))
    dab.path=mark
    dab.fillColor=Style.color(style.ink).cgColor
    dab.shadowColor=style.edge.cgColor
    dab.shadowOpacity=0.85
    dab.shadowOffset=CGSize(width:0,height:-0.5)
    dab.shadowRadius=0.9
    dab.contentsScale=Double(scale)
    layer.addSublayer(dab)
  }

  static func opacity(_ time:Double,first:Double) -> Double {
    guard first >= 1.6 else {return 0}
    let out = min(3.75,first-0.68)
    return ease((time-0.08)/0.25)*(1-ease((time-out+0.32)/0.32))
  }
  // Use the same score while looking up lyrics and after the result arrives.
  // An early vocal entrance always wins, including a song with no intro.
  func greeting(at time:Double, first:Double) -> (dog:Pose,fox:Pose) {
    let tempo = min(1,max(0.38,(first-0.68)/2.1))
    let t = time/tempo
    let arrival = reduced ? 1 : ease(t/0.68)
    let tap = reduced ? 0 : ease((t-0.37)/0.27)*(1-ease((t-0.76)/0.39))
    let x = mix(-38,Score.inset-Pose.nib(.pencil)+3,arrival)
    var dog = Pose(artist:.pencil,center:x,clock:time,travel:x,writing:tap,
       stride:sin(.pi*arrival),opacity:ease(t/0.24))
    dog.attention = sin(.pi*unit((t-0.75)/1.1))
    dog.paw = dog.attention*0.72
    dog.glance = ease((t-1.15)/0.38)*(1-ease((t-2.15)/0.55))
    dog.squint = sin(.pi*unit((t-1.04)/0.19))
    let approach = reduced ? 1 : ease((t-0.4)/0.73)
    let end = mix(-39,26,approach)
    var fox = Pose(artist:.brush,center:end,clock:time,travel:end,writing:0,
      stride:sin(.pi*approach),size:0.87,opacity:0.8*ease((t-0.39)/0.28))
    fox.glance = 0.75*sin(.pi*unit((t-1.54)/1.09))
    fox.squint = sin(.pi*unit((t-2.48)/0.31))
    return (dog,fox)
  }

  @discardableResult
  func present(_ time:Double,first:Double,floor:Double) -> Bool {
    let alpha = Self.opacity(time,first:first)
    layer.isHidden = alpha <= 0
    guard alpha > 0 else {return false}
    let t = time/min(1,max(0.38,(first-0.68)/2.1))
    layer.opacity = Float(alpha)
    layer.position = CGPoint(x:Score.inset-8,y:floor+30)
    title.position = CGPoint(x:0,y:21-(reduced ? 0:4*(1-ease(t/0.48))))
    let appear = reduced ? 1 : ease((t-0.63)/0.31)
    byline.opacity=Float(appear)
    byline.position=CGPoint(x:14-4*(1-appear),y:0)
    dab.position=CGPoint(x:11,y:13)
    let press = reduced ? 1 : ease((t-0.56)/0.15) + 0.27*sin(.pi*unit((t-0.71)/0.24))
    dab.setAffineTransform(CGAffineTransform(scaleX:press,y:press))
    return true
  }
}
