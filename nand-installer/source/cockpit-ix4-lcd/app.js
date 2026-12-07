"use strict";
const CONF_PATH = "/etc/ix4-lcd/ix4-lcd.conf";
const FONT5X7 = [
[0x00,0x00,0x00,0x00,0x00],
[0x00,0x00,0x5f,0x00,0x00],
[0x00,0x07,0x00,0x07,0x00],
[0x14,0x7f,0x14,0x7f,0x14],
[0x24,0x2a,0x7f,0x2a,0x12],
[0x23,0x13,0x08,0x64,0x62],
[0x36,0x49,0x55,0x22,0x50],
[0x00,0x05,0x03,0x00,0x00],
[0x00,0x1c,0x22,0x41,0x00],
[0x00,0x41,0x22,0x1c,0x00],
[0x14,0x08,0x3e,0x08,0x14],
[0x08,0x08,0x3e,0x08,0x08],
[0x00,0x50,0x30,0x00,0x00],
[0x08,0x08,0x08,0x08,0x08],
[0x00,0x60,0x60,0x00,0x00],
[0x20,0x10,0x08,0x04,0x02],
[0x3e,0x51,0x49,0x45,0x3e],
[0x00,0x42,0x7f,0x40,0x00],
[0x42,0x61,0x51,0x49,0x46],
[0x21,0x41,0x45,0x4b,0x31],
[0x18,0x14,0x12,0x7f,0x10],
[0x27,0x45,0x45,0x45,0x39],
[0x3c,0x4a,0x49,0x49,0x30],
[0x01,0x71,0x09,0x05,0x03],
[0x36,0x49,0x49,0x49,0x36],
[0x06,0x49,0x49,0x29,0x1e],
[0x00,0x36,0x36,0x00,0x00],
[0x00,0x56,0x36,0x00,0x00],
[0x08,0x14,0x22,0x41,0x00],
[0x14,0x14,0x14,0x14,0x14],
[0x00,0x41,0x22,0x14,0x08],
[0x02,0x01,0x51,0x09,0x06],
[0x32,0x49,0x79,0x41,0x3e],
[0x7e,0x11,0x11,0x11,0x7e],
[0x7f,0x49,0x49,0x49,0x36],
[0x3e,0x41,0x41,0x41,0x22],
[0x7f,0x41,0x41,0x22,0x1c],
[0x7f,0x49,0x49,0x49,0x41],
[0x7f,0x09,0x09,0x09,0x01],
[0x3e,0x41,0x49,0x49,0x7a],
[0x7f,0x08,0x08,0x08,0x7f],
[0x00,0x41,0x7f,0x41,0x00],
[0x20,0x40,0x41,0x3f,0x01],
[0x7f,0x08,0x14,0x22,0x41],
[0x7f,0x40,0x40,0x40,0x40],
[0x7f,0x02,0x0c,0x02,0x7f],
[0x7f,0x04,0x08,0x10,0x7f],
[0x3e,0x41,0x41,0x41,0x3e],
[0x7f,0x09,0x09,0x09,0x06],
[0x3e,0x41,0x51,0x21,0x5e],
[0x7f,0x09,0x19,0x29,0x46],
[0x46,0x49,0x49,0x49,0x31],
[0x01,0x01,0x7f,0x01,0x01],
[0x3f,0x40,0x40,0x40,0x3f],
[0x1f,0x20,0x40,0x20,0x1f],
[0x3f,0x40,0x38,0x40,0x3f],
[0x63,0x14,0x08,0x14,0x63],
[0x07,0x08,0x70,0x08,0x07],
[0x61,0x51,0x49,0x45,0x43],
[0x00,0x7f,0x41,0x41,0x00],
[0x02,0x04,0x08,0x10,0x20],
[0x00,0x41,0x41,0x7f,0x00],
[0x04,0x02,0x01,0x02,0x04],
[0x40,0x40,0x40,0x40,0x40],
[0x00,0x01,0x02,0x04,0x00],
[0x20,0x54,0x54,0x54,0x78],
[0x7f,0x48,0x44,0x44,0x38],
[0x38,0x44,0x44,0x44,0x20],
[0x38,0x44,0x44,0x48,0x7f],
[0x38,0x54,0x54,0x54,0x18],
[0x08,0x7e,0x09,0x01,0x02],
[0x0c,0x52,0x52,0x52,0x3e],
[0x7f,0x08,0x04,0x04,0x78],
[0x00,0x44,0x7d,0x40,0x00],
[0x20,0x40,0x44,0x3d,0x00],
[0x7f,0x10,0x28,0x44,0x00],
[0x00,0x41,0x7f,0x40,0x00],
[0x7c,0x04,0x18,0x04,0x78],
[0x7c,0x08,0x04,0x04,0x78],
[0x38,0x44,0x44,0x44,0x38],
[0x7c,0x14,0x14,0x14,0x08],
[0x08,0x14,0x14,0x18,0x7c],
[0x7c,0x08,0x04,0x04,0x08],
[0x48,0x54,0x54,0x54,0x20],
[0x04,0x3f,0x44,0x40,0x20],
[0x3c,0x40,0x40,0x20,0x7c],
[0x1c,0x20,0x40,0x20,0x1c],
[0x3c,0x40,0x30,0x40,0x3c],
[0x44,0x28,0x10,0x28,0x44],
[0x0c,0x50,0x50,0x50,0x3c],
[0x44,0x64,0x54,0x4c,0x44],
[0x00,0x08,0x36,0x41,0x00],
[0x00,0x00,0x7f,0x00,0x00],
[0x00,0x41,0x36,0x08,0x00],
[0x08,0x04,0x08,0x10,0x08]
];

