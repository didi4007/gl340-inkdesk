import AppKit
let folder=URL(fileURLWithPath:"InkDesk.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let red=NSColor(srgbRed:0.82,green:0.08,blue:0.11,alpha:1)
for n in [16,32,128,256,512] {
    for scale in [1,2] {
        let p=n*scale
        let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:p,pixelsHigh:p,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:img)!
        NSGraphicsContext.current!.cgContext.scaleBy(x:CGFloat(p)/1024,y:CGFloat(p)/1024)
        func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ r:CGFloat,_ c:NSColor){
            c.setFill()
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
        }
        box(60,60,904,904,206,red)
        box(206,236,646,502,69,.init(white:0.14,alpha:1))
        box(171,279,646,502,69,.white)
        box(244,618,242,80,22,red)
        box(247,491,489,46,20,.black)
        box(247,384,370,46,20,.black)
        NSGraphicsContext.restoreGraphicsState()
        try img.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent("icon_\(n)x\(n)"+(scale==1 ? "":"@2x")+".png"))
    }
}
