// GPT-6. Encode the screen's two pixel planes. Input files are read-only.
import Foundation
import ImageIO
import CoreGraphics
guard CommandLine.arguments.count == 2,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath:CommandLine.arguments[1]) as CFURL,nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source,0,[
        kCGImageSourceThumbnailMaxPixelSize: 1200,
        kCGImageSourceCreateThumbnailFromImageAlways:true,
        kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary)
else { FileHandle.standardError.write(Data("图片读取失败\n".utf8)); exit(1) }
let width=400, height=300, count=width*height
var bytes=[UInt8](repeating:255,count:count*4)
bytes.withUnsafeMutableBytes { pixels in
    let space=CGColorSpace(name:CGColorSpace.sRGB)!
    let context=CGContext(data:pixels.baseAddress,width:width,height:height,bitsPerComponent:8,
        bytesPerRow:width*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    let scale=min(400.0/Double(image.width),300.0/Double(image.height))
    let w=round(Double(image.width)*scale), h=round(Double(image.height)*scale)
    context.interpolationQuality = .high
    context.draw(image,in:CGRect(x:floor((400-w)/2),y:floor((300-h)/2),width:w,height:h))
}
var planes=[UInt8](repeating:0,count:30000)
for p in 0..<count {
    let r=Int(bytes[4*p]), g=Int(bytes[4*p+1]), b=Int(bytes[4*p+2])
    let mask=UInt8(128>>(p%8))
    if r>115 && r>g+54 && r>b+42 {continue}
    planes[15000+p/8] |= mask
    let light=(r*299+g*587+b*114)/1000
    let levels=[0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
    if light>65+levels[((p/width)%4)*4+(p%4)]*8 {planes[p/8] |= mask}
}
FileHandle.standardOutput.write(Data(planes))