const BUILTIN_TOKS = [
  ["{page}","Current/total page"],["{auto}","* if auto-scroll"],["{date}","YYYY-MM-DD"],["{time}","HH:MM"],
  ["{time_sec}","HH:MM:SS"],["{uptime}","System uptime"],["{hostname}","Hostname"],["{kernel}","Kernel version"],
  ["{ram}","Used/total RAM"],["{load}","Load average"],["{cpu_load}","CPU %"],["{cpu_temp}","CPU temp C"],
  ["{soc_temp}","SoC temp C"],["{board_temp}","Board temp C"],["{bay_temp}","Bay temp C"],["{fan}","Fan RPM"],
  ["{ip}","Primary IPv4"],["{eth0_speed}","eth0 link"],["{eth1_speed}","eth1 link"],["{rx_rate}","RX rate"],
  ["{tx_rate}","TX rate"],["{sata}","SATA bays"],["{raid}","RAID status"],["{flash}","Root/overlay usage"],
  ["{mnt_used}","Pool used"],["{mnt_free}","Pool free"],["{hdd1_temp}","HDD1 C"],["{smb_clients}","SMB clients"]
];

let state = {
  general: { default_page:"1", backlight:"3", invert:"1", contrast:"38", refresh:"5", auto_scroll:"0", marquee_ms:"400", pixel_scroll:"6", save_buttons:"0", screensaver:"0" },
  pages: [], tokens: [], bmpFiles: ["logo.bmp"], curPage: 0, simPage: 0, tick: 0, bmpCache: {}, liveStats: {}
};

function toast(msg, err) {
  const t = document.getElementById("toast");
  t.textContent = msg; t.style.background = err ? "#c9190b" : "#151515"; t.style.display = "block";
  clearTimeout(t._tm); t._tm = setTimeout(() => { t.style.display = "none"; }, 2600);
}

function parseConf(txt) {
  state.pages = []; state.tokens = [];
  let sec = "general", cur = null;
  for (const raw of txt.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    if (line === "[page]") { sec = "page"; cur = { bmp:"", bmp_invert:"0", hide:"0" }; for (let r=0;r<8;r++){cur["row"+r]="";cur["row"+r+"_scroll"]="normal";} state.pages.push(cur); continue; }
    if (line === "[token]") { sec = "token"; cur = { name:"", file:"", cmd:"", div:"0", ttl:"0" }; state.tokens.push(cur); continue; }
    const eq = raw.indexOf("="); if (eq < 0) continue;
    const k = raw.slice(0, eq).trim(), v = raw.slice(eq + 1);
    if (sec === "general" && k in state.general) state.general[k] = v.trim();
    else if (sec === "page" && cur) cur[k] = v;
    else if (sec === "token" && cur) cur[k] = v.trim();
  }
  if (!state.pages.length) {
    const p = { bmp:"logo.bmp", bmp_invert:"0", hide:"0" };
    for (let r=0;r<8;r++){p["row"+r]="";p["row"+r+"_scroll"]="normal";}
    p.row0="        {hostname}"; p.row1="        {ip}"; p.row2="        {time_sec}";
    state.pages.push(p);
  }
}

function serializeConf() {
  const g = state.general;
  const lines = ["# Lenovo/Iomega ix4-300d ST7565R 128x64 Front-Panel LCD Configuration"];
  for (const k of ["default_page","backlight","invert","contrast","refresh","auto_scroll","marquee_ms","pixel_scroll","save_buttons","screensaver"]) lines.push(`${k}=${g[k]}`);
  for (const p of state.pages) {
    lines.push("", "[page]");
    if (p.bmp) lines.push(`bmp=${p.bmp}`);
    if (p.bmp_invert === "1") lines.push("bmp_invert=1");
    if (p.hide === "1") lines.push("hide=1");
    for (let r=0; r<8; r++) {
      if (p["row"+r]) lines.push(`row${r}=${p["row"+r]}`);
      if (p["row"+r+"_scroll"] && p["row"+r+"_scroll"] !== "normal") lines.push(`row${r}_scroll=${p["row"+r+"_scroll"]}`);
    }
  }
  for (const t of state.tokens) {
    if (!t.name) continue;
    lines.push("", "[token]", `name=${t.name}`);
    if (t.file) lines.push(`file=${t.file}`);
    if (t.cmd) lines.push(`cmd=${t.cmd}`);
    if (+t.div > 0) lines.push(`div=${t.div}`);
    if (+t.ttl > 0) lines.push(`ttl=${t.ttl}`);
  }
  return lines.join("\n") + "\n";
}

