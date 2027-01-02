// 构造注入隔离沙箱 iframe 的受控 window.SmartDesktop SDK、统一脚手架运行时与 M1 指针协同脚本。
import { DESIGN_SYSTEM_CONSTANTS } from "@design-system/constants";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "./constants";
import { buildSandboxWidgetRuntimeSnippet } from "./sandboxWidgetRuntime";

/** 将任意可序列化值安全编码为内联脚本字面量并转义 HTML 敏感字符。 */
export function serializeForInlineScript(value: unknown): string {
  const raw = JSON.stringify(value) ?? "null";
  return raw
    .replace(/</g, "\\u003c")
    .replace(/>/g, "\\u003e")
    .replace(/&/g, "\\u0026")
    .replace(/\u2028/g, "\\u2028")
    .replace(/\u2029/g, "\\u2029");
}

/** 序列化沙箱运行时健康探针、墨色计算与按键透传所需的配置字面量。 */
function serializeSandboxRuntimeConfig(): string {
  return serializeForInlineScript({
    inkVar: SANDBOX_CONSTANTS.ACCENT_INK_CSS_VAR,
    inkDark: SANDBOX_CONSTANTS.ACCENT_INK_DARK,
    inkLight: SANDBOX_CONSTANTS.ACCENT_INK_LIGHT,
    inkThreshold: SANDBOX_CONSTANTS.ACCENT_INK_LUMINANCE_THRESHOLD,
    maxErr: SANDBOX_CONSTANTS.HEALTH_MAX_ERROR_LENGTH,
    probeDelay: SANDBOX_CONSTANTS.HEALTH_PROBE_DELAY_MS,
    overflowTol: SANDBOX_CONSTANTS.HEALTH_OVERFLOW_TOLERANCE_PX,
    rootSel: SANDBOX_CONSTANTS.WIDGET_ROOT_SELECTOR,
    rgbMax: DESIGN_SYSTEM_CONSTANTS.RGB_CHANNEL_MAX,
    linTh: DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_THRESHOLD,
    linDiv: DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_DIVISOR,
    gamOff: DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_OFFSET,
    gamDiv: DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_DIVISOR,
    gamExp: DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_EXPONENT,
    wR: DESIGN_SYSTEM_CONSTANTS.LUMINANCE_RED_WEIGHT,
    wG: DESIGN_SYSTEM_CONSTANTS.LUMINANCE_GREEN_WEIGHT,
    wB: DESIGN_SYSTEM_CONSTANTS.LUMINANCE_BLUE_WEIGHT,
    cmdTimeoutDefault: SANDBOX_CONSTANTS.PLUGIN_INVOKE_DEFAULT_TIMEOUT_MS,
    cmdTimeoutMin: SANDBOX_CONSTANTS.PLUGIN_INVOKE_MIN_TIMEOUT_MS,
    cmdTimeoutMax: SANDBOX_CONSTANTS.PLUGIN_INVOKE_MAX_TIMEOUT_MS,
    cmdTimeoutCode: SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_TIMEOUT,
    cmdTimeoutMsg: SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_TIMEOUT,
    cmdFailedCode: SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED,
    cmdIdPrefix: SANDBOX_CONSTANTS.PLUGIN_CALL_ID_PREFIX,
    pointerThrottleMs: SANDBOX_CONSTANTS.POINTER_THROTTLE_MS,
    escapeKey: SANDBOX_CONSTANTS.ESCAPE_KEY,
    imeKeyCode: SANDBOX_CONSTANTS.IME_COMPOSING_KEY_CODE,
    selectTag: SANDBOX_CONSTANTS.SELECT_TAG_NAME,
  });
}

