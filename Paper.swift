// GPT-6 | 400 x 300 layout for a black, white and red GL340.
import AppKit
import CoreImage
import Foundation
struct Story: Decodable { let title: String }
struct Edition: Decodable { let date, day, link: String; let stories: [Story]; let large: Bool?; let heavy: Bool?; let card: String?; let picture: String? }
let args=CommandLine.arguments
func fail(_ s:String) -> Never {FileHandle.standardError.write(Data((s+"\n").utf8));exit(1)}
guard args.count==4 else { fail("需要版面数据、输出文件名和编码器") }
let issue=try JSONDecoder().decode(Edition.self,from: Data(contentsOf:URL(fileURLWithPath:args[1])))
guard issue.stories.count==3 || issue.card != nil || issue.picture != nil else {fail("缺少新闻")}
let red=NSColor(srgbRed:0.82,green:0.02,blue:0.05,alpha:1)
let black=NSColor.black
let white=NSColor.white
let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:400,pixelsHigh:300,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:1600,bitsPerPixel:32)!
let canvas=NSGraphicsContext(bitmapImageRep:rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=canvas
canvas.imageInterpolation = .high
func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:NSColor) {
    color.setFill(); NSRect(x:x,y:300-y-h,width:w,height:h).fill()
}
func qr(_ url:String){
    let code=CIFilter(name:"CIQRCodeGenerator",parameters:["inputMessage":Data(url.utf8),"inputCorrectionLevel":"M"])!.outputImage!
    let m=Int(code.extent.width)
    guard m<=34,let cg=CIContext(options: [.useSoftwareRenderer:true]).createCGImage(code,from:code.extent) else {fail("二维码尺寸异常")}
    let side=2*m
    canvas.cgContext.saveGState()
    canvas.cgContext.interpolationQuality = .none
    canvas.cgContext.draw(cg,in:CGRect(x:356-m,y:300-264-m,width:side,height:side))
    canvas.cgContext.restoreGState()
}
let heavy=issue.heavy ?? true
func text(_ s:String,_ size:Int,_ color:NSColor,_ weight:CGFloat)->NSAttributedString{
    let font=NSFont(name:"PingFangSC-Semibold",size:CGFloat(size)) ?? NSFont.boldSystemFont(ofSize:CGFloat(size))
    return NSAttributedString(string:s,attributes:[.font:font,.foregroundColor:color,
      .strokeColor:color,.strokeWidth: -weight,.kern:0.3])
}
func measure(_ s:String,_ size:Int)->Int {Int(ceil(text(s,size,black,0).size().width))}
func label(_ s:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ size:Int,_ color:NSColor=black,_ center:Bool=false){
    let a=text(s,size,color,heavy ? (size>=24 ? 1.8:1.25) : 0.7)
    let width=Int(ceil(a.size().width))
    guard width<=w else {fail("请缩短文字 "+s.prefix(12))}
    a.draw(at:NSPoint(x:x+(center ? (w-width)/2:0),y:300-y-(h+Int(ceil(a.size().height)))/2))
}
// Preserve words where possible. Never squeeze text below the reading size.
func wrap(_ s:String,_ size:Int,_ w:Int,_ limit:Int)->[String] {
    var rows=[String](),tail=s.trimmingCharacters(in:.whitespaces)
    while !tail.isEmpty && rows.count<limit {
        if measure(tail,size)<=w {rows.append(tail);break}
        let end=rows.count+1==limit
        let suffix=end ? "…":""
        var line=""
        for ch in tail {
            if measure(line+String(ch)+suffix,size)>w {break}
            line.append(ch)
        }
        if !end {
            if let cut=line.lastIndex(where:{" ，。；：、".contains($0)}),line.distance(from:line.startIndex,to:cut)>=line.count/2 {
                line=String(line[...cut])
            } else if tail.count-line.count<=2 {
                line=String(line.prefix((tail.count+1)/2))
            }
        }
        rows.append(line.trimmingCharacters(in:.whitespaces)+suffix)
        tail=String(tail.dropFirst(line.count)).trimmingCharacters(in:.whitespaces)
    }
    return rows
}
box(0,0,400,300,white)
if let card=issue.card {
    box(16,15,48,7,red)
    var rows=[String]()
    for size in stride(from:54,through:28,by:-2) {
        rows=card.components(separatedBy:"\n").flatMap{$0.isEmpty ? [""]:wrap($0,size,368,10)}
        let gap=size+9
        if rows.count*gap<=258 {
            for (i,row) in rows.enumerated() {
                label(row,16,(300-gap*rows.count)/2+i*gap,368,gap,size,i==0 && rows.count>1 ? red:black,true)
            }
            break
        }
        if size==28 {fail("文字太多，请精简内容或减少换行。")}
    }
} else if issue.picture == nil {
    label("INK DESK",12,10,195,43,29,red)
    label("今日 AI 资讯",214,10,177,43,29,black,true)
    box(12,63,376,3,red)
    let large=issue.large == true
    for (i,item) in issue.stories.prefix(large ? 2:3).enumerated(){
        let h=large ? 81:54
        let y=68+i*h
        label("0"+String(i+1),10,y,38,h,25,red,true)
        let s=item.title
        let size=((large ? 30:24)...(large ? 36:30)).reversed().first{measure(s,$0)<=330}
        if let size {label(s,56,y,330,h,size)}
        else {
            let rows=wrap(s,large ? 31:23,330,2)
            for (j,row) in rows.enumerated(){label(row,56,y+(h/2)*j,330,h/2,large ? 31:23)}
        }
    }
    box(12,233,298,2,black)
    label(issue.date+"   "+issue.day,13,239,298,27,21)
    label("AIHOT",13,266,87,29,22,red)
    label("数字生命卡兹克",100,266,210,29,20)
    qr(issue.link)
}
NSGraphicsContext.restoreGraphicsState()
// Map the typography to the three panel inks.
let pix=rep.bitmapData!
for k in stride(from:0,to:480000,by:4) {
    let r=Int(pix[k]), g=Int(pix[k+1]), b=Int(pix[k+2])
    let isRed=r>g+54 && r>b+44 && r>128
    let value:UInt8 = r+g+b > 380 && !isRed ? 255:0
    pix[k]=isRed ? 210:value; pix[k+1]=value; pix[k+2]=value; pix[k+3]=255
}
let file=URL(fileURLWithPath:args[2])
try rep.representation(using:.png,properties:[:])!.write(to:file,options:.atomic)
// Recover the pixels the actual USB sender will transmit. Validate that its QR resolves.
func encode(_ path:URL) throws -> Data {
    let p=Process(),pipe=Pipe()
    p.executableURL=URL(fileURLWithPath:args[3])
    p.arguments=[path.path];p.standardOutput=pipe
    try p.run()
    let bits=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
    guard bits.count==30000,p.terminationStatus==0 else {fail("价签编码失败")}
    return bits
}
let data=try encode(issue.picture.map{URL(fileURLWithPath:$0)} ?? file)
let raw=rep.bitmapData!
for i in 0..<120000 {
    let bit=UInt8(128>>(i%8)),r=data[15000+i/8]&bit==0,w=data[i/8]&bit != 0
    raw[4*i]=r ? 210 : w ? 255 : 0
    raw[4*i+1]=w ? 255 : 0
    raw[4*i+2]=w ? 255 : 0
    raw[4*i+3]=255
}
try rep.representation(using:.png,properties:[:])!.write(to:file,options:.atomic)
guard try encode(file)==data else {fail("三色图未通过编码复核")}
if issue.card==nil && issue.picture==nil {
let detector=CIDetector(ofType:CIDetectorTypeQRCode,context:CIContext(options: [.useSoftwareRenderer:true]),options:[CIDetectorAccuracy:CIDetectorAccuracyHigh])!
let img=CIImage(cgImage:rep.cgImage!).transformed(by:CGAffineTransform(scaleX:4,y:4))
let results=detector.features(in:img).compactMap{($0 as? CIQRCodeFeature)?.messageString}
guard results.contains(issue.link) else {fail("版面二维码校验失败")}
print("二维码通过",issue.link)
}
