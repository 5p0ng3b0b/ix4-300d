(function () {
  "use strict";

  function showErr(prefix, e) {
    const v = document.getElementById("view");
    if (v) v.textContent = prefix + ": " + ((e && (e.stack || e.message)) || String(e));
  }
  window.addEventListener("error", (ev) => showErr("ERROR", ev.error || ev.message));
  window.addEventListener("unhandledrejection", (ev) => showErr("REJECT", ev.reason));

  function appendChild(node, child) {
    if (child == null || child === false) return;
    if (Array.isArray(child)) {
      child.forEach((c) => appendChild(node, c));
    } else if (child instanceof Node) {
      node.appendChild(child);
    } else {
      node.appendChild(document.createTextNode(String(child)));
    }
  }

  if (!String.prototype.format) {
    String.prototype.format = function () {
      let i = 0;
      const args = arguments;
      return this.replace(/%[sd]/g, () => (i < args.length ? String(args[i++]) : ""));
    };
  }

  window._ = function _(s) { return s; };

  window.E = function E(tag, attrs) {
    const el = document.createElement(tag);
    let start = 1;
    if (attrs && typeof attrs === "object" && !(attrs instanceof Node) && !Array.isArray(attrs)) {
      start = 2;
      for (const [k, v] of Object.entries(attrs)) {
        if (v == null || v === false) continue;
        if (k === "style" && typeof v === "object") {
          Object.assign(el.style, v);
        } else if (k === "style") {
          el.style.cssText = String(v);
        } else if (k === "class" || k === "className") {
          el.className = String(v);
        } else if (typeof v === "function") {
          el.addEventListener(k.startsWith("on") ? k.slice(2).toLowerCase() : k, v);
        } else if (k === "checked" || k === "disabled" || k === "selected" || k === "readOnly" || k === "value") {
          el[k] = v;
        } else {
          el.setAttribute(k, v === true ? "" : String(v));
        }
      }
    }
    for (let i = start; i < arguments.length; i++) appendChild(el, arguments[i]);
    return el;
  };

  const modules = {
    rpc: {
      _pkgCache: null,
      declare(spec) {
        const keys = Array.isArray(spec.params) ? spec.params : [];
        return function () {
          const payload = {};
          for (let i = 0; i < keys.length; i++) {
            if (arguments[i] !== undefined) payload[keys[i]] = arguments[i];
          }
          const proc = cockpit.spawn(["/usr/libexec/volume-manager-backend", "call", spec.method], {
            superuser: "try",
            err: "message",
          });
          proc.input(JSON.stringify(payload));
          if (spec.method === "pkg_action") modules.rpc._pkgCache = null;
          if (spec.method === "packages" && modules.rpc._pkgCache) {
            return Promise.resolve(modules.rpc._pkgCache);
          }
          return proc.then((out) => {
            const parsed = out && out.trim() ? JSON.parse(out) : {};
            if (spec.method === "packages") modules.rpc._pkgCache = parsed;
            return parsed;
          });
        };
      },
    },
    uci: {
      _rows: [],
      load() {
        return modules.rpc.declare({ method: "fstab_list" })()
          .then((res) => {
            modules.uci._rows = Array.isArray(res.entries) ? res.entries : [];
          })
          .catch(() => {
            modules.uci._rows = [];
          });
      },
      sections(_cfg, type) {
        return type === "mount" ? modules.uci._rows : [];
      },
      get(_cfg, sid, opt) {
        const row = modules.uci._rows.find((r) => r[".name"] === sid);
        return row ? row[opt] : undefined;
      },
      add(_cfg, _type) {
        const sid = "fstab_new_" + Date.now() + "_" + Math.floor(Math.random() * 1000);
        modules.uci._rows.push({ ".name": sid, enabled: "1" });
        return sid;
      },
      set(_cfg, sid, opt, val) {
        const row = modules.uci._rows.find((r) => r[".name"] === sid);
        if (row) row[opt] = val;
      },
      remove(_cfg, sid) {
        modules.uci._rows = modules.uci._rows.filter((r) => r[".name"] !== sid);
      },
      save() {
        return modules.rpc.declare({ method: "fstab_save", params: ["entries"] })(modules.uci._rows);
      },
      apply() { return Promise.resolve(); },
      confirm() { return Promise.resolve(); },
    },
    dom: {
      content(node, children) {
        if (!node) return;
        node.textContent = "";
        appendChild(node, children);
      },
    },
    poll: {
      _timers: new Map(),
      add(fn, interval) {
        modules.poll.remove(fn);
        const id = window.setInterval(fn, (interval || 5) * 1000);
        modules.poll._timers.set(fn, id);
        return id;
      },
      remove(fnOrId) {
        const id = modules.poll._timers.get(fnOrId);
        if (id !== undefined) {
          window.clearInterval(id);
          modules.poll._timers.delete(fnOrId);
        } else {
          window.clearInterval(fnOrId);
        }
      },
    },
    ui: {
      showModal(title, body) {
        modules.ui.hideModal();
        const modal = E("div", { class: "modal" }, E("h3", { style: "margin-top:0" }, title), body);
        const overlay = E("div", { id: "cockpit-volmgr-modal", class: "modal-overlay" }, modal);
        document.body.appendChild(overlay);
        return modal;
      },
      hideModal() {
        const el = document.getElementById("cockpit-volmgr-modal");
        if (el) el.remove();
      },
      addNotification(title, msg, kind) {
        console.warn("[volume-manager]", msg);
        let box = document.getElementById("cockpit-volmgr-notices");
        if (!box) {
          box = E("div", { id: "cockpit-volmgr-notices", style: "margin-bottom:10px;" });
          document.body.insertBefore(box, document.body.firstChild);
        }
        const border = kind === "error" ? "#b43c3c" : (kind === "warning" ? "#c98a2e" : "#2f7ec4");
        const bar = E(
          "div",
          {
            style:
              "display:flex; justify-content:space-between; align-items:center; gap:10px; " +
              "padding:8px 12px; margin-bottom:6px; background:#222528; border:1px solid " +
              border +
              "; border-radius:4px;",
          },
          E("div", {}, title ? E("strong", { style: "margin-right:6px;" }, title) : "", msg),
          E("button", { class: "cbi-button", click() { bar.remove(); } }, "Dismiss")
        );
        box.appendChild(bar);
      },
    },
    view: {
      extend(def) {
        const root = document.getElementById("view");
        if (root) root.textContent = "Calling load()...";
        Promise.resolve(def.load ? def.load.call(def) : null)
          .then((data) => {
            if (root) root.textContent = "Calling render()...";
            return def.render.call(def, data);
          })
          .then((node) => {
            if (!root) return;
            root.textContent = "";
            if (node) root.appendChild(node);
          })
          .catch((err) => showErr("Load failed", err));
        return def;
      },
    },
  };

  window.rpc = modules.rpc;
  window.uci = modules.uci;
  window.ui = modules.ui;
  window.dom = modules.dom;
  window.poll = modules.poll;
  window.view = modules.view;

  window.L = {
    rpc: modules.rpc,
    uci: modules.uci,
    ui: modules.ui,
    dom: modules.dom,
    poll: modules.poll,
    view: modules.view,
    resolveDefault(p, def) {
      return Promise.resolve(p).catch(() => def);
    },
    require(name) {
      return Promise.resolve(modules[name] || {});
    },
  };
})();