/** 生成沙箱内主题热同步、强调色墨色计算与运行期健康探测脚本片段。 */
function buildSandboxRuntimeMonitorSnippet(): string {
  const cfg = serializeSandboxRuntimeConfig();
  return `var CFG=${cfg};
  var firstError=null;
  function lin(c){var n=c/CFG.rgbMax;return n<=CFG.linTh?n/CFG.linDiv:Math.pow((n+CFG.gamOff)/CFG.gamDiv,CFG.gamExp);}
  function calcInk(hex){
    if(typeof hex!=="string"||!/^#[0-9A-Fa-f]{6}$/.test(hex)){return CFG.inkLight;}
    var l=CFG.wR*lin(parseInt(hex.slice(1,3),16))+CFG.wG*lin(parseInt(hex.slice(3,5),16))+CFG.wB*lin(parseInt(hex.slice(5,7),16));
    return l>CFG.inkThreshold?CFG.inkDark:CFG.inkLight;
  }
  function isBoxOver(el){return !!el&&(el.scrollHeight>el.clientHeight+CFG.overflowTol||el.scrollWidth>el.clientWidth+CFG.overflowTol);}
  function reportHealth(){
    var b=document.body;
    var r=b&&b.querySelector(CFG.rootSel);
    var isBlank=!b||(!(b.innerText||"").trim()&&!b.querySelector("svg,canvas,img,input,button"));
    var isOverflowing=isBoxOver(b)||isBoxOver(document.documentElement)||isBoxOver(r);
    post({type:TYPES.HEALTH,runtimeError:firstError,isBlank:isBlank,isOverflowing:isOverflowing});
  }
  function recordError(err){
    if(firstError!==null){return;}
    var raw=typeof err==="string"?err:(err&&typeof err.message==="string"?err.message:String(err||"Runtime error"));
    var text=raw.trim()||"Runtime error";
    firstError=text.slice(0,CFG.maxErr);
    reportHealth();
  }
  window.addEventListener("error",function(e){recordError((e&&(e.message||e.error))||"Script error");});
  window.addEventListener("unhandledrejection",function(e){recordError((e&&e.reason)||"Unhandled rejection");});
  function scheduleProbe(){setTimeout(reportHealth,CFG.probeDelay);}
  if(document.readyState==="loading"){document.addEventListener("DOMContentLoaded",scheduleProbe,{once:true});}
  else{scheduleProbe();}`;
}

/** 生成沙箱内主题同步、单卡外观属性应用、双向插件结果回调与配置热推消息处理脚本片段。 */
function buildSandboxThemeAndMessagingSnippet(): string {
  return `var prevCardVarKeys=[];
  function applyCardAppearance(root,sync){
    for(var j=0;j<prevCardVarKeys.length;j+=1){root.style.removeProperty(prevCardVarKeys[j]);}
    prevCardVarKeys=[];
    if(!sync||typeof sync!=="object"){return null;}
    if(typeof sync.preset==="string"){root.dataset.widgetPreset=sync.preset;}
    if(typeof sync.cardInk==="string"){root.dataset.cardInk=sync.cardInk;}
    if(typeof sync.hasBackdrop==="boolean"){root.dataset.hasBackdrop=String(sync.hasBackdrop);}
    if(typeof sync.density==="string"){root.dataset.density=sync.density;}
    if(sync.cssVars&&typeof sync.cssVars==="object"){
      var cEntries=Object.entries(sync.cssVars);
      for(var k=0;k<cEntries.length;k+=1){
        root.style.setProperty(cEntries[k][0],String(cEntries[k][1]));
        if(cEntries[k][0].indexOf("--sd-card-")===0){prevCardVarKeys.push(cEntries[k][0]);}
      }
      if(typeof sync.cssVars["--sd-accent"]==="string"){return sync.cssVars["--sd-accent"];}
    }
    return null;
  }
  function applyTheme(msg){
    var root=document.documentElement;
    var accentHex=null;
    if(msg.tokens&&typeof msg.tokens==="object"){
      var entries=Object.entries(msg.tokens);
      for(var i=0;i<entries.length;i+=1){root.style.setProperty(entries[i][0],String(entries[i][1]));}
      if(typeof msg.tokens["--sd-accent"]==="string"){accentHex=msg.tokens["--sd-accent"];}
    }
    if(msg.theme&&typeof msg.theme==="object"){
      if(typeof msg.theme.appearance==="string"){root.dataset.appearance=msg.theme.appearance;}
      if(typeof msg.theme.wallpaperTone==="string"){root.dataset.wallpaperTone=msg.theme.wallpaperTone;}
      if(typeof msg.theme.reducedTransparency==="boolean"){root.dataset.reducedTransparency=String(msg.theme.reducedTransparency);}
      if(typeof msg.theme.reducedMotion==="boolean"){root.dataset.reducedMotion=String(msg.theme.reducedMotion);}
      if(typeof msg.theme.accentColor==="string"){accentHex=msg.theme.accentColor;}
    }
    var overrideAccent=applyCardAppearance(root,msg.appearanceSync);
    if(overrideAccent!==null){accentHex=overrideAccent;}
    if(accentHex!==null){root.style.setProperty(CFG.inkVar,calcInk(accentHex));}
  }
  function emitSignal(topic,data){
    cache[topic]=data;
    var bucket=listeners[topic];
    if(!bucket){return;}
    var copy=bucket.slice();
    for(var i=0;i<copy.length;i+=1){try{copy[i](data);}catch(err){recordError(err);}}
  }
  function settlePluginCall(msg){
    var entry=pendingCalls[msg.callId];
    if(!entry){return;}
    clearTimeout(entry.timer);
    delete pendingCalls[msg.callId];
    if(msg.ok===true){entry.resolve(msg.data);}
    else{
      var errObj=new Error((msg.error&&typeof msg.error.message==="string")?msg.error.message:"Plugin command failed");
      errObj.code=(msg.error&&typeof msg.error.code==="string")?msg.error.code:CFG.cmdFailedCode;
      entry.reject(errObj);
    }
  }
  function applyPluginConfig(nextCfg){
    pluginConfig=Object.assign({},nextCfg);
    var copy=configListeners.slice();
    for(var i=0;i<copy.length;i+=1){try{copy[i](Object.assign({},pluginConfig));}catch(err){recordError(err);}}
  }
  window.addEventListener("message",function(event){
    if(event.source!==window.parent){return;}
    var msg=event.data;
    if(!msg||typeof msg!=="object"||msg.channelToken!==TOKEN){return;}
    if(msg.type===TYPES.SIGNAL&&typeof msg.topic==="string"){emitSignal(msg.topic,msg.data);}
    else if(msg.type===TYPES.THEME){applyTheme(msg);}
    else if(msg.type===TYPES.STORAGE_SYNC&&msg.state&&typeof msg.state==="object"&&!Array.isArray(msg.state)){
      state=Object.assign({},msg.state);
    }
    else if(msg.type===TYPES.PLUGIN_RESULT&&typeof msg.callId==="string"){settlePluginCall(msg);}
    else if(msg.type===TYPES.PLUGIN_CONFIG&&msg.config&&typeof msg.config==="object"&&!Array.isArray(msg.config)){
      applyPluginConfig(msg.config);
    }
  });`;
}

