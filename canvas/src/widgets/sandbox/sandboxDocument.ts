// 组装含严格 CSP、19 项 Liquid Glass 变量、工具类与受控 SmartDesktop SDK 的沙箱 srcdoc 文档。
import type { LiquidGlassTokenMap, ThemeState } from "@bridge/types";
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "./constants";

/** 组装隔离沙箱微组件 HTML 文档所需的输入参数定义。 */
export interface AssembleSandboxDocumentParams {
  html: string;
  channelToken: string;
  theme: ThemeState;
  tokens?: LiquidGlassTokenMap;
  initialState?: Record<string, unknown>;
}

/** 将任意可序列化值安全编码为内联脚本字面量并转义 HTML 敏感字符。 */
function serializeForInlineScript(value: unknown): string {
  const raw = JSON.stringify(value) ?? "null";
  return raw
    .replace(/</g, "\\u003c")
    .replace(/>/g, "\\u003e")
    .replace(/&/g, "\\u0026")
    .replace(/\u2028/g, "\\u2028")
    .replace(/\u2029/g, "\\u2029");
}

/** 将 19 项 Liquid Glass CSS 变量映射表序列化为 :root 声明块文本。 */
function buildRootTokenDeclarations(tokens: LiquidGlassTokenMap): string {
  return Object.entries(tokens)
    .map(([name, value]) => `${name}: ${value};`)
    .join("\n  ");
}

/** 生成注入沙箱 iframe 的基础透明 Reset 与 Apple Liquid Glass 视觉工具类样式。 */
function buildSandboxBaseStyles(tokens: LiquidGlassTokenMap): string {
  return [
    `:root {\n  color-scheme: dark light;\n  ${buildRootTokenDeclarations(tokens)}\n}`,
    "*, *::before, *::after { box-sizing: border-box; }",
    "html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: transparent; color: var(--sd-text-primary); font-family: var(--sd-font-sans); -webkit-font-smoothing: antialiased; text-rendering: optimizeLegibility; overflow: auto; scrollbar-width: thin; scrollbar-color: transparent transparent; }",
    "body:hover { scrollbar-color: rgba(255, 255, 255, 0.16) transparent; }",
    ".sd-glass-card { position: relative; border-radius: var(--sd-radius-outer); background: var(--sd-glass-bg-subtle); border: 1px solid var(--sd-glass-specular-border); box-shadow: var(--sd-glass-inner-glow); color: var(--sd-text-primary); }",
    ".sd-glass-pill { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; gap: 4px; white-space: nowrap; border-radius: var(--sd-radius-pill); background: rgba(255, 255, 255, 0.08); border: 0.5px solid rgba(255, 255, 255, 0.14); padding: 3px 10px; color: var(--sd-text-primary); font-size: 12px; line-height: 16px; }",
    ".sd-glass-inset { border-radius: var(--sd-radius-inner); background: rgba(255, 255, 255, 0.05); border: 0.5px solid rgba(255, 255, 255, 0.09); color: var(--sd-text-primary); }",
    '[data-appearance="light"] .sd-glass-pill { background: rgba(15, 23, 42, 0.06); border-color: rgba(15, 23, 42, 0.10); }',
    '[data-appearance="light"] .sd-glass-inset { background: rgba(15, 23, 42, 0.04); border-color: rgba(15, 23, 42, 0.08); }',
    '[data-reduced-transparency="true"] .sd-glass-pill { background: #2C2C32; border-color: rgba(255, 255, 255, 0.20); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-glass-pill { background: #E8E8EC; border-color: rgba(15, 23, 42, 0.16); }',
    '[data-reduced-transparency="true"] .sd-glass-inset { background: #28282D; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-glass-inset { background: #EBECEF; }',
    ".sd-mono-tabular { font-family: var(--sd-font-mono); font-variant-numeric: tabular-nums; }",
    ".sd-text-primary { color: var(--sd-text-primary); }",
    ".sd-text-secondary { color: var(--sd-text-secondary); }",
    ".sd-truncate { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }",
    '[data-reduced-motion="true"] *, [data-reduced-motion="true"] *::before, [data-reduced-motion="true"] *::after { animation: none !important; transition: none !important; }',
    "@media (prefers-reduced-motion: reduce) { *, *::before, *::after { animation: none !important; transition: none !important; } }",
  ].join("\n");
}