function renderGeneral() {
  const g = state.general, maxP = Math.max(1, state.pages.length);
  const pgOpts = Array.from({length:maxP}, (_,i) => `<option value="${i+1}" ${String(i+1)===g.default_page?"selected":""}>Page ${i+1}</option>`).join("");
  document.getElementById("setTopBar").innerHTML = `<label class="chk-item">Enable LCD Daemon <input type="checkbox" id="chkEnabled" ${g.enabled!=="0"?"checked":""}></label><label class="chk-item">Cycle Pages <input type="checkbox" data-gc="auto_scroll" ${g.auto_scroll==="1"?"checked":""}></label><label class="chk-item">Persist Button Changes <input type="checkbox" data-gc="save_buttons" ${g.save_buttons==="1"?"checked":""}></label><div class="chk-item"><span>128x64 1-bit .bmp</span><button type="button" class="btn" id="btnBmpPick">Upload</button><input type="file" id="bmpFileIn" accept=".bmp,image/*" class="hidden"></div>`;
  document.getElementById("genGrid").innerHTML = `<div><div class="field" style="margin-bottom:8px;"><label>Startup Page</label><select data-g="default_page">${pgOpts}</select></div><div class="field" style="margin-bottom:8px;"><label>Backlight Brightness</label><select data-g="backlight"><option value="0" ${g.backlight==="0"?"selected":""}>Off (0)</option><option value="1" ${g.backlight==="1"?"selected":""}>Low (1)</option><option value="2" ${g.backlight==="2"?"selected":""}>Medium (2)</option><option value="3" ${g.backlight==="3"?"selected":""}>High - Default (3)</option></select></div><div class="field" style="margin-bottom:8px;"><label>Display Polarity</label><select data-g="invert"><option value="1" ${g.invert==="1"?"selected":""}>Positive (Dark on bright)</option><option value="0" ${g.invert==="0"?"selected":""}>Negative (Bright on dark)</option></select></div><div class="field"><label>Screensaver (seconds)</label><input type="number" min="0" data-g="screensaver" value="${g.screensaver}"></div><div class="sub" style="margin-top:4px;font-size:12px;">&#9432; Turn off LCD and backlight after N seconds of inactivity (0 = disabled). Any front-panel button wakes the display.</div></div><div><div class="field" style="margin-bottom:8px;"><label>Contrast</label><input type="number" min="0" max="63" data-g="contrast" value="${g.contrast}"></div><div class="field" style="margin-bottom:8px;"><label>Refresh Interval (seconds)</label><input type="number" min="1" data-g="refresh" value="${g.refresh}"></div><div class="field" style="margin-bottom:8px;"><label>Marquee Scroll Step (ms)</label><input type="number" min="40" data-g="marquee_ms" value="${g.marquee_ms}"></div><div class="field"><label>Pixel Scroll</label><select data-g="pixel_scroll"><option value="1" ${g.pixel_scroll==="1"?"selected":""}>Ultra Smooth</option><option value="2" ${g.pixel_scroll==="2"?"selected":""}>Smooth</option><option value="4" ${g.pixel_scroll==="4"?"selected":""}>Medium</option><option value="6" ${g.pixel_scroll==="6"?"selected":""}>Fast (char)</option></select></div></div>`;
  document.getElementById("chkEnabled").onchange = e => { state.general.enabled = e.target.checked ? "1" : "0"; };
  document.querySelectorAll("[data-gc]").forEach(el => el.onchange = () => { state.general[el.dataset.gc] = el.checked ? "1" : "0"; drawLcd(); });
  document.querySelectorAll("[data-g]").forEach(el => el.onchange = el.oninput = () => { state.general[el.dataset.g] = el.value; drawLcd(); });
  document.getElementById("btnBmpPick").onclick = () => document.getElementById("bmpFileIn").click();
  document.getElementById("bmpFileIn").onchange = ev => {
    const f = ev.target.files[0]; if (!f) return;
    const name = f.name.replace(/[^a-zA-Z0-9._-]/g, "_").replace(/\.[^.]+$/, "") + ".bmp";
    const img = new Image();
    img.onload = () => {
      const c = document.createElement("canvas"); c.width = 128; c.height = 64;
      const cx = c.getContext("2d"); cx.fillStyle = "#fff"; cx.fillRect(0, 0, 128, 64); cx.drawImage(img, 0, 0, 128, 64);
      const d = cx.getImageData(0, 0, 128, 64).data, bmp = new Uint8Array(1086);
      bmp.set([0x42,0x4d,0x3e,0x04,0,0,0,0,0,0,0x3e,0,0,0,0x28,0,0,0,0x80,0,0,0,0x40,0,0,0,1,0,1,0,0,0,0,0,0,0,0,0,0xc4,0x0e,0,0,0xc4,0x0e,0,0,2,0,0,0,2,0,0,0,0xff,0xff,0xff,0xff,0,0,0,0xff]);
      for (let y = 0; y < 64; y++) { const sy = 63 - y; for (let x = 0; x < 128; x++) { const i = (y * 128 + x) * 4; if (d[i]*0.299 + d[i+1]*0.587 + d[i+2]*0.114 >= 128) bmp[62 + sy * 16 + (x >> 3)] |= (1 << (7 - (x & 7))); } }
      const b64 = btoa(String.fromCharCode(...bmp));
      cockpit.spawn(["sh", "-c", 'mkdir -p /etc/ix4-lcd && printf "%s" "$1" | base64 -d > "/etc/ix4-lcd/$2"', "sh", b64, name], { superuser: "try" })
        .then(() => { state.bmpCache["/etc/ix4-lcd/" + name] = bmp; if (!state.bmpFiles.includes(name)) state.bmpFiles.push(name); renderPages(); drawLcd(); toast("Uploaded " + name); })
        .catch(e => toast("Upload failed: " + e.message, true));
    };
    img.src = URL.createObjectURL(f);
  };
}