/** 生成沙箱内 30fps 节流指针协同透传脚本片段以支撑 M1 光标追光与 M2 微距倾斜。 */
function buildSandboxPointerBridgeSnippet(): string {
  return `var lastPointerTs=0;
  function isPointerRelayActive(){
    var ds=document.documentElement.dataset;
    return ds.reducedMotion!=="true"&&ds.reducedTransparency!=="true";
  }
  document.addEventListener("pointermove",function(e){
    if(!isPointerRelayActive()){return;}
    var now=Date.now();
    if(now-lastPointerTs<CFG.pointerThrottleMs){return;}
    lastPointerTs=now;
    var w=window.innerWidth||1;
    var h=window.innerHeight||1;
    post({
      type:TYPES.POINTER,
      active:true,
      rx:Math.round(e.clientX),
      ry:Math.round(e.clientY),
      ratioX:Math.max(0,Math.min(1,e.clientX/w)),
      ratioY:Math.max(0,Math.min(1,e.clientY/h))
    });
  },{passive:true});
  document.addEventListener("pointerleave",function(){
    post({type:TYPES.POINTER,active:false});
  },{passive:true});`;
}

/** 生成沙箱内右键主动失焦透传与聚焦态 Escape 按键向宿主转发的脚本片段。 */
function buildSandboxFocusAndEscapeSnippet(): string {
  return `function blurSandboxFocus(){
    var activeEl=document.activeElement;
    if(activeEl&&typeof activeEl.blur==="function"){activeEl.blur();}
    if(typeof window.blur==="function"){window.blur();}
  }
  document.addEventListener("contextmenu",function(e){
    e.preventDefault();
    blurSandboxFocus();
    post({type:TYPES.CONTEXT_MENU,clientX:Math.round(e.clientX),clientY:Math.round(e.clientY)});
  });
  window.addEventListener("keydown",function(e){
    if(e.key!==CFG.escapeKey||e.isComposing||e.keyCode===CFG.imeKeyCode||e.defaultPrevented){return;}
    if(e.target&&typeof e.target.tagName==="string"&&e.target.tagName.toUpperCase()===CFG.selectTag){return;}
    blurSandboxFocus();
    post({type:TYPES.ESCAPE});
  });`;
}

/** 生成沙箱内 subscribe、storage（含版本化信封）与 action 核心接口脚本片段。 */
function buildSandboxCoreApiSnippet(): string {
  return `function subscribe(topic,cb){
    if(typeof topic!=="string"||typeof cb!=="function"){return function(){};}
    var bucket=listeners[topic];
    var isFirst=!bucket;
    if(!bucket){bucket=[];listeners[topic]=bucket;}
    bucket.push(cb);
    if(isFirst||!(topic in cache)){post({type:TYPES.SUBSCRIBE,topic:topic});}
    else{try{cb(cache[topic]);}catch(err){recordError(err);}}
    return function(){
      var cur=listeners[topic];
      if(!cur){return;}
      var idx=cur.indexOf(cb);
      if(idx!==-1){cur.splice(idx,1);}
      if(cur.length===0){
        delete listeners[topic];
        delete cache[topic];
        post({type:TYPES.UNSUBSCRIBE,topic:topic});
      }
    };
  }
  var storage=Object.freeze({
    get:function(){return Object.assign({},state);},
    set:function(patch){
      if(patch&&typeof patch==="object"&&!Array.isArray(patch)){
        state=Object.assign({},state,patch);
      }
      post({type:TYPES.STORAGE_SET,patch:patch});
    },
    getEnvelope:readStorageEnvelope,
    setEnvelope:writeStorageEnvelope
  });
  function action(actionOrType,payload){
    var resolved=typeof actionOrType==="string"
      ?Object.assign({type:actionOrType},payload&&typeof payload==="object"&&!Array.isArray(payload)?payload:{})
      :actionOrType;
    post({type:TYPES.ACTION,action:resolved});
  }`;
}

