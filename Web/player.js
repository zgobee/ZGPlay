(() => {
  "use strict";
  if (location.protocol !== "https:" || !["www.youtube.com","m.youtube.com","youtube.com"].includes(location.hostname) || window.top !== window) return;
  const id = "zgplay-mini";
  if (document.getElementById(id)) return;
  const host = document.createElement("div");
  host.id = id;
  host.style.cssText = "position:fixed;bottom:calc(58px + env(safe-area-inset-bottom));right:8px;z-index:2147483646";
  const panel = host.attachShadow({mode:"open"});
  const style = document.createElement("style");
  style.textContent = ":host{all:initial}div{display:flex;align-items:center;padding:3px;background:#111b26;border:1px solid #466172;border-radius:22px;box-shadow:0 2px 9px #0005}button{font:600 14px system-ui;min-height:38px;min-width:38px;color:white;background:transparent;border:0;border-radius:20px;padding:0 9px}button:first-child{background:#74edca;color:#112a31}button:focus-visible{outline:2px solid gold}";
  const bar = document.createElement("div");
  panel.append(style,bar);
  function button(label,help,action) {
    const b = document.createElement("button");
    b.textContent = label; b.setAttribute("aria-label", help);
    b.addEventListener("click",action); bar.append(b); return b;
  }
  function video() {
    return Array.from(document.querySelectorAll("video")).find(v => !v.paused && !v.ended && v.getClientRects().length) ||
      document.querySelector("#movie_player video,video.html5-main-video");
  }
  const air = button("AirPlay","AirPlay",() => {
    const v = video();
    if (!v) return alert("ჯერ გახსენი და ჩართე ვიდეო.");
    if (typeof v.webkitShowPlaybackTargetPicker !== "function") return alert("ამ ბრაუზერში გამოიყენე ვიდეოს AirPlay ღილაკი ან Control Center → Screen Mirroring.");
    try { v.webkitShowPlaybackTargetPicker(); } catch { alert("AirPlay ვერ გაიხსნა. სცადე ვიდეოს მენიუდან."); }
  });
  const ads = document.createElement("style");
  ads.textContent = "ytm-promoted-sparkles-web-renderer,ytm-promoted-video-renderer,ytm-ad-slot-renderer,ytd-ad-slot-renderer,ytd-promoted-sparkles-web-renderer,#masthead-ad{display:none!important}";
  document.documentElement.append(ads);
  let enabled = true;
  const toggle = button("Skip ✓","რეკლამის გამოტოვება",() => {
    enabled = !enabled; ads.disabled = !enabled;
    toggle.textContent = enabled ? "Skip ✓" : "Skip –";
  });
  let timer;
  button("×","დახურვა",() => {clearInterval(timer);ads.remove();host.remove();});
  document.documentElement.append(host);
  let previous, last = 0;
  function update() {
    if (document.hidden) return;
    const title = video()?.webkitCurrentPlaybackTargetIsWireless ? "AirPlay ✓" : "AirPlay";
    if (air.textContent !== title) air.textContent = title;
    if (!enabled) return;
    const b = document.querySelector(".ad-showing .ytp-ad-skip-button-modern,.ad-showing .ytp-skip-ad-button,.ad-showing .ytp-ad-skip-button,.ad-showing .ytp-ad-skip-button-slot button");
    if (!b || b.disabled || b.getAttribute("aria-disabled") === "true" || !b.getClientRects().length || getComputedStyle(b).visibility !== "visible") return;
    if (previous === b && Date.now()-last < 3000) return;
    previous = b; last = Date.now(); b.click();
  }
  timer = setInterval(update,700); update();
})();
