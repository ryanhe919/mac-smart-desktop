// 扩展 AppConstants 收口真实桌面实景捕获、壁纸注入、离屏合成与浮层热区判定所需常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 定义桌面背景捕获尺寸、缓存时长、超时预算、窗口过滤白名单与脚本常量。
public extension AppConstants {
    static let desktopBackdropMaxWidthPx: CGFloat = 1440 // 真实桌面整屏捕获与合成输出的最大逻辑宽度像素
    static let desktopBackdropMinDimensionPx: CGFloat = 1 // 桌面几何计算与合成允许的最小正像素边长
    static let desktopBackdropCacheTTLMs: Int64 = 5000 // 纯净桌面背景内存缓存有效期毫秒数
    static let desktopBackdropTimeoutMs: UInt64 = 1200 // 真实桌面背景或实景合成图单步捕获硬超时毫秒数
    static let desktopWallpaperInjectTimeoutMs: UInt64 = 800 // 真实壁纸注入离屏画布并等待图像解码的硬超时毫秒数
    static let desktopWallpaperJPEGQuality: CGFloat = 0.78 // 注入离屏画布用于液态玻璃模糊折射的壁纸 JPEG 压缩质量
    static let desktopWallpaperMaxDecodePx: Int = 2048 // 无屏幕录制权限回退解码壁纸文件的最大边长像素
    static let offscreenDesktopWidgetContextPaddingPx: CGFloat = 48 // 真实桌面合成图中单组件特写四周保留的桌面环境边距像素
    static let appleBundleIdPrefix: String = "com.apple." // 校验系统级进程身份的 Apple 官方包标识前缀
    static let desktopCaptureDockBundleId: String = "com.apple.dock" // 系统程序坞进程包标识
    static let desktopCaptureFinderBundleId: String = "com.apple.finder" // 系统访达桌面图标进程包标识
    static let desktopCaptureWindowServerBundleId: String = "com.apple.WindowServer" // 系统窗口合成服务进程包标识
    static let desktopCaptureControlCenterBundleId: String = "com.apple.controlcenter" // 系统控制中心进程包标识
    static let desktopCaptureSystemUIServerBundleId: String = "com.apple.systemuiserver" // 系统菜单栏扩展服务进程包标识
    static let desktopCaptureDesktopLayerBundleIds: Set<String> = [
        desktopCaptureWindowServerBundleId,
        desktopCaptureDockBundleId,
        desktopCaptureFinderBundleId,
    ] // 允许在桌面壁纸与桌面图标层级保留的 Apple 系统桌面进程白名单
    static let desktopCaptureMenuBarBundleIds: Set<String> = [
        desktopCaptureWindowServerBundleId,
        desktopCaptureControlCenterBundleId,
        desktopCaptureSystemUIServerBundleId,
    ] // 允许在菜单栏与状态栏层级保留的 Apple 系统 UI 进程白名单
    static let desktopCaptureStatusPopoverGuardedBundleIds: Set<String> = [
        desktopCaptureControlCenterBundleId,
        desktopCaptureSystemUIServerBundleId,
    ] // 菜单栏与状态栏层级下需施加高度守卫以排除展开弹出面板的系统 UI 进程集合
    static let desktopCaptureMaxMenuBarWindowHeight: CGFloat = 60 // 允许保留的菜单栏条窗口最大高度点数，排除展开的控制中心或专注模式弹窗
    static let desktopCaptureWallpaperBundleToken: String = "wallpaper" // 识别系统动态壁纸扩展进程的不区分大小写 Bundle ID 片段
    static let desktopWallpaperArgDataURI: String = "dataUri" // 真实壁纸注入异步脚本的参数键名
    static let desktopWallpaperInjectScript: String = """
    return await new Promise(function(resolve){
    if(document.documentElement){
    document.documentElement.dataset.forceMockSurface='true';
    document.documentElement.dataset.renderSurface='mock';
    document.documentElement.dataset.reducedMotion='true';}
    var done=false;
    function finish(ok){if(!done){done=true;resolve(ok);}}
    function applyStyle(){
    var value='url("'+dataUri+'")';
    [document.documentElement,document.body].forEach(function(node){
    if(!node){return;}
    node.style.backgroundImage=value;
    node.style.backgroundSize='100% 100%';
    node.style.backgroundPosition='0 0';
    node.style.backgroundRepeat='no-repeat';
    node.style.backgroundColor='transparent';});
    finish(true);}
    var img=new Image();
    img.onload=function(){
    if(typeof img.decode==='function'){
    img.decode().then(applyStyle,applyStyle);}else{applyStyle();}};
    img.onerror=function(){finish(false);};
    img.src=dataUri;});
    """ // 向离屏画布注入真实壁纸数据链接并等待图像解码落稳的异步脚本
    static let liveWidgetRectScriptPrefix: String = """
    (function(targetId){
    const cards=Array.from(document.querySelectorAll('[data-widget-id]'));
    const el=cards.find(n=>n.getAttribute('data-widget-id')===targetId);
    if(!el){return null;}
    const r=el.getBoundingClientRect();
    return JSON.stringify({x:r.left,y:r.top,width:r.width,height:r.height,\
    viewportWidth:window.innerWidth||0,viewportHeight:window.innerHeight||0});
    })(
    """ // 在线画布查询单组件边界与视口尺寸脚本前缀
    static let liveWidgetRectScriptSuffix: String = ")" // 在线画布查询单组件边界与视口尺寸脚本后缀
    static let liveCaptureOverlayHitRegionIds: Set<String> = [
        "sd-prompt-bar",
        "sd-prompt-status",
        "sd-prompt-error",
        "sd-assistant-thread",
        "sd-assistant-expand",
        "sd-context-menu",
        "sd-context-menu-scrim",
        "sd-history-drawer",
        "sd-history-drawer-scrim",
        "sd-edit-scrim",
        "sd-edit-done",
        "sd-edit-beautify",
        "sd-edit-drawer",
        "sd-edit-bar",
        "sd-hud-bar",
        "sd-mock-preview-bar",
        "sd-style-studio",
        "sd-plugin-inspector",
        "sd-plugin-review",
        "sd-style-undo-toast",
    ] // 触发实景桌面直截避让的明确画布浮层、抽屉、菜单、状态胶囊与输入条热区标识集合
    static let offscreenDOMInspectScript: String = """
    (function(){const issues=[],seen=new Set(),vw=window.innerWidth||1280,vh=window.innerHeight||800;
    function push(widgetId,kind,detail){const k=widgetId+'|'+kind;if(seen.has(k)){return;}
    seen.add(k);issues.push({widgetId,kind,detail});}
    const cards=Array.from(document.querySelectorAll('[data-widget-id]')),rects=[];
    for(const el of cards){const id=el.getAttribute('data-widget-id')||'unknown',r=el.getBoundingClientRect();
    rects.push({id,r});
    if(r.left<-2||r.top<-2||r.right>vw+2||r.bottom>vh+2){
    push(id,'out_of_bounds','Widget extends outside viewport');}
    if(r.width<24||r.height<24){
    push(id,'blank_render','Widget dimensions collapsed');continue;}
    const iframe=el.querySelector('iframe');
    if(iframe){const ir=iframe.getBoundingClientRect();
    if(ir.width<20||ir.height<20){push(id,'blank_render','Sandbox iframe collapsed');}
    const host=el.querySelector('[data-sandbox-host]')||el;
    const errText=(host.getAttribute('data-sandbox-error')||'').trim();
    if(errText){push(id,'sandbox_runtime_error',errText);}
    if(host.getAttribute('data-sandbox-blank')==='true'){
    push(id,'blank_render','Sandbox reported empty rendered body');}
    if(host.getAttribute('data-sandbox-overflow')==='true'){
    push(id,'overflow_clipping','Sandbox reported content overflow');}
    try{const doc=iframe.contentDocument;if(doc&&doc.body){
    const txt=(doc.body.innerText||'').trim(),vis=Boolean(doc.body.querySelector('svg,canvas,img,input,button'));
    if(!txt&&!vis){push(id,'blank_render','Sandbox rendered empty body');}
    if(doc.body.scrollHeight>doc.body.clientHeight+8||doc.body.scrollWidth>doc.body.clientWidth+8){
    push(id,'overflow_clipping','Sandbox content overflows card');}}}catch(_e){}
    }else{const txt=(el.innerText||'').trim(),med=Boolean(el.querySelector('svg,canvas,img,textarea,input'));
    if(!txt&&!med){push(id,'blank_render','Widget body rendered blank');}
    const boxes=Array.from(el.querySelectorAll('.overflow-hidden'));
    const hit=boxes.some(b=>!b.querySelector('textarea')
    &&(b.scrollHeight>b.clientHeight+8||b.scrollWidth>b.clientWidth+8));
    if(hit){push(id,'overflow_clipping','Widget content overflows clipped area');}}}
    for(let i=0;i<rects.length;i++){for(let j=i+1;j<rects.length;j++){const a=rects[i].r,b=rects[j].r;
    const ow=Math.min(a.right,b.right)-Math.max(a.left,b.left),oh=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);
    if(ow>4&&oh>4){issues.push({widgetId:rects[i].id,kind:'dom_overlap',detail:'Overlaps with '+rects[j].id});}}}
    return JSON.stringify(issues);})()
    """ // 离屏扫描全部桌面小组件越界、重叠、裁切、空白与沙箱健康遥测运行期报错的 DOM 体检脚本
}