/** 生成沙箱内自包含的 window.SmartDesktop 受控 SDK 与主题免重载同步脚手架脚本。 */
function buildSandboxSdkScript(
  channelToken: string,
  initialState: Record<string, unknown>,
): string {
  const tokenJson = serializeForInlineScript(channelToken);
  const stateJson = serializeForInlineScript(initialState);
  const msgTypesJson = serializeForInlineScript(SANDBOX_MESSAGE_TYPES);
  const originJson = serializeForInlineScript(SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN);

  return `(function(){
  var TOKEN=${tokenJson};
  var TYPES=${msgTypesJson};
  var ORIGIN=${originJson};
  var listeners=Object.create(null);
  var cache=Object.create(null);
  var state=Object.assign({}, ${stateJson});
  function post(payload){
    if(window.parent&&window.parent!==window){
      window.parent.postMessage(Object.assign({channelToken:TOKEN},payload),ORIGIN);
    }
  }
  function applyTheme(msg){
    var root=document.documentElement;
    if(msg.tokens&&typeof msg.tokens==="object"){
      var entries=Object.entries(msg.tokens);
      for(var i=0;i<entries.length;i+=1){
        root.style.setProperty(entries[i][0],String(entries[i][1]));
      }
    }
    if(msg.theme&&typeof msg.theme==="object"){
      if(typeof msg.theme.appearance==="string"){root.dataset.appearance=msg.theme.appearance;}
      if(typeof msg.theme.wallpaperTone==="string"){root.dataset.wallpaperTone=msg.theme.wallpaperTone;}
      if(typeof msg.theme.reducedTransparency==="boolean"){root.dataset.reducedTransparency=String(msg.theme.reducedTransparency);}
      if(typeof msg.theme.reducedMotion==="boolean"){root.dataset.reducedMotion=String(msg.theme.reducedMotion);}
    }
  }
  function emitSignal(topic,data){
    cache[topic]=data;
    var bucket=listeners[topic];
    if(!bucket){return;}
    var copy=bucket.slice();
    for(var i=0;i<copy.length;i+=1){
      try{copy[i](data);}catch(_err){}
    }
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
  });
  function subscribe(topic,cb){
    if(typeof topic!=="string"||typeof cb!=="function"){return function(){};}
    var bucket=listeners[topic];
    var isFirst=!bucket;
    if(!bucket){bucket=[];listeners[topic]=bucket;}
    bucket.push(cb);
    if(isFirst||!(topic in cache)){post({type:TYPES.SUBSCRIBE,topic:topic});}
    else{try{cb(cache[topic]);}catch(_err){}}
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
    }
  });
  function action(actionOrType,payload){
    var resolved=typeof actionOrType==="string"
      ?Object.assign({type:actionOrType},payload&&typeof payload==="object"&&!Array.isArray(payload)?payload:{})
      :actionOrType;
    post({type:TYPES.ACTION,action:resolved});
  }
  Object.defineProperty(window,"SmartDesktop",{
    value:Object.freeze({subscribe:subscribe,storage:storage,action:action}),
    writable:false,
    configurable:false
  });
})();`;
}

/** 组装包含严格 CSP、完整 Liquid Glass 样式与受控 SDK 的沙箱 iframe srcdoc 字符串。 */
export function assembleSandboxDocument(params: AssembleSandboxDocumentParams): string {
  const tokens = params.tokens ?? resolveLiquidGlassTokens(params.theme);
  const initialState = params.initialState ?? {};
  const styleText = buildSandboxBaseStyles(tokens);
  const sdkScript = buildSandboxSdkScript(params.channelToken, initialState);
  const { appearance, wallpaperTone, reducedTransparency, reducedMotion } = params.theme;

  return [
    "<!doctype html>",
    `<html lang="zh-CN" data-appearance="${appearance}" data-wallpaper-tone="${wallpaperTone}" data-reduced-transparency="${String(reducedTransparency)}" data-reduced-motion="${String(reducedMotion)}">`,
    "<head>",
    '<meta charset="utf-8" />',
    `<meta http-equiv="Content-Security-Policy" content="${SANDBOX_CONSTANTS.STRICT_CSP}" />`,
    `<style>${styleText}</style>`,
    `<script>${sdkScript}</script>`,
    "</head>",
    `<body>${params.html}</body>`,
    "</html>",
  ].join("");
}