/** 生成沙箱内双向插件接口 plugin 与冻结挂载 window.SmartDesktop 的公开脚本片段。 */
function buildSandboxPluginAndExposeSnippet(): string {
  return `var plugin=Object.freeze({
    invoke:function(command,params,opts){
      return new Promise(function(resolve,reject){
        if(typeof command!=="string"||!command){
          var invErr=new Error("Invalid command");
          invErr.code="INVALID_PARAMS";
          reject(invErr);
          return;
        }
        pluginCallSeq+=1;
        var callId=CFG.cmdIdPrefix+pluginCallSeq;
        var rawTimeout=opts&&typeof opts==="object"&&typeof opts.timeoutMs==="number"?opts.timeoutMs:CFG.cmdTimeoutDefault;
        var timeoutMs=Math.max(CFG.cmdTimeoutMin,Math.min(CFG.cmdTimeoutMax,Math.round(rawTimeout)));
        var timer=setTimeout(function(){
          if(!pendingCalls[callId]){return;}
          delete pendingCalls[callId];
          var timeoutErr=new Error(CFG.cmdTimeoutMsg);
          timeoutErr.code=CFG.cmdTimeoutCode;
          reject(timeoutErr);
        },timeoutMs);
        pendingCalls[callId]={resolve:resolve,reject:reject,timer:timer};
        var msgPayload={type:TYPES.PLUGIN_INVOKE,callId:callId,command:command,timeoutMs:timeoutMs};
        if(params&&typeof params==="object"&&!Array.isArray(params)){msgPayload.params=params;}
        post(msgPayload);
      });
    },
    getConfig:function(){return Object.assign({},pluginConfig);},
    onConfigChange:function(cb){
      if(typeof cb!=="function"){return function(){};}
      configListeners.push(cb);
      return function(){
        var idx=configListeners.indexOf(cb);
        if(idx!==-1){configListeners.splice(idx,1);}
      };
    }
  });
  Object.defineProperty(window,"SmartDesktop",{
    value:Object.freeze({subscribe:subscribe,storage:storage,action:action,plugin:plugin,ui:ui,defineWidget:defineWidget}),
    writable:false,
    configurable:false
  });`;
}

/** 生成沙箱内自包含的 window.SmartDesktop 受控 SDK、双向插件接口与指针协同脚手架脚本。 */
export function buildSandboxSdkScript(
  channelToken: string,
  initialState: Record<string, unknown>,
  initialPluginConfig: Record<string, unknown> = {},
): string {
  const tokenJson = serializeForInlineScript(channelToken);
  const stateJson = serializeForInlineScript(initialState);
  const pluginConfigJson = serializeForInlineScript(initialPluginConfig);
  const msgTypesJson = serializeForInlineScript(SANDBOX_MESSAGE_TYPES);
  const originJson = serializeForInlineScript(SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN);

  return `(function(){
  var TOKEN=${tokenJson};
  var TYPES=${msgTypesJson};
  var ORIGIN=${originJson};
  var listeners=Object.create(null);
  var cache=Object.create(null);
  var pendingCalls=Object.create(null);
  var configListeners=[];
  var pluginCallSeq=0;
  var state=Object.assign({}, ${stateJson});
  var pluginConfig=Object.assign({}, ${pluginConfigJson});
  function post(payload){
    if(window.parent&&window.parent!==window){
      window.parent.postMessage(Object.assign({channelToken:TOKEN},payload),ORIGIN);
    }
  }
  ${buildSandboxRuntimeMonitorSnippet()}
  ${buildSandboxThemeAndMessagingSnippet()}
  ${buildSandboxPointerBridgeSnippet()}
  ${buildSandboxFocusAndEscapeSnippet()}
  ${buildSandboxCoreApiSnippet()}
  ${buildSandboxWidgetRuntimeSnippet()}
  ${buildSandboxPluginAndExposeSnippet()}
})();`;
}
