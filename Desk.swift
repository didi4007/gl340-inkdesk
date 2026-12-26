// GPT-6 · Mac ink desk
import SwiftUI
import UniformTypeIdentifiers

let root=Bundle.main.resourceURL!
let kit=root
let python=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/GL340-InkDesk/v1/bin/python")
let accent=Color(red:0.81,green:0.14,blue:0.14)
func dayStamp()->String {
    let d=DateFormatter()
    d.locale=Locale(identifier:"en_US_POSIX")
    d.timeZone=TimeZone(secondsFromGMT:28800)
    d.dateFormat="yyyy.MM.dd"
    return d.string(from:Date())
}
struct Item:Codable,Equatable {var title:String}
struct Sheet:Codable,Equatable {
    var date="",day="",link=""
    var stories=[Item]()
    var heavy=true,large=false
    var card:String?,picture:String?
    enum CodingKeys:String,CodingKey {case date,day,link,stories,heavy,large,card,picture}
    init() {}
    init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        date=try c.decode(String.self,forKey:.date)
        day=try c.decode(String.self,forKey:.day)
        link=try c.decode(String.self,forKey:.link)
        stories=try c.decode([Item].self,forKey:.stories)
        if stories.count != 3 || link != "https://aihot.news/daily/"+date.replacingOccurrences(of:".",with:"-") {throw DeskError("日报格式不匹配，请重新获取。")}
    }
}
struct DeskError:LocalizedError {
    var message:String
    init(_ s:String){message=s}
    var errorDescription:String? {message}
}
enum Kind:String,CaseIterable {case news="AI 日报",photo="图片",note="文字"}
func run(_ exe:URL,_ arguments:[String],dir:URL=root,stage:((String)->Void)?=nil)throws->Data{
    let p=Process(), pipe=Pipe()
    p.executableURL=exe
    p.arguments=arguments
    p.currentDirectoryURL=dir
    p.standardOutput=pipe
    p.standardError=pipe
    try p.run()
    var log=Data()
    while true {
        let chunk=pipe.fileHandleForReading.availableData
        if chunk.isEmpty {break}
        log.append(chunk)
        if let stage, String(decoding:log.suffix(2048),as:UTF8.self).contains("正在传图") {stage("传图中，等待屏幕刷新…")}
    }
    p.waitUntilExit()
    let msg=String(decoding:log,as:UTF8.self)
    if p.terminationStatus != 0 {
        if msg.contains("图片读取失败"){throw DeskError("图片无法打开，请换用 PNG 或 JPEG。")}
        if msg.contains("文字太多"){throw DeskError("文字太多，请精简内容或减少换行。")}
        if msg.contains("WIRE ") {throw DeskError("刷新未完成 · "+(msg.components(separatedBy:"WIRE ").last?.components(separatedBy:"\n").first ?? ""))}
        if msg.contains("找不到") || msg.contains("没找到") {throw DeskError("未找到指定的 C3，请检查 USB。")}
        if msg.contains("串口被占用"){throw DeskError("串口被占用，请关闭其他传图工具后再试。")}
        if arguments.contains("feed.py"){throw DeskError("未取得今天的日报，请检查网络或稍后重试。")}
        throw DeskError(String(msg.split(separator:"\n").last?.prefix(72) ?? "操作失败，请重试。"))
    }
    return log
}
func temporary<T>(_ action:(URL)throws->T)throws->T{
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
    defer {try? FileManager.default.removeItem(at:dir)}
    return try action(dir)
}
func preview(_ input:Sheet)throws->Data {
    try temporary{ dir in
        let meta=dir.appendingPathComponent("sheet.json"),out=dir.appendingPathComponent("out.png")
        try JSONEncoder().encode(input).write(to:meta)
        _=try run(root.appendingPathComponent("paper"),[meta.path,out.path,kit.appendingPathComponent("encode").path])
        return try Data(contentsOf:out)
    }
}
func transmit(_ bytes:Data,_ deviceID:String,stage:@escaping (String)->Void)throws{
    try temporary{dir in
        let url=dir.appendingPathComponent("screen.png")
        try bytes.write(to:url)
        let log=try run(python,["-E","-s","-B","-u","send.py",url.path,deviceID],dir:kit,stage:stage)
        guard String(decoding:log,as:UTF8.self).components(separatedBy:"\n").contains("WIRE DONE") else {throw DeskError("未收到刷新确认，请检查 USB 和五根线。")}
    }
}
actor Renderer {
    func paint(_ frame:Sheet)throws->Data {
        try Task.checkCancellation()
        return try preview(frame)
    }
}
@MainActor final class Board:ObservableObject {
    @Published var kind=Kind.note
    @Published var sheet=Sheet()
    @Published var note="今日安排\n\n下午三点开会"
    @Published var photo:URL?
    @Published var rendered:Data?
    @Published var ready=false
    @Published var deviceID=""
    var connected:Bool {deviceID.count==64}
    @Published var loading=false
    @Published var rendering=false
    @Published var error=""
    @Published var status=""
    @Published var countdown=0
    @Published var sending=false
    @Published var zoom=false
    var locked:Bool {countdown>0 || sending}
    var current:Bool {kind != .news || sheet.date==dayStamp()}
    var source=Sheet()
    private let renderer=Renderer()
    private var revision=0
    private var checking=false
    private var deferred:Task<Void,Never>?
    private var pending:Task<Void,Never>?
    func start(){
        probe()
        if !FileManager.default.isExecutableFile(atPath:python.path) {
            error="首次使用，请先双击下载包里的 setup.command。"
        } else { refresh() }
    }
    func probe(){
        guard !checking,!locked else{return}
        checking=true
        Task {
            deviceID=await Task.detached{ (try? String(decoding:run(python,["-E","-s","-B","send.py","--probe"],dir:kit),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)) ?? "" }.value
            checking=false
        }
    }
    func fetch(){
        guard !loading,!locked else{return}
        loading=true
        error=""
        status="正在获取今天的 AIHOT 日报…"
        Task{
            defer{loading=false;status=""}
            do{
                let result=try await Task.detached{try run(python,["-E","-s","-B","feed.py"])}.value
                let edition=try JSONDecoder().decode(Sheet.self,from:result)
                guard edition.date==dayStamp() else{throw DeskError("今天的日报尚未发布。")}
                source=edition
                sheet=edition
                refresh()
            }catch{self.error=error.localizedDescription}
        }
    }
    func refresh(){
        guard !locked else{return}
        revision+=1
        let stamp=revision
        deferred?.cancel()
        ready=false
        rendering=false
        error="";status=""
        var frame=sheet
        switch kind {
        case .news:
            guard current,sheet.stories.count==3 else{rendered=nil;return}
            guard !sheet.stories.prefix(sheet.large ? 2:3).contains(where:{$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty})
            else{rendered=nil;error="请填好要展示的标题。";return}
        case .photo:
            guard let photo else {rendered=nil;return}
            frame.picture=photo.path
        case .note:
            guard !note.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{rendered=nil;return}
            frame.card=note
        }
        rendering=true
        let input=frame
        deferred=Task{
            try? await Task.sleep(for:.milliseconds(200))
            guard !Task.isCancelled else{return}
            let result: Result<Data,Error>
            do {result = .success(try await renderer.paint(input))}
            catch {result = .failure(error)}
            guard stamp==revision else{return}
            rendering=false
            switch result{
            case .success(let data):rendered=data;ready=true
            case .failure(let failure):self.error=failure.localizedDescription;rendered=nil
            }
        }
    }
    func choose(){
        let p=NSOpenPanel()
        p.allowedContentTypes=[.image]
        if p.runModal() == .OK, let url=p.url {photo=url;refresh()}
    }
    func export(){
        guard ready, let rendered else{return}
        let p=NSSavePanel()
        p.allowedContentTypes=[.png]
        p.nameFieldStringValue="墨水屏-"+dayStamp()+".png"
        if p.runModal() == .OK,let url=p.url {
            do{try rendered.write(to:url,options:.atomic);status="已保存三色图片"}catch{self.error=error.localizedDescription}
        }
    }
    func send(){
        if countdown>0 {pending?.cancel();countdown=0;status="已取消，屏幕没有变化";return}
        guard ready,connected,!locked,!loading,current,let rendered else{return}
        error="";status=""
        let target=deviceID
        countdown=3
        pending=Task{
            for _ in 1...3 {
                try? await Task.sleep(for:.seconds(1))
                if Task.isCancelled{return}
                countdown-=1
            }
            guard current else {refresh();return}
            sending=true
            status="正在连接 C3，请勿拔线…"
            let result=await Task.detached {
                try transmit(rendered,target){message in Task{@MainActor in if self.sending {self.status=message}}}
            }.result
            sending=false
            switch result{
            case .success:status="已上屏 · 设备已确认刷新"
            case .failure(let e):status="";error=e.localizedDescription
            }
            probe()
        }
    }
}

