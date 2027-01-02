// 构造注入沙箱的 ADR-0014 统一小组件运行时：版本化存储信封、安全 UI 工具集与 defineWidget 生命周期引擎。

/** 生成沙箱内普通对象判定与版本化存储信封读写辅助脚本片段。 */
function buildStorageEnvelopeSnippet(): string {
  return `function isPlainObj(v){return !!v&&typeof v==="object"&&!Array.isArray(v);}
  function normVer(v){return typeof v==="number"&&Number.isInteger(v)&&v>=1?v:1;}
  function readStorageEnvelope(schemaVersion,defaultData){
    var ver=normVer(schemaVersion);
    var fallback=isPlainObj(defaultData)?defaultData:{};
    if(!isPlainObj(state)){
      return {schemaVersion:ver,data:Object.assign({},fallback),updatedAt:0};
    }
    if("schemaVersion" in state){
      if(state.schemaVersion===ver&&isPlainObj(state.data)){
        var ts=typeof state.updatedAt==="number"&&Number.isFinite(state.updatedAt)?state.updatedAt:0;
        return {schemaVersion:ver,data:Object.assign({},fallback,state.data),updatedAt:ts};
      }
      return {schemaVersion:ver,data:Object.assign({},fallback),updatedAt:0};
    }
    if(Object.keys(state).length>0){
      return {schemaVersion:ver,data:Object.assign({},fallback,state),updatedAt:0};
    }
    return {schemaVersion:ver,data:Object.assign({},fallback),updatedAt:0};
  }
  function writeStorageEnvelope(schemaVersion,data){
    var ver=normVer(schemaVersion);
    var payload=isPlainObj(data)?Object.assign({},data):{};
    var envelope={schemaVersion:ver,data:payload,updatedAt:Date.now()};
    state=Object.assign({},envelope);
    post({type:TYPES.STORAGE_SET,patch:envelope});
    return {schemaVersion:ver,data:Object.assign({},payload),updatedAt:envelope.updatedAt};
  }`;
}

/** 生成沙箱内 HTML/属性安全转义与空态错误容器渲染辅助脚本片段。 */
function buildUiEscapeAndBoxSnippet(): string {
  return `function escapeMarkup(text){
    var str=text==null?"":String(text);
    return str.replace(/[&<>"']/g,function(ch){
      if(ch==="&"){return "&amp;";}
      if(ch==="<"){return "&lt;";}
      if(ch===">"){return "&gt;";}
      if(ch==='"'){return "&quot;";}
      return "&#39;";
    });
  }
  function renderSlotBox(container,className,message){
    if(!container){return null;}
    container.textContent="";
    var el=document.createElement("div");
    el.className=className;
    el.textContent=message==null?"":String(message);
    container.appendChild(el);
    return el;
  }`;
}

/** 生成冻结的 window.SmartDesktop.ui 视图槽位反馈工具对象脚本片段。 */
function buildWidgetUiObjectSnippet(): string {
  return `var ui=Object.freeze({
    escapeHtml:escapeMarkup,
    escapeAttr:escapeMarkup,
    setText:function(root,selector,text){
      if(!root||typeof root.querySelector!=="function"||typeof selector!=="string"){return null;}
      var el=root.querySelector(selector);
      if(el){el.textContent=text==null?"":String(text);}
      return el;
    },
    setViewMode:function(root,mode,errorMessage){
      if(!root||typeof root.querySelector!=="function"){return;}
      var loadingEl=root.querySelector('[data-slot="loading"]');
      var contentEl=root.querySelector('[data-slot="content"]');
      var errorEl=root.querySelector('[data-slot="error"]');
      if(loadingEl){loadingEl.hidden=mode!=="loading";}
      if(contentEl){contentEl.hidden=mode!=="content";}
      if(errorEl){
        errorEl.hidden=mode!=="error";
        if(mode!=="error"){errorEl.removeAttribute("data-sd-cmd-error");}
        else if(errorMessage!==undefined&&errorMessage!==null){errorEl.textContent=String(errorMessage);}
      }
    },
    renderEmpty:function(container,message){return renderSlotBox(container,"sd-empty",message);},
    renderError:function(container,message){return renderSlotBox(container,"sd-w-error",message);},
    showBanner:function(root,message,tone){
      if(!root||typeof root.querySelector!=="function"){return null;}
      var el=root.querySelector('[data-slot="banner"]');
      if(!el){return null;}
      el.classList.remove("sd-w-banner--accent","sd-w-banner--success","sd-w-banner--warning");
      var text=message==null?"":String(message).trim();
      if(!text){el.textContent="";el.hidden=true;return el;}
      el.classList.add("sd-w-banner");
      if(tone==="accent"||tone==="success"||tone==="warning"){el.classList.add("sd-w-banner--"+tone);}
      el.textContent=text;
      el.hidden=false;
      return el;
    }
  });`;
}

