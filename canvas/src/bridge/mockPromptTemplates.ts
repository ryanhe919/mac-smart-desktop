// 封装 Mock Bridge 生成沙箱微组件 HTML 与声明式积木规格的纯模板构造辅助函数。
import type { BlocksSpec } from "./types";

/** 将普通文本转义为安全可嵌入沙箱 HTML 片段的字符串。 */
export function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

/** 计算与 SHA-256 64 位小写十六进制格式对齐的确定性内容摘要。 */
export function computeDeterministicHex64(input: string): string {
  const chunks: string[] = [];
  for (let pass = 0; pass < 8; pass += 1) {
    let hash = (0x811c9dc5 ^ (pass * 0x9e3779b9)) >>> 0;
    for (let idx = 0; idx < input.length; idx += 1) {
      hash ^= input.charCodeAt(idx) + pass;
      hash = Math.imul(hash, 0x01000193) >>> 0;
    }
    hash ^= hash >>> 16;
    hash = Math.imul(hash, 0x85ebca6b) >>> 0;
    hash ^= hash >>> 13;
    chunks.push((hash >>> 0).toString(16).padStart(8, "0"));
  }
  return chunks.join("");
}

/** 生成严格遵循 Apple Liquid Glass 变量与只读时间订阅的沙箱微组件 HTML。 */
export function buildMockSandboxHtml(title: string, prompt: string, targetEpochMs: number): string {
  const safeTitle = escapeHtml(title);
  const safePrompt = escapeHtml(prompt);
  const safeCopyJson = JSON.stringify(prompt).replace(/</g, "\\u003c");
  return [
    '<div class="sd-bento-tile" style="height:100%;display:flex;flex-direction:column;justify-content:space-between;gap:6px;">',
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:6px;min-width:0;">',
    `<span class="sd-truncate" style="min-width:0;flex:1;font-size:11.5px;line-height:15px;font-weight:600;color:var(--sd-text-primary)">${safeTitle}</span>`,
    '<span class="sd-glass-pill sd-mono-tabular" id="sd-date" style="flex-shrink:0;white-space:nowrap;padding:1px 6px;font-size:10px;line-height:14px;color:var(--sd-text-secondary)">--</span>',
    "</div>",
    '<div id="sd-metric" class="sd-hero-value sd-mono-tabular" style="font-size:24px;line-height:28px;color:var(--sd-accent)">--d --h</div>',
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:6px;min-width:0;">',
    `<span class="sd-sub-label sd-truncate" style="min-width:0;flex:1;">${safePrompt}</span>`,
    '<button id="sd-copy" type="button" class="sd-glass-pill" style="cursor:pointer;font-size:11px;padding:2px 8px;flex-shrink:0;white-space:nowrap;">复制</button>',
    "</div>",
    "</div>",
    `<script>(function(){var target=${targetEpochMs};var metric=document.getElementById("sd-metric");var dateEl=document.getElementById("sd-date");var btn=document.getElementById("sd-copy");if(window.SmartDesktop){window.SmartDesktop.subscribe("system.time",function(t){var diff=Math.max(0,target-t.now);var d=Math.floor(diff/86400000);var h=Math.floor((diff%86400000)/3600000);if(metric){metric.textContent=d+"d "+String(h).padStart(2,"0")+"h";}if(dateEl){dateEl.textContent=t.isoDate;}});if(btn){btn.addEventListener("click",function(){window.SmartDesktop.action({type:"copy_text",text:${safeCopyJson}});});}}})();</script>`,
  ].join("");
}

/** 生成严格遵循 Apple Liquid Glass 变量与表盘指针的极简模拟时钟沙箱 HTML。 */
export function buildMockAnalogClockHtml(title: string): string {
  const safeTitle = escapeHtml(title);
  return [
    '<div style="height:100%;display:flex;align-items:center;justify-content:space-between;gap:10px;padding:2px;">',
    '<svg viewBox="0 0 120 120" style="width:96px;height:96px;flex-shrink:0;" aria-label="模拟时钟表盘">',
    '<circle cx="60" cy="60" r="54" fill="color-mix(in srgb, var(--sd-accent) 8%, transparent)" stroke="var(--sd-glass-specular-border)" stroke-width="1.5"/>',
    '<g stroke="var(--sd-text-secondary)" stroke-width="1.6" stroke-linecap="round">',
    '<line x1="60" y1="12" x2="60" y2="20"/><line x1="60" y1="100" x2="60" y2="108"/>',
    '<line x1="12" y1="60" x2="20" y2="60"/><line x1="100" y1="60" x2="108" y2="60"/>',
    "</g>",
    '<line id="sd-hour" x1="60" y1="60" x2="60" y2="34" stroke="var(--sd-text-primary)" stroke-width="3.2" stroke-linecap="round"/>',
    '<line id="sd-min" x1="60" y1="60" x2="60" y2="22" stroke="var(--sd-text-primary)" stroke-width="2.2" stroke-linecap="round"/>',
    '<line id="sd-sec" x1="60" y1="64" x2="60" y2="18" stroke="var(--sd-accent)" stroke-width="1.3" stroke-linecap="round"/>',
    '<circle cx="60" cy="60" r="3" fill="var(--sd-accent)"/>',
    "</svg>",
    '<div style="min-width:0;flex:1;display:flex;flex-direction:column;gap:4px;">',
    `<span class="sd-sub-label sd-truncate">${safeTitle}</span>`,
    '<span id="sd-clock-digital" class="sd-hero-value sd-mono-tabular" style="font-size:22px;line-height:26px;">10:09</span>',
    '<span id="sd-clock-date" class="sd-sub-label sd-mono-tabular">--</span>',
    "</div>",
    "</div>",
    '<script>(function(){var hEl=document.getElementById("sd-hour");var mEl=document.getElementById("sd-min");var sEl=document.getElementById("sd-sec");var dEl=document.getElementById("sd-clock-digital");var dateEl=document.getElementById("sd-clock-date");function paint(ms,iso){var dt=new Date(ms);var h=dt.getHours();var m=dt.getMinutes();var s=dt.getSeconds();if(hEl){hEl.setAttribute("transform","rotate("+(((h%12)*30)+(m*0.5))+" 60 60)");}if(mEl){mEl.setAttribute("transform","rotate("+(m*6)+" 60 60)");}if(sEl){sEl.setAttribute("transform","rotate("+(s*6)+" 60 60)");}if(dEl){dEl.textContent=String(h).padStart(2,"0")+":"+String(m).padStart(2,"0");}if(dateEl&&iso){dateEl.textContent=iso;}}if(window.SmartDesktop){window.SmartDesktop.subscribe("system.time",function(t){paint(t.now,t.isoDate);});}paint(Date.now(),"");})();</script>',
  ].join("");
}

/** 构造声明式 BlocksSpec 通用积木组件规格。 */
export function buildMockBlocksSpec(title: string, prompt: string): BlocksSpec {
  return {
    schemaVersion: 1,
    template: "blocks",
    root: {
      type: "stack",
      direction: "vertical",
      gap: "sm",
      children: [
        { type: "header", title, subtitle: "AI 生成声明式组件", icon: "sparkles" },
        { type: "badge", text: "实时就绪", tone: "accent" },
        { type: "markdown", content: prompt },
        {
          type: "button_row",
          buttons: [
            {
              label: "复制需求",
              variant: "secondary",
              action: { type: "copy_text", text: prompt },
            },
          ],
        },
      ],
    },
  };
}