struct Workspace:View {
    @ObservedObject var b:Board
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.colorScheme) var scheme
    @State private var hovered=false
    @State private var confirmReload=false

    let tick=Timer.publish(every:4,on:.main,in:.common).autoconnect()
    var bg:Color {scheme == .dark ? Color(white:0.13):Color.white}
    var stage:Color {scheme == .dark ? Color(white:0.085):Color(red:0.949,green:0.947,blue:0.937)}
    var motion:Animation? {reduce ? nil:.easeInOut(duration:0.18)}
    var header:some View {
        HStack(spacing:12) {
            Image(systemName:"rectangle.on.rectangle.angled").font(.system(size:19,weight:.semibold))
                .foregroundStyle(.white).frame(width:38,height:38).background(accent,in:RoundedRectangle(cornerRadius:11))
            Text("墨水屏工作台").font(.system(size:19,weight:.bold))
            Spacer()
            Circle().fill(b.connected ? Color.green:Color.secondary).frame(width:8,height:8)
            Text(b.connected ? "检测到 ESP USB":"等待连接 ESP32-C3").font(.system(size:13,weight:.medium))
        }.padding(.horizontal,26).frame(height:67).background(bg)
    }
    var tabs:some View {
        HStack(spacing:3){
            ForEach(Kind.allCases,id:\.self){k in
                Button {b.kind=k} label:{
                    HStack(spacing:6){
                        Image(systemName:k == .news ? "newspaper":k == .photo ? "photo":"textformat")
                        Text(k.rawValue)
                    }.font(.system(size:13,weight:.semibold))
                    .frame(maxWidth:.infinity).frame(height:32)
                    .background(b.kind==k ? bg:.clear,in:RoundedRectangle(cornerRadius:8))
                    .foregroundStyle(b.kind==k ? accent:Color.secondary).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(4).background(Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:11))
    }
    var newsControls:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Text("今日 AIHOT").font(.system(size:17,weight:.bold))
                Spacer()
                Button{if b.sheet.stories != b.source.stories{confirmReload=true}else{b.fetch()}} label:{
                    Label(b.loading ? "获取中":(b.sheet.stories.isEmpty ? "获取日报":"重新获取"),systemImage:"arrow.clockwise")
                }.buttonStyle(.plain).foregroundStyle(accent)
                .confirmationDialog("重新获取将覆盖编辑过的标题。",isPresented:$confirmReload,titleVisibility:.visible){
                    Button("重新获取",role:.destructive){b.fetch()}
                    Button("取消",role:.cancel){}
                }
            }
            if b.sheet.stories.count==3 {
                ForEach(0..<(b.sheet.large ? 2:3),id:\.self){i in
                    HStack(alignment:.firstTextBaseline,spacing:10) {
                        Text("0"+String(i+1)).font(.system(size:13,weight:.bold,design:.monospaced)).foregroundStyle(accent)
                        TextField("编辑标题",text:$b.sheet.stories[i].title,axis:.vertical)
                            .textFieldStyle(.plain).lineLimit(1...3).font(.system(size:15,weight:.medium)).accessibilityLabel("第"+String(i+1)+"条标题")
                    }.padding(13).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(Color.primary.opacity(0.09)))
                }
                HStack {
                    if let url=URL(string:b.sheet.link) {Link(destination:url){Label("查看原报",systemImage:"arrow.up.right.square")}.foregroundStyle(.secondary)}
                    Spacer()
                    Button("还原标题"){b.sheet.stories=b.source.stories}.buttonStyle(.plain).disabled(b.sheet.stories==b.source.stories)
                }.font(.system(size:12))
                Divider().padding(.vertical,2)
                HStack {
                    Text("版式").fontWeight(.medium)
                    Spacer()
                    Picker("版式",selection:$b.sheet.large){
                        Text("三条精选").tag(false)
                        Text("两条大字").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:207)
                }
            } else if !b.loading {
                Text("点「获取日报」向 AIHOT 请求今日内容。请求携带随机读者编号，不上传图片。").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    var editor:some View {
        VStack(alignment:.leading,spacing:23){
            tabs
            switch b.kind{
            case .news:newsControls
            case .photo:
                Text("本地图片").font(.headline)
                Button(action:b.choose) {
                    VStack(spacing:14){
                        Image(systemName:"photo.badge.plus").font(.system(size:36)).foregroundStyle(accent)
                        Text(b.photo==nil ? "选取图片或拖到这里":"更换图片").font(.headline)
                        Text(b.photo?.lastPathComponent ?? "PNG、JPEG、HEIC").lineLimit(2).foregroundStyle(.secondary)
                    }.padding().frame(maxWidth:.infinity).frame(height:184).contentShape(Rectangle())
                    .background(accent.opacity(hovered ? 0.12:0.035),in:RoundedRectangle(cornerRadius:15))
                    .overlay(RoundedRectangle(cornerRadius:15).stroke(accent.opacity(0.55),style:StrokeStyle(lineWidth:1,dash:[5,4])))
                }.buttonStyle(.plain).dropDestination(for:URL.self){urls,_ in
                    guard !b.locked,let file=urls.first,file.isFileURL else{return false}
                    b.photo=file;b.refresh();return true
                }isTargeted:{hovered=$0}
                Text("图片会等比缩放并转成黑、白、红三色。横向 4∶3 图片能铺满屏幕。").foregroundStyle(.secondary).lineSpacing(5).fixedSize(horizontal:false,vertical:true)
            case .note:
                Text("文字卡片").font(.headline)
                TextEditor(text:$b.note).font(.system(size:17)).lineSpacing(6).scrollContentBackground(.hidden).padding(10).frame(height:175)
                    .background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:12))
                Text("自动居中排版。多行卡片的首行会用红色标出。").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if b.kind != .photo {
                HStack{
                    Text("字重").fontWeight(.medium)
                    Spacer()
                    Picker("字重",selection:$b.sheet.heavy){
                        Text("标准").tag(false)
                        Text("加粗").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:207)
                }
            }
            Spacer(minLength:0)
        }.padding(24).frame(width:355).frame(maxHeight:.infinity).background(bg)
        .disabled(b.locked || b.loading)
    }
    var canvas:some View {
        VStack(spacing:8){
            HStack{
                Text("上屏预览").font(.system(size:15,weight:.semibold))
                if b.rendering || b.loading {ProgressView().controlSize(.small)}
                Spacer()
                Text("400 × 300 px").font(.system(size:12,design:.monospaced)).foregroundStyle(.secondary)
                HStack(spacing:3){
                    ForEach([Color.black,Color.white,accent],id:\.self){c in Circle().fill(c).frame(width:12,height:12).overlay(Circle().stroke(.gray.opacity(0.4)))}
                }
            }
            Spacer()
            if let data=b.rendered,let image=NSImage(data:data) {
                Image(nsImage:image).interpolation(.none).resizable().aspectRatio(4/3,contentMode:.fit)
                    .frame(maxWidth:b.zoom ? 800:400).background(Color.white).padding(9)
                    .background(Color(white:0.19),in:RoundedRectangle(cornerRadius:10)).shadow(color:.black.opacity(0.18),radius:10,y:7)
                    .opacity(b.ready ? 1:0.5).accessibilityLabel("黑白红三色预览")
                Button{withAnimation(motion){b.zoom.toggle()}}label:{
                    Label(b.zoom ? "原始尺寸":"放大预览",systemImage:b.zoom ? "minus.magnifyingglass":"plus.magnifyingglass")
                }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.top,14)
            }else{
                Image(systemName:b.kind == .photo ? "photo.on.rectangle":"rectangle.inset.filled").font(.system(size:38)).foregroundStyle(.tertiary)
                Text(b.loading || b.rendering ? "正在准备预览…":"等待内容").foregroundStyle(.secondary)
            }
            Spacer()
        }.padding(26).frame(maxWidth:.infinity,maxHeight:.infinity)
        .background{
            Canvas{ctx,size in
                var path=Path()
                for y in stride(from:12.0,to:size.height,by:18) {
                    for x in stride(from:12.0,to:size.width,by:18){
                        path.addEllipse(in:CGRect(x:x,y:y,width:1.3,height:1.3))
                    }
                }
                ctx.fill(path,with:.color(.gray.opacity(0.25)))
            }.background(stage)
        }
    }
    var message:String{
        if !b.error.isEmpty{return b.error}
        if b.countdown>0{return "即将发送当前预览，可在右侧撤销。"}
        if !b.status.isEmpty{return b.status}
        if !b.connected{return "请只连接一块原生 USB C3，价签不要装电池。"}
        if b.rendering{return "正在转换为三色画面…"}
        return "请核对 C3 和五线，价签不装电池 · 发送时请勿拔线"
    }
    var footer:some View{
        HStack(spacing:17){
            if b.sending{ProgressView().controlSize(.small)}
            else{Image(systemName:!b.error.isEmpty ? "exclamationmark.triangle":b.status.hasPrefix("已上屏") ? "checkmark.circle.fill":"info.circle").foregroundStyle(b.status.hasPrefix("已上屏") ? Color.green:.secondary)}
            Text(message).font(.system(size:13)).foregroundStyle(b.error.isEmpty ? Color.secondary:accent).lineLimit(2)
            Spacer()
            Button(action:b.export){Label("保存图片",systemImage:"square.and.arrow.down")}.controlSize(.large).disabled(!b.ready || b.locked || b.loading)
            Button(action:b.send){
                Label(b.sending ? "发送中…":b.countdown>0 ? "撤销发送 (\(b.countdown))":"发送到墨水屏",systemImage:b.countdown>0 ? "arrow.uturn.backward":"paperplane.fill")
                    .font(.system(size:14,weight:.semibold)).frame(width:137,height:27)
            }.buttonStyle(.borderedProminent).controlSize(.large).tint(accent)
                .disabled(b.sending || (b.countdown==0 && (!b.ready || !b.current || !b.connected || b.loading)))
        }.padding(.horizontal,24).frame(height:78).background(bg)
    }
    var body:some View{
        VStack(spacing:0){
            header;Divider()
            HStack(spacing:0){
                ScrollView(.vertical,showsIndicators:false){editor}.frame(width:355).background(bg)
                Divider()
                canvas
            }
            Divider();footer
        }.frame(minWidth:870,minHeight:637)
        .tint(accent)
        .animation(motion,value:b.kind).animation(motion,value:b.sheet.large)
        .onAppear{b.start()}
        .onChange(of:b.sheet){_,_ in b.refresh()}
        .onChange(of:b.note){_,_ in b.refresh()}
        .onChange(of:b.kind){_,_ in b.refresh()}
        .onReceive(tick){_ in b.probe();if !b.current && b.ready && !b.locked{b.refresh()}}
    }
}
@main
@MainActor final class InkDesk:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let board=Board()
    var window:NSWindow!
    static func main(){
        let app=NSApplication.shared
        let delegate=InkDesk()
        app.setActivationPolicy(.regular)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        let menu=NSMenu(),app=NSMenu(),edit=NSMenu()
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=app
        app.addItem(withTitle:"退出墨水屏工作台",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=edit
        edit.title="编辑"
        for (name,command,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")]{
            edit.addItem(withTitle:name,action:Selector(command),keyEquivalent:key)
        }
        NSApp.mainMenu=menu
        let view=NSHostingView(rootView:Workspace(b:board))
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:978,height:676),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.contentView=view
        window.title="墨水屏工作台"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent=true
        window.delegate=self
        window.contentMinSize=NSSize(width:870,height:637)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func windowShouldClose(_ sender:NSWindow)->Bool { !board.sending }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {board.sending ? .terminateCancel:.terminateNow}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