/** 生成 defineWidget 错误文案提取、错误槽位回显与 JSON 参数解析辅助脚本片段。 */
function buildDefineWidgetErrorSnippet(): string {
  return `function extractErrMsg(err,fallback){
    if(typeof err==="string"&&err.trim()){return err.trim();}
    if(err&&typeof err.message==="string"&&err.message.trim()){return err.message.trim();}
    return fallback;
  }
  function showWidgetError(root,message,fromCmd){
    if(!root||typeof root.querySelector!=="function"){return;}
    var target=root.querySelector('[data-slot="error"]')||root.querySelector(".sd-w-error");
    if(!target){return;}
    target.textContent=message;
    target.hidden=false;
    if(fromCmd){target.setAttribute("data-sd-cmd-error","true");}
    else{target.removeAttribute("data-sd-cmd-error");}
  }
  function clearCmdError(root){
    if(!root||typeof root.querySelector!=="function"){return;}
    var target=root.querySelector('[data-sd-cmd-error="true"]');
    if(!target){return;}
    target.removeAttribute("data-sd-cmd-error");
    target.hidden=true;
  }
  function parseDataParams(raw){
    if(typeof raw!=="string"||!raw.trim()){return {ok:true,value:undefined};}
    try{
      var parsed=JSON.parse(raw);
      return isPlainObj(parsed)?{ok:true,value:parsed}:{ok:false,error:new Error("Invalid params object")};
    }catch(err){return {ok:false,error:err};}
  }`;
}

/** 生成 defineWidget 声明式 data-sd-command 与 data-sd-action 点击委托脚本片段。 */
function buildDefineWidgetClickDelegateSnippet(): string {
  return `function createClickHandler(ctx){
    return function(event){
      var rawTarget=event&&event.target;
      var el=rawTarget&&typeof rawTarget.closest==="function"?rawTarget:(rawTarget&&rawTarget.parentElement);
      if(!el||typeof el.closest!=="function"||!ctx.root){return;}
      var cmdEl=el.closest("[data-sd-command]");
      if(cmdEl&&ctx.root.contains(cmdEl)){
        if(cmdEl.disabled===true||cmdEl.getAttribute("data-sd-busy")==="true"){return;}
        var cmd=(cmdEl.getAttribute("data-sd-command")||"").trim();
        if(!cmd){return;}
        var cmdParsed=parseDataParams(cmdEl.getAttribute("data-sd-params"));
        if(!cmdParsed.ok){showWidgetError(ctx.root,extractErrMsg(cmdParsed.error,"Invalid params"),true);return;}
        var hasDis="disabled" in cmdEl;
        var prevDis=hasDis?Boolean(cmdEl.disabled):false;
        if(hasDis){cmdEl.disabled=true;}
        cmdEl.setAttribute("data-sd-busy","true");
        var restore=function(){if(hasDis){cmdEl.disabled=prevDis;}cmdEl.removeAttribute("data-sd-busy");};
        ctx.invoke(cmd,cmdParsed.value).then(restore,restore);
        return;
      }
      var actEl=el.closest("[data-sd-action]");
      if(actEl&&ctx.root.contains(actEl)){
        var actType=(actEl.getAttribute("data-sd-action")||"").trim();
        if(!actType){return;}
        var actParsed=parseDataParams(actEl.getAttribute("data-sd-params"));
        if(!actParsed.ok){showWidgetError(ctx.root,extractErrMsg(actParsed.error,"Invalid params"),true);return;}
        ctx.action(actType,actParsed.value);
      }
    };
  }`;
}

/** 生成 defineWidget 的受控插件命令调用包装器与上下文工厂脚本片段。 */
function buildWidgetInvokeSnippet(): string {
  return `function createWidgetInvoker(s,ctx,getDestroyed){
    return function(command,params,opts){
      return plugin.invoke(command,params,opts).then(function(res){
        if(getDestroyed()){return res;}
        clearCmdError(ctx.root);
        if(typeof s.onCommandSuccess==="function"){
          try{s.onCommandSuccess(command,res,ctx);}catch(cbErr){recordError(cbErr);}
        }
        return res;
      },function(err){
        if(!getDestroyed()){
          showWidgetError(ctx.root,extractErrMsg(err,"Command failed"),true);
          if(typeof s.onCommandError==="function"){
            try{s.onCommandError(command,err,ctx);}catch(cbErr){recordError(cbErr);}
          }
        }
        return Promise.reject(err);
      });
    };
  }`;
}