function esc(s) { return String(s||"").replace(/&/g,"&amp;").replace(/"/g,"&quot;").replace(/</g,"&lt;"); }
let lastFocusedRow = null;

function renderPages() {
  if (state.curPage >= state.pages.length) state.curPage = Math.max(0, state.pages.length - 1);
  const tabs = document.getElementById("pageTabs");
  tabs.innerHTML = state.pages.map((_, i) => `<button class="tab ${i===state.curPage?"active":""}" data-ptab="${i}">Page ${i+1}</button>`).join("") + (state.pages.length < 16 ? `<button class="tab add" id="btnAddPage">+ Add</button>` : "");
  tabs.querySelectorAll("[data-ptab]").forEach(b => b.onclick = () => { state.curPage = +b.dataset.ptab; state.simPage = state.curPage; state.tick = 0; renderPages(); drawLcd(); });
  const addB = document.getElementById("btnAddPage");
  if (addB) addB.onclick = () => { const np = { bmp:"", bmp_invert:"0", hide:"0" }; for (let r = 0; r < 8; r++) { np["row"+r] = r===0 ? "{hostname} {page}{auto}" : ""; np["row"+r+"_scroll"] = "normal"; } state.pages.push(np); state.curPage = state.pages.length - 1; state.simPage = state.curPage; renderGeneral(); renderPages(); drawLcd(); };
  const p = state.pages[state.curPage] || { bmp:"", bmp_invert:"0", hide:"0" };
  const bmpOpts = [`<option value="">None</option>`].concat(state.bmpFiles.map(f => `<option value="${esc(f)}" ${p.bmp===f?"selected":""}>${esc(f)}</option>`)).join("");
  const scModes = [["normal","Normal"],["none","None"],["once","Once"],["pingpong","Ping Pong"],["reverse","Reverse"],["reverse_once","Reverse Once"]];
  const makePair = r => `<div class="row-pair"><span>Row ${r}</span><input type="text" data-r="${r}" value="${esc(p["row"+r])}"><select data-rs="${r}">${scModes.map(([v,l]) => `<option value="${v}" ${(p["row"+r+"_scroll"]||"normal")===v?"selected":""}>${l}</option>`).join("")}</select></div>`;
  let leftCol = "", rightCol = ""; for (let r = 0; r < 4; r++) leftCol += makePair(r); for (let r = 4; r < 8; r++) rightCol += makePair(r);
  document.getElementById("pageEditor").innerHTML = `<div class="grid3"><div class="field"><label>Background BMP</label><select id="pgBmp">${bmpOpts}</select></div><label class="chk-item">Invert BMP Pixels <input type="checkbox" id="pgBmpInv" ${p.bmp_invert==="1"?"checked":""}></label><label class="chk-item">Hide Page <input type="checkbox" id="pgHide" ${p.hide==="1"?"checked":""}></label></div><div class="grid2"><div>${leftCol}</div><div>${rightCol}</div></div><div class="pg-del-row"><button type="button" class="btn neg" id="btnDelPage">Delete</button></div>`;
  document.getElementById("pgBmp").onchange = e => { p.bmp = e.target.value; drawLcd(); };
  document.getElementById("pgBmpInv").onchange = e => { p.bmp_invert = e.target.checked ? "1" : "0"; drawLcd(); };
  document.getElementById("pgHide").onchange = e => { p.hide = e.target.checked ? "1" : "0"; drawLcd(); };
  document.getElementById("btnDelPage").onclick = () => { if (state.pages.length <= 1) return toast("At least 1 page required", true); state.pages.splice(state.curPage, 1); renderGeneral(); renderPages(); drawLcd(); };
  document.querySelectorAll("[data-r]").forEach(el => { el.onfocus = () => { lastFocusedRow = el; }; el.oninput = () => { p["row"+el.dataset.r] = el.value; drawLcd(); }; });
  document.querySelectorAll("[data-rs]").forEach(el => el.onchange = () => { p["row"+el.dataset.rs+"_scroll"] = el.value; state.tick = 0; drawLcd(); });
}

function renderTokens() {
  document.getElementById("tokChips").innerHTML = "Tokens (hover for details): " + BUILTIN_TOKS.map(([k,d]) => `<span class="tok-chip" data-ins="${esc(k)}" title="${esc(d)}">${esc(k)}</span>`).join(" ") + ' <span class="tok-chip" data-ins="$(cmd)" title="Inline shell command output">$(cmd)</span>';
  document.querySelectorAll("[data-ins]").forEach(ch => ch.onclick = () => { const inp = lastFocusedRow || document.querySelector('[data-r="0"]'); if (!inp) return; const tok = ch.dataset.ins, pos = inp.selectionStart ?? inp.value.length; inp.value = inp.value.slice(0, pos) + tok + inp.value.slice(pos); inp.focus(); inp.selectionStart = inp.selectionEnd = pos + tok.length; inp.dispatchEvent(new Event("input")); });
  const body = document.getElementById("tokBody");
  if (!state.tokens.length) { body.innerHTML = '<tr><td colspan="6" class="empty-row">This section contains no values yet</td></tr>'; return; }
  body.innerHTML = state.tokens.map((t, i) => `<tr><td><input data-ti="${i}" data-tk="name" value="${esc(t.name)}"></td><td><input data-ti="${i}" data-tk="file" value="${esc(t.file)}"></td><td><input type="number" data-ti="${i}" data-tk="div" value="${esc(t.div)}"></td><td><input data-ti="${i}" data-tk="cmd" value="${esc(t.cmd)}"></td><td><input type="number" data-ti="${i}" data-tk="ttl" value="${esc(t.ttl)}"></td><td><button class="btn neg" data-tdel="${i}">&times;</button></td></tr>`).join("");
  document.querySelectorAll("[data-ti]").forEach(el => el.oninput = () => { state.tokens[+el.dataset.ti][el.dataset.tk] = el.value; });
  document.querySelectorAll("[data-tdel]").forEach(b => b.onclick = () => { state.tokens.splice(+b.dataset.tdel, 1); renderTokens(); });
}

function expandTpl(tpl, idx, tot) {
  const now = new Date(), pad = n => (n < 10 ? "0" : "") + n;
  const m = Object.assign({
    page:(idx+1)+"/"+tot, auto:state.general.auto_scroll==="1"?"*":" ",
    date:now.getFullYear()+"-"+pad(now.getMonth()+1)+"-"+pad(now.getDate()),
    time:pad(now.getHours())+":"+pad(now.getMinutes()),
    time_sec:pad(now.getHours())+":"+pad(now.getMinutes())+":"+pad(now.getSeconds()),
    hostname:"ix4-300d", ip:location.hostname||"192.168.1.100", uptime:"0h 1m",
    ram:"0/512 MB", load:"0.00 0.00 0.00", cpu_load:"  0", cpu_temp:"--",
    soc_temp:"--", board_temp:"--", bay_temp:"--", fan:"   0", flash:"--",
    mnt_used:"--", mnt_free:"--", sata:"----", raid:"None", kernel:"",
    eth0:"down", eth1:"down", eth0_ip:"None", eth1_ip:"None",
    eth0_speed:"down", eth1_speed:"down", rx_rate:"0B", tx_rate:"0B",
    hdd1_temp:"--", hdd2_temp:"--", hdd3_temp:"--", hdd4_temp:"--", smb_clients:"0"
  }, state.liveStats);
  return String(tpl||"").replace(/\{([a-zA-Z0-9_]+)\}/g, (_, k) => (k in m) ? m[k] : "["+k+"]");
}

function drawLcd() {
  const pages = state.pages.length ? state.pages : [{ row0:"{hostname} {page}{auto}" }], sel = document.getElementById("simPageSel");
  if (sel.options.length !== pages.length) sel.innerHTML = pages.map((_,i)=>`<option value="${i}">Page ${i+1} / ${pages.length}</option>`).join("");
  if (state.simPage >= pages.length) state.simPage = 0; sel.value = String(state.simPage);
  const pg = pages[state.simPage], inv = state.general.invert === "1", bl = (+state.general.backlight || 0) & 3;
  const bg = inv ? ["#18222a","#355c7d","#5c9cd6","#7ec8ff"][bl] : "#0b192c", fg = inv ? "#0b192c" : (bl === 0 ? "#2b3e50" : "#8ce0ff");
  const cv = document.getElementById("lcdCanvas"), ctx = cv.getContext("2d"); ctx.fillStyle = bg; ctx.fillRect(0, 0, 384, 192); ctx.fillStyle = fg;
  if (pg.bmp) {
    const bp = pg.bmp.startsWith("/") ? pg.bmp : "/etc/ix4-lcd/" + pg.bmp;
    if (!(bp in state.bmpCache)) { state.bmpCache[bp] = null; cockpit.spawn(["base64", bp], { superuser: "try" }).then(b64 => { const bin = atob(b64.replace(/\s+/g,"")), arr = new Uint8Array(bin.length); for (let i=0;i<bin.length;i++) arr[i]=bin.charCodeAt(i); state.bmpCache[bp] = arr; drawLcd(); }).catch(()=>{}); }
    const raw = state.bmpCache[bp];
    if (raw && raw.length >= 1086 && raw[0] === 66 && raw[1] === 77) {
      const off = raw[10]|(raw[11]<<8)|(raw[12]<<16)|(raw[13]<<24), pal0Dark = (raw[54]+raw[55]+raw[56]) < (raw[58]+raw[59]+raw[60]), binv = pg.bmp_invert === "1";
      for (let y=0; y<64; y++) { const sy = 63 - y; for (let x=0; x<128; x++) { const bit = (raw[off + sy*16 + (x>>3)] >> (7 - (x&7))) & 1; let ink = pal0Dark ? !bit : bit; if (binv) ink = !ink; if (ink) ctx.fillRect(x*3, y*3, 3, 3); } }
    }
  }
  const drawClip = (r, txt, x0, c0, c1) => { let x = x0, i = 0; while (i < txt.length && (txt[i]===" " || txt[i]==="\t")) { i++; x += 6; } for (; i < txt.length && x < c1; i++) { if (txt[i] === "\t") { x += 6; continue; } const g = FONT5X7[(txt.charCodeAt(i)>=32 && txt.charCodeAt(i)<=126) ? txt.charCodeAt(i)-32 : 0]; for (let c=0; c<5; c++, x++) if (x>=c0 && x<c1) for (let b=0; b<7; b++) if ((g[c]>>b)&1) ctx.fillRect(x*3, (r*8+b)*3, 3, 3); x++; } };
  for (let r=0; r<8; r++) { const txt = expandTpl(pg["row"+r], state.simPage, pages.length); if (txt) drawClip(r, txt, 0, 0, 128); }
  document.getElementById("simInfo").textContent = `128x64 px (3x zoom) | Polarity: ${inv?"Positive":"Negative"} | Backlight: ${bl}/3`;
}

let prevNet = null, prevCpu = null;
function pollLive() {
  const s = [
    'hostname',
    'ip -4 -o addr show br0 2>/dev/null | awk \'{print $4;exit}\' | cut -d/ -f1',
    'awk \'{u=int($1);d=int(u/86400);h=int((u%86400)/3600);m=int((u%3600)/60);print (d>0?d"d ":"")h"h "m"m"}\' /proc/uptime',
    'awk \'/MemTotal/{t=$2}/MemAvailable/{a=$2}END{printf "%d/%d MB\\n",(t-a)/1024,t/1024}\' /proc/meminfo',
    'awk \'{print $1,$2,$3}\' /proc/loadavg',
    'head -n1 /proc/stat',
    'df -h /overlay 2>/dev/null | awk \'NR==2{printf "%s/%s (%s)\\n",$3,$2,$5}\'',
    's=""; for d in a b c d; do [ -b /dev/sd$d ] && s="$s$(echo $d|tr abcd 1234)" || s="$s-"; done; echo "$s"',
    'awk \'/^md/{printf "%s:%s\\n",$1,$3;exit}\' /proc/mdstat',
    'for h in /sys/class/hwmon/hwmon*; do [ "$(cat $h/name 2>/dev/null)" = "adt7473" ] && { echo $(($(cat $h/temp1_input 2>/dev/null||echo 0)/1000)); cat $h/fan1_input 2>/dev/null||echo 0; }; done',
    'for n in eth0 eth1; do up=$(ip link show $n 2>/dev/null|grep -q LOWER_UP && echo 1 || echo 0); sp=$(cat /sys/class/net/$n/speed 2>/dev/null||echo 0); echo "$up|${sp}M"; done',
    'awk -F"[: ]+" \'/eth0:|eth1:/{rx+=$3;tx+=$11}END{print rx+0,tx+0}\' /proc/net/dev',
    'for f in /sys/class/leds/ix4-300d:sys:blue/brightness /sys/class/leds/ix4-300d:sysfail:red/brightness /sys/class/leds/ix4-300d:hdd:amber/brightness /sys/class/leds/ix4-300d:hddfail:red/brightness; do cat "$f" 2>/dev/null || echo 0; done'
  ].join('; echo "===SEP==="; ');
  cockpit.spawn(["sh", "-c", s], { superuser: "try" }).then(out => {
    const B = out.split("===SEP===").map(x => x.trim());
    if (B[0]) state.liveStats.hostname = B[0];
    if (B[1]) state.liveStats.ip = B[1];
    if (B[2]) state.liveStats.uptime = B[2];
    if (B[3]) state.liveStats.ram = B[3];
    if (B[4]) state.liveStats.load = B[4];
    if (B[5]) { const c = B[5].split(/\s+/).slice(1,8).map(Number), tot = c.reduce((a,b)=>a+b,0), idl = c[3]+(c[4]||0); if (prevCpu && tot > prevCpu.tot) { const pct = Math.min(100, Math.max(0, Math.round(100*(1-(idl-prevCpu.idl)/(tot-prevCpu.tot))))); state.liveStats.cpu_load = String(pct).padStart(3," "); } prevCpu = {tot, idl}; }
    if (B[6]) state.liveStats.flash = B[6];
    if (B[7]) state.liveStats.sata = B[7];
    state.liveStats.raid = B[8] || "None";
    if (B[9]) { const hw = B[9].split("\n"); if (hw[0]) state.liveStats.cpu_temp = hw[0]; if (hw[1]) state.liveStats.fan = hw[1].padStart(4," "); }
    const eL = (B[10]||"").split("\n"), e0 = (eL[0]||"0|0M").split("|"), e1 = (eL[1]||"0|0M").split("|");
    state.liveStats.eth0 = e0[0]==="1" ? "up" : "down"; state.liveStats.eth0_speed = e0[0]==="1" ? e0[1] : "down";
    state.liveStats.eth1 = e1[0]==="1" ? "up" : "down"; state.liveStats.eth1_speed = e1[0]==="1" ? e1[1] : "down";
    if (B[11]) { const [rx,tx] = B[11].split(" ").map(Number), now = Date.now(), fmt = b => b>=1048576?(b/1048576).toFixed(1)+"M":b>=1024?Math.round(b/1024)+"K":Math.round(b)+"B"; if (prevNet && rx >= prevNet.rx) { const dt = Math.max(0.5,(now-prevNet.t)/1000); state.liveStats.rx_rate = fmt((rx-prevNet.rx)/dt); state.liveStats.tx_rate = fmt((tx-prevNet.tx)/dt); } prevNet = {rx,tx,t:now}; }
    const L = (B[12]||"").split("\n").map(v => parseInt(v||"0",10)>0);
    const led = (id, c) => { const e = document.getElementById(id); if (e) { e.setAttribute("fill", c||"#2a2d34"); e.style.filter = c ? `drop-shadow(0 0 5px ${c})` : "none"; } };
    led("ix4_led_sys", L[1] ? "#ef4444" : (L[0] ? "#3b82f6" : null));
    led("ix4_led_hdd", L[3] ? "#ef4444" : (L[2] ? "#3b82f6" : null));
    led("ix4_led_pwr", "#ffffff");
    led("ix4_led_eth0", e0[0]==="1" ? (B[2] ? "#22c55e" : "#f59e0b") : "#ef4444");
    led("ix4_led_eth1", e1[0]==="1" ? (B[2] ? "#22c55e" : "#f59e0b") : "#ef4444");
    drawLcd();
  }).catch(() => {});
}

function init() {
  document.querySelectorAll("[data-mtab]").forEach(b => b.onclick = () => {
    document.querySelectorAll("[data-mtab]").forEach(x => x.classList.toggle("active", x===b));
    document.getElementById("paneLive").classList.toggle("hidden", b.dataset.mtab !== "live");
    document.getElementById("paneSettings").classList.toggle("hidden", b.dataset.mtab !== "settings");
  });
  const svg = [
    '<svg viewBox="0 0 820 314" width="820" height="314" style="display:block;">',
    '<rect x="2" y="2" width="816" height="310" rx="14" fill="#232528" stroke="#4a4d52" stroke-width="2"/>',
    '<rect x="18" y="18" width="784" height="278" rx="10" fill="#1b1c1f" stroke="#3c3f44" stroke-width="1.5"/>',
    '<rect x="145" y="34" width="450" height="212" rx="8" fill="#101113" stroke="#555960" stroke-width="2"/>',
    '<rect x="151" y="40" width="438" height="200" rx="5" fill="#090a0b" stroke="#2b2d31" stroke-width="1.5"/>',
    '<circle id="ix4_led_sys" cx="82" cy="78" r="5" fill="#2a2d34"/><text x="82" y="96" fill="#9aa0a6" font-size="9" text-anchor="middle">SYS</text>',
    '<circle id="ix4_led_hdd" cx="82" cy="128" r="5" fill="#2a2d34"/><text x="82" y="145" fill="#9aa0a6" font-size="9" text-anchor="middle">HDD</text>',
    '<circle id="ix4_led_pwr" cx="82" cy="176" r="5" fill="#fff"/><text x="82" y="194" fill="#9aa0a6" font-size="9" text-anchor="middle">POWER</text>',
    '<g id="ix4_btn_sel" style="cursor:pointer;"><rect x="616" y="64" width="38" height="58" rx="6" fill="#2c2f34" stroke="#6c7077"/><polygon points="635,84 627,98 643,98" fill="#cfd3da"/><text x="635" y="135" fill="#9aa0a6" font-size="9" text-anchor="middle">SELECT</text></g>',
    '<g id="ix4_btn_scr" style="cursor:pointer;"><rect x="616" y="156" width="38" height="58" rx="6" fill="#2c2f34" stroke="#6c7077"/><polygon points="635,194 627,180 643,180" fill="#cfd3da"/><text x="635" y="227" fill="#9aa0a6" font-size="9" text-anchor="middle">SCROLL</text></g>',
    '<text x="732" y="102" fill="#d0d4dc" font-weight="bold" font-style="italic" font-size="22" text-anchor="middle">lenovo</text>',
    '<text x="732" y="122" fill="#7c818a" font-size="11" text-anchor="middle">ix4-300d</text>',
    '<g id="ix4_btn_pwr" style="cursor:pointer;"><circle cx="732" cy="184" r="18" fill="#2c2f34" stroke="#6c7077" stroke-width="1.5"/><path d="M 732 174 L 732 183 M 726 178 A 8 8 0 1 0 738 178" fill="none" stroke="#cfd3da" stroke-width="1.8" stroke-linecap="round"/><text x="732" y="216" fill="#9aa0a6" font-size="9" text-anchor="middle">POWER</text></g>',
    '<circle id="ix4_led_eth0" cx="325" cy="268" r="5" fill="#ef4444"/><text x="325" y="285" fill="#9aa0a6" font-size="9" text-anchor="middle">ETH0</text>',
    '<circle id="ix4_led_eth1" cx="415" cy="268" r="5" fill="#ef4444"/><text x="415" y="285" fill="#9aa0a6" font-size="9" text-anchor="middle">ETH1</text>',
    '</svg><canvas id="lcdCanvas" width="384" height="192"></canvas>'
  ].join("");
  document.getElementById("bezelBox").innerHTML = svg;
  const sig = s => cockpit.spawn(["pkill", "-" + s, "ix4-lcd"], { superuser: "try" }).catch(()=>{});
  document.getElementById("ix4_btn_scr").onclick = () => { state.simPage = (state.simPage + 1) % Math.max(1, state.pages.length); drawLcd(); sig("USR1"); };
  document.getElementById("ix4_btn_sel").onclick = () => { state.general.backlight = String((+state.general.backlight + 1) & 3); renderGeneral(); drawLcd(); sig("USR2"); };
  document.getElementById("ix4_btn_pwr").onclick = () => { document.getElementById("pwrModal").style.display = "flex"; };
  document.getElementById("mdlCancel").onclick = () => { document.getElementById("pwrModal").style.display = "none"; };
  document.getElementById("mdlReboot").onclick = () => cockpit.spawn(["systemctl", "reboot"], { superuser: "try" });
  document.getElementById("mdlPoweroff").onclick = () => cockpit.spawn(["systemctl", "poweroff"], { superuser: "try" });
  document.getElementById("simPageSel").onchange = e => { state.simPage = +e.target.value; drawLcd(); };
  document.getElementById("simPrev").onclick = () => { const n = Math.max(1, state.pages.length); state.simPage = (state.simPage + n - 1) % n; drawLcd(); };
  document.getElementById("simNext").onclick = () => { const n = Math.max(1, state.pages.length); state.simPage = (state.simPage + 1) % n; drawLcd(); };
  document.getElementById("btnAddTok").onclick = () => { state.tokens.push({ name:"", file:"", div:"0", cmd:"", ttl:"0" }); renderTokens(); };
  document.getElementById("btnSaveApply").onclick = () => {
    const act = state.general.enabled === "0" ? "disable --now" : "enable --now";
    cockpit.file(CONF_PATH, { superuser: "try" }).replace(serializeConf())
      .then(() => cockpit.spawn(["sh", "-c", `systemctl ${act} ix4-lcd.service && [ "${state.general.enabled}" != "0" ] && systemctl restart ix4-lcd.service || true`], { superuser: "try" }))
      .then(() => toast("Saved & applied")).catch(e => toast("Save failed: " + e.message, true));
  };
  document.getElementById("btnSaveOnly").onclick = () => {
    cockpit.file(CONF_PATH, { superuser: "try" }).replace(serializeConf()).then(() => toast("Saved")).catch(e => toast("Save failed: " + e.message, true));
  };
  document.getElementById("btnReset").onclick = () => {
    cockpit.spawn(["sh", "-c", "rm -f /etc/ix4-lcd/ix4-lcd.conf && systemctl restart ix4-lcd.service"], { superuser: "try" })
      .then(() => setTimeout(loadAll, 500)).then(() => toast("Reset to defaults")).catch(e => toast("Reset failed: " + e.message, true));
  };
  loadAll(); setInterval(drawLcd, 1000); setInterval(pollLive, 3000);
}

function loadAll() {
  Promise.all([
    cockpit.file(CONF_PATH, { superuser: "try" }).read().catch(() => ""),
    cockpit.spawn(["sh", "-c", "ls -1 /etc/ix4-lcd/*.bmp 2>/dev/null | xargs -r -n1 basename"], { superuser: "try" }).catch(() => "logo.bmp"),
    cockpit.spawn(["systemctl", "is-enabled", "ix4-lcd.service"], { superuser: "try" }).catch(() => "enabled")
  ]).then(([txt, bmps, en]) => {
    state.general.enabled = (en||"").trim()==="disabled"?"0":"1";
    state.bmpFiles = bmps.trim() ? bmps.trim().split("\n") : ["logo.bmp"];
    parseConf(txt || ""); renderGeneral(); renderPages(); renderTokens(); drawLcd(); pollLive();
  });
}
window.addEventListener("DOMContentLoaded", init);