/** 生成 defineWidget 上下文对象工厂脚本片段（状态、视图缓存、渲染与动作代理）。 */
function buildWidgetCtxFactorySnippet(): string {
  return `function createWidgetCtx(s,ver,defState,getDestroyed){
    var widgetState=Object.assign({},defState);
    var viewData=Object.create(null);
    var signals=Object.create(null);
    var ctx={
      id:typeof s.id==="string"?s.id:"",
      root:null,
      defaultState:Object.assign({},defState),
      storageSchemaVersion:ver,
      signals:signals,
      getState:function(){return Object.assign({},widgetState);},
      setState:function(nextState){
        if(isPlainObj(nextState)){widgetState=Object.assign({},nextState);}
        return Object.assign({},widgetState);
      },
      getViewData:function(key){return viewData[key];},
      setViewData:function(key,value){viewData[key]=value;},
      getConfig:function(){return plugin.getConfig();},
      action:function(type,payload){action(type,payload);},
      render:function(){
        if(getDestroyed()||typeof s.render!=="function"){return;}
        try{s.render(ctx);}
        catch(err){
          recordError(err);
          var msg=extractErrMsg(err,"Render error");
          if(ctx.root&&ctx.root.querySelector('[data-slot="error"]')){ui.setViewMode(ctx.root,"error",msg);}
          else{showWidgetError(ctx.root,msg,false);}
        }
      },
      invoke:null
    };
    ctx.invoke=createWidgetInvoker(s,ctx,getDestroyed);
    return ctx;
  }`;
}

/** 生成 defineWidget 主题去重订阅与插件配置变更监听绑定脚本片段。 */
function buildWidgetSubscriptionsSnippet(): string {
  return `function bindWidgetSubscriptions(s,ctx,cleanups,getDestroyed){
    var rawTopics=Array.isArray(s.topics)?s.topics:[];
    var seen=Object.create(null);
    for(var i=0;i<rawTopics.length;i+=1){
      var topic=rawTopics[i];
      if(typeof topic!=="string"||!topic||seen[topic]){continue;}
      seen[topic]=true;
      (function(t){
        cleanups.push(subscribe(t,function(payload){
          if(getDestroyed()){return;}
          ctx.signals[t]=payload;
          if(typeof s.onSignal==="function"){
            try{s.onSignal(t,payload,ctx);}catch(err){recordError(err);}
          }else{ctx.render();}
        }));
      })(topic);
    }
    cleanups.push(plugin.onConfigChange(function(cfg){
      if(getDestroyed()){return;}
      if(typeof s.onConfigChange==="function"){
        try{s.onConfigChange(cfg,ctx);}catch(err){recordError(err);}
      }else{ctx.render();}
    }));
  }`;
}

/** 生成 window.SmartDesktop.defineWidget 入口挂载与销毁清理脚本片段。 */
function buildDefineWidgetEntrySnippet(): string {
  return `function defineWidget(spec){
    var s=isPlainObj(spec)?spec:{};
    var ver=normVer(s.storageSchemaVersion);
    var defState=isPlainObj(s.defaultState)?Object.assign({},s.defaultState):{};
    var destroyed=false;
    var mounted=false;
    var cleanups=[];
    var getDestroyed=function(){return destroyed;};
    var ctx=createWidgetCtx(s,ver,defState,getDestroyed);
    function mount(){
      if(destroyed||mounted){return;}
      mounted=true;
      ctx.root=document.querySelector(CFG.rootSel)||document.body;
      if(typeof s.onInit==="function"){
        try{s.onInit(ctx);}catch(err){recordError(err);}
      }else{
        var env=storage.getEnvelope(ver,defState);
        ctx.setState(env.data);
      }
      bindWidgetSubscriptions(s,ctx,cleanups,getDestroyed);
      if(ctx.root&&typeof ctx.root.addEventListener==="function"){
        var clickHandler=createClickHandler(ctx);
        ctx.root.addEventListener("click",clickHandler);
        cleanups.push(function(){if(ctx.root){ctx.root.removeEventListener("click",clickHandler);}});
      }
      ctx.render();
    }
    if(document.readyState==="loading"&&!document.querySelector(CFG.rootSel)){
      document.addEventListener("DOMContentLoaded",mount,{once:true});
      cleanups.push(function(){document.removeEventListener("DOMContentLoaded",mount);});
    }else{mount();}
    return {
      ctx:ctx,
      destroy:function(){
        if(destroyed){return;}
        destroyed=true;
        var list=cleanups.splice(0,cleanups.length);
        for(var j=0;j<list.length;j+=1){try{list[j]();}catch(err){recordError(err);}}
      }
    };
  }`;
}

/** 组装沙箱 ADR-0014 统一小组件运行时（存储信封、安全 UI 工具与 defineWidget）内联脚本片段。 */
export function buildSandboxWidgetRuntimeSnippet(): string {
  return [
    buildStorageEnvelopeSnippet(),
    buildUiEscapeAndBoxSnippet(),
    buildWidgetUiObjectSnippet(),
    buildDefineWidgetErrorSnippet(),
    buildDefineWidgetClickDelegateSnippet(),
    buildWidgetInvokeSnippet(),
    buildWidgetCtxFactorySnippet(),
    buildWidgetSubscriptionsSnippet(),
    buildDefineWidgetEntrySnippet(),
  ].join("\n  ");
}
