"use strict";

const PRESETS = [
  ["default", "Niebieski (Linux)", "#8bb2ff"],
  ["violet", "Fiolet", "#6750a4"],
  ["emerald", "Szmaragd", "#0f766e"],
  ["amber", "Bursztyn", "#e08b14"],
  ["rose", "Różany", "#d83b72"],
  ["nord", "Nord", "#5e81ac"],
  ["graphite", "Grafit", "#607080"]
];

const CATEGORIES = [
  ["", "Wszystkie", "apps"],
  ["internet", "Internet", "globe"],
  ["games", "Gry i emulatory", "gamepad"],
  ["development", "Programowanie", "code"],
  ["multimedia", "Multimedia", "play"],
  ["graphics", "Grafika", "palette"],
  ["office", "Biuro", "doc"],
  ["utility", "Narzędzia", "tool"],
  ["system", "System", "cpu"]
];

const ICONS = {
  apps: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',
  box: '<path d="M20 7l-8-4-8 4 8 4 8-4Z"/><path d="M4 7v10l8 4 8-4V7"/><path d="M12 11v10"/>',
  layers: '<path d="M12 2L2 7l10 5 10-5-10-5Z"/><path d="M2 12l10 5 10-5"/><path d="M2 17l10 5 10-5"/>',
  code: '<path d="M16 18l6-6-6-6M8 6l-6 6 6 6"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
  gamepad: '<rect x="2" y="7" width="20" height="10" rx="4"/><path d="M6 12h4M8 10v4"/><circle cx="16" cy="11" r="1" fill="currentColor"/><circle cx="18" cy="13" r="1" fill="currentColor"/>',
  play: '<rect x="3" y="5" width="18" height="14" rx="2"/><polygon points="10,9 16,12 10,15" fill="currentColor" stroke="none"/>',
  palette: '<circle cx="12" cy="12" r="9"/><circle cx="9" cy="10" r="1" fill="currentColor"/><circle cx="14" cy="9" r="1" fill="currentColor"/><circle cx="15" cy="14" r="1" fill="currentColor"/>',
  doc: '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><path d="M14 2v6h6M8 13h8M8 17h6"/>',
  tool: '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L4 17l3 3 5.3-5.3a4 4 0 0 0 5.4-5.4l-2.4 2.4-2.6-2.6Z"/>',
  cpu: '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
  archive: '<path d="M21 8v12H3V8"/><path d="M1 3h22v5H1z"/><path d="M10 12h4"/>',
  heart: '<path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1-1.1a5.5 5.5 0 0 0-7.8 7.8l1 1.1L12 21.2l7.8-7.7 1-1.1a5.5 5.5 0 0 0 0-7.8Z"/>',
  update: '<path d="M12 4v11m0 0 4-4m-4 4-4-4"/><path d="M4 20h16"/>',
  file: '<path d="M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9l-6-6Z"/><path d="M14 3v6h6"/>',
  trash: '<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/>',
  download: '<path d="M12 3v12m0 0-4-4m4 4 4-4"/><path d="M5 19h14"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M2 12h3M19 12h3M4.9 19.1L7 17M17 7l2.1-2.1"/>',
  quit: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5M21 12H9"/>',
  refresh: '<path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/>',
  shield: '<path d="M12 3l7 3v6c0 5-3.5 8.5-7 9-3.5-.5-7-4-7-9V6l7-3Z"/>'
};

function iconSvg(name, size = 18, filled = false) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("width", String(size));
  svg.setAttribute("height", String(size));
  svg.setAttribute("fill", filled ? "currentColor" : "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", "1.9");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  svg.setAttribute("aria-hidden", "true");
  svg.innerHTML = ICONS[name] || ICONS.apps;
  return svg;
}

const state = {
  page: "home",
  settingsTab: 0,
  status: null,
  settings: {
    mode: "dark",
    preset: "default",
    accent: "#8bb2ff",
    bgStyle: "glass",
    tabStyle: "pill",
    windowGradient: true,
    sidebarCollapsed: false,
    favorites: [],
    notifications: true,
    autoCheck: true,
    confirmDelete: true
  },
  catalog: [],
  collections: [],
  catalogLoading: false,
  catalogError: "",
  catalogSource: "",
  catalogCat: "",
  catalogFilter: "",
  searchSource: "winget",
  searchQuery: "",
  searchItems: [],
  searchLoading: false,
  searchError: "",
  installed: { winget: [], scoop: [], choco: [] },
  installedLoading: false,
  installedError: "",
  updates: { winget: [], scoop: [], choco: [] },
  updatesTotal: 0,
  updatesLoading: false,
  updatesError: "",
  files: [],
  filesLoading: false,
  ghRepoResult: null,
  cleanup: [],
  cleanupLoading: false,
  tasks: [],
  selfUpdate: null,
  backupDiff: null,
  lastUpdated: {},
  lastFocus: null
};

const el = (tag, attrs = {}, children = []) => {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === null || v === undefined || v === false) continue;
    if (k === "class") node.className = v;
    else if (k === "text") node.textContent = v;
    else if (k.startsWith("on") && typeof v === "function") node.addEventListener(k.slice(2), v);
    else if (k === "disabled") node.disabled = Boolean(v);
    else node.setAttribute(k, String(v));
  }
  for (const child of Array.isArray(children) ? children : [children]) {
    if (child === null || child === undefined || child === false) continue;
    node.append(typeof child === "string" ? document.createTextNode(child) : child);
  }
  return node;
};

const fmtBytes = (b) => {
  if (!b || b <= 0) return "0 B";
  const units = ["B", "KB", "MB", "GB", "TB"];
  let i = 0; let val = b;
  while (val >= 1024 && i < units.length - 1) { val /= 1024; i++; }
  return val.toFixed(i === 0 ? 0 : 1) + " " + units[i];
};

const fmtTime = (ts) => {
  if (!ts) return "";
  const d = new Date(ts * 1000);
  return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0") + ":" + String(d.getSeconds()).padStart(2, "0");
};

async function api(path, opts = {}) {
  const headers = Object.assign({ "Content-Type": "application/json" }, opts.headers || {});
  const res = await fetch(path, Object.assign({ credentials: "same-origin", headers }, opts));
  const data = await res.json().catch(() => ({ ok: false, error: "Błąd parsowania odpowiedzi" }));
  if (!res.ok) throw new Error(data.error || "Błąd HTTP " + res.status);
  return data;
}

function toast(msg, kind = "info", actionLabel = "", onAction = null) {
  const reg = document.getElementById("toast-region");
  const node = el("div", { class: "toast " + kind }, [
    el("span", { text: msg }),
    actionLabel && onAction ? el("button", { class: "btn tonal small", type: "button", text: actionLabel, onclick: () => { onAction(); node.remove(); } }) : null
  ]);
  reg.append(node);
  setTimeout(() => node.remove(), kind === "error" ? 5500 : 3200);
}

function applyTheme() {
  const m = state.settings.mode || "dark";
  const dark = m === "dark" || (m === "auto" && window.matchMedia("(prefers-color-scheme: dark)").matches);
  document.documentElement.setAttribute("data-theme", dark ? "dark" : "light");
  document.documentElement.setAttribute("data-preset", state.settings.preset || "default");
  document.documentElement.setAttribute("data-bg", state.settings.bgStyle || "glass");
  document.documentElement.setAttribute("data-tabs", state.settings.tabStyle || "pill");
  document.documentElement.setAttribute("data-gradient", state.settings.windowGradient === false ? "off" : "on");
  document.getElementById("sidebar").classList.toggle("collapsed", !!state.settings.sidebarCollapsed);
  requestAnimationFrame(updateTabIndicator);
}

function updateTabIndicator() {
  const tabPage = state.page === "search" ? "catalog"
    : (state.page === "files" || state.page === "cleanup" || state.page === "favorites") ? "installed"
    : state.page;
  document.querySelectorAll(".tab-item").forEach(b => b.classList.toggle("active", b.dataset.tab === tabPage));
  document.getElementById("settings-btn").classList.toggle("active", state.page === "settings");
  const active = document.querySelector(".tab-item.active");
  const ind = document.getElementById("tab-indicator");
  if (!active || !ind || active.offsetWidth === 0) {
    if (ind) ind.style.opacity = "0";
    return;
  }
  ind.style.opacity = "1";
  const tabStyle = state.settings.tabStyle || "pill";
  const x = tabStyle === "underline" ? active.offsetLeft + 10 : active.offsetLeft;
  const w = tabStyle === "underline" ? Math.max(18, active.offsetWidth - 20) : active.offsetWidth;
  ind.style.transform = `translateX(${x - 4}px)`;
  ind.style.width = `${w}px`;
}

function sumGroups(g) {
  return (g.winget?.length || 0) + (g.scoop?.length || 0) + (g.choco?.length || 0);
}

function isFav(item) {
  return (state.settings.favorites || []).includes(item.source + ":" + item.id);
}

function toggleFav(item) {
  const k = item.source + ":" + item.id;
  const cur = (state.settings.favorites || []).slice();
  const idx = cur.indexOf(k);
  if (idx >= 0) { cur.splice(idx, 1); toast("Usunięto z ulubionych: " + item.name); }
  else { cur.push(k); toast("Dodano do ulubionych: " + item.name); }
  saveSettings({ favorites: cur });
}

function go(page, opts = {}) {
  state.page = page;
  if (opts.src !== undefined) state.catalogSource = opts.src;
  if (opts.cat !== undefined) state.catalogCat = opts.cat;
  closeMobileSidebar();
  if (page === "installed" && sumGroups(state.installed) === 0 && !state.installedLoading) loadInstalled();
  if (page === "updates" && state.updatesTotal === 0 && !state.updatesLoading) loadUpdates();
  if (page === "files" && state.files.length === 0 && !state.filesLoading) loadFiles();
  if (page === "cleanup" && state.cleanup.length === 0 && !state.cleanupLoading) loadCleanup();
  renderAll();
  document.getElementById("main-panel").scrollTop = 0;
}

function closeMobileSidebar() {
  document.getElementById("sidebar").classList.remove("open");
  document.getElementById("sidebar-backdrop").classList.add("hidden");
  document.getElementById("menu-toggle").setAttribute("aria-expanded", "false");
}

function toggleDrawer(force) {
  const drawer = document.getElementById("downloads-drawer");
  const open = force !== undefined ? force : drawer.classList.contains("hidden");
  drawer.classList.toggle("hidden", !open);
  document.getElementById("downloads-btn").setAttribute("aria-expanded", String(open));
  if (open) renderTasks();
}

function openModal(title, bodyNodes, footNodes = []) {
  state.lastFocus = document.activeElement;
  document.getElementById("modal-title").textContent = title;
  document.getElementById("modal-body").replaceChildren(...(Array.isArray(bodyNodes) ? bodyNodes : [bodyNodes]));
  document.getElementById("modal-foot").replaceChildren(...(Array.isArray(footNodes) ? footNodes : [footNodes]));
  document.getElementById("modal-overlay").classList.remove("hidden");
  document.getElementById("modal-close").focus();
}

function closeModal() {
  document.getElementById("modal-overlay").classList.add("hidden");
  if (state.lastFocus && typeof state.lastFocus.focus === "function") state.lastFocus.focus();
}

function copyText(txt) {
  if (navigator.clipboard?.writeText) {
    navigator.clipboard.writeText(txt).then(() => toast("Skopiowano: " + txt)).catch(() => toast("Nie udało się skopiować", "error"));
  } else {
    toast("Schowek niedostępny", "error");
  }
}

async function enqueueTask(payload) {
  try {
    await api("/api/tasks", { method: "POST", body: JSON.stringify(payload) });
    toast("Dodano do kolejki: " + (payload.name || payload.id), "info", "Pokaż", () => toggleDrawer(true));
    await loadTasks();
  } catch (err) {
    toast(err.message, "error");
  }
}

async function loadStatus() {
  try {
    state.status = await api("/api/status");
    const verShort = String(state.status.version || "1.0").split(".").slice(0, 2).join(".");
    document.getElementById("brand-ver").textContent = verShort;
    document.getElementById("status-ver").textContent = "KStore Windows " + state.status.version;
    renderStatusBar();
  } catch (_) {}
}

async function loadSettings() {
  try {
    const s = await api("/api/settings");
    state.settings = Object.assign({}, state.settings, s);
    applyTheme();
  } catch (_) {}
}

async function saveSettings(patch) {
  state.settings = Object.assign({}, state.settings, patch);
  applyTheme();
  renderAll();
  try {
    await api("/api/settings", { method: "POST", body: JSON.stringify(state.settings) });
  } catch (err) {
    toast("Nie zapisano ustawień: " + err.message, "error");
  }
}

async function loadCatalog(withInstalled = true) {
  state.catalogLoading = true;
  state.catalogError = "";
  document.getElementById("refresh-btn").classList.add("spinning");
  renderAll();
  try {
    const data = await api("/api/catalog?installed=" + (withInstalled ? "1" : "0"));
    state.catalog = data.items || [];
    state.collections = data.collections || [];
    state.lastUpdated.catalog = data.updatedAt || Math.floor(Date.now() / 1000);
    document.getElementById("brand-sub").textContent = state.catalog.length + " aplikacji";
  } catch (err) {
    state.catalogError = err.message;
  } finally {
    state.catalogLoading = false;
    document.getElementById("refresh-btn").classList.remove("spinning");
    renderAll();
  }
}

async function runSearch(query = state.searchQuery, source = state.searchSource) {
  state.searchQuery = query.trim();
  state.searchSource = source;
  if (!state.searchQuery) { state.searchItems = []; state.searchError = ""; renderAll(); return; }
  state.searchLoading = true;
  state.searchError = "";
  renderAll();
  try {
    const data = await api(`/api/search?source=${encodeURIComponent(source)}&q=${encodeURIComponent(state.searchQuery)}`);
    state.searchItems = data.items || [];
    state.searchError = data.error || "";
  } catch (err) {
    state.searchError = err.message;
    state.searchItems = [];
  } finally {
    state.searchLoading = false;
    renderAll();
  }
}

async function loadInstalled() {
  state.installedLoading = true;
  state.installedError = "";
  renderAll();
  try {
    const data = await api("/api/installed");
    state.installed = data.groups || { winget: [], scoop: [], choco: [] };
  } catch (err) {
    state.installedError = err.message;
  } finally {
    state.installedLoading = false;
    renderAll();
  }
}

async function loadUpdates() {
  state.updatesLoading = true;
  state.updatesError = "";
  renderAll();
  try {
    const data = await api("/api/updates");
    state.updates = data.groups || { winget: [], scoop: [], choco: [] };
    state.updatesTotal = data.total || 0;
    const badge = document.getElementById("tab-upd-badge");
    badge.textContent = String(state.updatesTotal);
    badge.classList.toggle("hidden", state.updatesTotal === 0);
  } catch (err) {
    state.updatesError = err.message;
  } finally {
    state.updatesLoading = false;
    renderAll();
  }
}

async function loadFiles() {
  state.filesLoading = true;
  renderAll();
  try {
    const data = await api("/api/files");
    state.files = data.items || [];
  } finally {
    state.filesLoading = false;
    renderAll();
  }
}

async function loadCleanup() {
  state.cleanupLoading = true;
  renderAll();
  try {
    const data = await api("/api/cleanup");
    state.cleanup = data.entries || [];
  } finally {
    state.cleanupLoading = false;
    renderAll();
  }
}

async function loadTasks() {
  try {
    const data = await api("/api/tasks");
    state.tasks = data.tasks || [];
    const active = state.tasks.filter(t => t.status === "running" || t.status === "queued");
    const badge = document.getElementById("tasks-badge");
    badge.textContent = String(active.length);
    badge.classList.toggle("hidden", active.length === 0);
    const stTask = document.getElementById("status-active-task");
    if (active.length) {
      const t = active[0];
      const pct = t.progress >= 0 ? "  ·  " + Math.round(t.progress * 100) + "%" : "";
      stTask.textContent = t.label + pct;
      stTask.classList.remove("hidden");
    } else {
      stTask.classList.add("hidden");
    }
    if (!document.getElementById("downloads-drawer").classList.contains("hidden")) renderTasks();
  } catch (_) {}
}

async function openDetails(item) {
  openModal(item.name || item.id, el("div", { class: "state-box" }, [
    el("div", { class: "spinner" }),
    el("p", { text: "Pobieram szczegóły pakietu..." })
  ]), [el("button", { class: "btn tonal", type: "button", text: "Zamknij", onclick: closeModal })]);
  try {
    const d = await api(`/api/details?source=${encodeURIComponent(item.source)}&id=${encodeURIComponent(item.id)}`);
    const kv = el("div", { class: "detail-kv" });
    for (const pair of (d.fields || [])) {
      kv.append(el("div", { class: "detail-k", text: pair[0] }), el("div", { text: pair[1] }));
    }
    const content = [
      el("div", { class: "chips-bar", style: "justify-content:flex-start;margin:0" }, [
        el("span", { class: "source-badge " + item.source, text: item.source }),
        item.installed ? el("span", { class: "source-badge installed", text: "Zainstalowane" }) : null
      ]),
      d.summary ? el("p", { text: d.summary }) : el("p", { class: "muted", text: "Brak dodatkowego opisu dla tego pakietu." }),
      (d.fields || []).length ? kv : null,
      d.command ? el("div", { class: "mono-box", text: d.command }) : null
    ];
    if (item.source === "github" && Array.isArray(d.assets) && d.assets.length > 0) {
      content.push(el("strong", { text: "Pliki instalacyjne Windows" }));
      const stack = el("div", { class: "list-stack" });
      for (const a of d.assets) {
        stack.append(el("div", { class: "row-card" }, [
          el("div", { class: "row-main" }, [el("div", { class: "row-title", text: a.name }), el("div", { class: "row-sub", text: a.kind.toUpperCase() + " · " + fmtBytes(a.size) })]),
          el("button", { class: "btn small", type: "button", text: "Pobierz", onclick: () => { closeModal(); enqueueTask({ source: "github", action: "asset", id: item.id, name: a.name, asset: a.name }); } })
        ]));
      }
      content.push(stack);
    }
    const foot = [
      el("button", { class: "btn outlined", type: "button", text: isFav(item) ? "Usuń z ulubionych" : "Dodaj do ulubionych", onclick: () => { toggleFav(item); closeModal(); } }),
      d.command ? el("button", { class: "btn tonal", type: "button", text: "Kopiuj komendę", onclick: () => copyText(d.command) }) : null,
      d.homepage ? el("button", { class: "btn tonal", type: "button", text: "Strona", onclick: () => api("/api/open-url", { method: "POST", body: JSON.stringify({ url: d.homepage }) }) }) : null,
      item.installed
        ? el("button", { class: "btn danger", type: "button", text: "Odinstaluj", onclick: () => { closeModal(); enqueueTask({ source: item.source, action: "remove", id: item.id, name: item.name }); } })
        : el("button", { class: "btn", type: "button", text: "Zainstaluj", onclick: () => { closeModal(); enqueueTask({ source: item.source, action: "install", id: item.id, name: item.name }); } })
    ];
    openModal(d.name || item.name || item.id, content, foot);
  } catch (err) {
    openModal(item.name || item.id, el("div", { class: "state-box" }, [
      el("h3", { text: "Nie udało się pobrać szczegółów" }),
      el("p", { text: err.message })
    ]), [el("button", { class: "btn tonal", type: "button", text: "Zamknij", onclick: closeModal })]);
  }
}

function renderSidebar() {
  const nav = document.getElementById("sidebar-nav");
  const catCounts = {};
  state.catalog.forEach(it => (it.cats || []).forEach(c => { catCounts[c] = (catCounts[c] || 0) + 1; }));
  const favCount = (state.settings.favorites || []).length;
  const instCount = sumGroups(state.installed);
  const activeTasks = state.tasks.filter(t => t.status === "running" || t.status === "queued").length;

  const sections = [
    {
      title: "Źródła",
      items: [
        { lbl: "Wszystkie", icon: "apps", cnt: state.catalog.length, active: state.page === "catalog" && !state.catalogSource && !state.catalogCat, fn: () => go("catalog", { src: "", cat: "" }) },
        { lbl: "winget", icon: "box", cnt: state.catalog.filter(x => x.source === "winget").length, active: state.page === "catalog" && state.catalogSource === "winget", fn: () => go("catalog", { src: "winget", cat: "" }) },
        { lbl: "Scoop", icon: "layers", active: state.page === "search" && state.searchSource === "scoop", fn: () => { state.searchSource = "scoop"; go("search"); } },
        { lbl: "Chocolatey", icon: "archive", active: state.page === "search" && state.searchSource === "choco", fn: () => { state.searchSource = "choco"; go("search"); } },
        { lbl: "GitHub", icon: "code", active: state.page === "search" && state.searchSource === "github", fn: () => { state.searchSource = "github"; go("search"); } }
      ]
    },
    {
      title: "Kategorie",
      items: CATEGORIES.slice(1).map(([k, lbl, ic]) => ({
        lbl, icon: ic, cnt: catCounts[k] || undefined,
        active: state.page === "catalog" && state.catalogCat === k,
        fn: () => go("catalog", { src: "", cat: k })
      }))
    },
    {
      title: "Biblioteka",
      items: [
        { lbl: "Zestawy", icon: "archive", cnt: state.collections.length || undefined, active: state.page === "collections", fn: () => go("collections") },
        { lbl: "Ulubione", icon: "heart", cnt: favCount || undefined, active: state.page === "favorites", fn: () => go("favorites") },
        { lbl: "Zainstalowane", icon: "apps", cnt: instCount || undefined, active: state.page === "installed", fn: () => go("installed") },
        { lbl: "Aktualizacje", icon: "update", cnt: state.updatesTotal || undefined, alert: state.updatesTotal > 0, active: state.page === "updates", fn: () => go("updates") },
        { lbl: "Z pliku / GitHub", icon: "file", cnt: state.files.length || undefined, active: state.page === "files", fn: () => go("files") }
      ]
    },
    {
      title: "System",
      items: [
        { lbl: "Porządki", icon: "trash", active: state.page === "cleanup", fn: () => go("cleanup") },
        { lbl: "Pobieranie", icon: "download", cnt: activeTasks || undefined, alert: activeTasks > 0, active: false, fn: () => toggleDrawer() },
        { lbl: "Ustawienia", icon: "settings", active: state.page === "settings", fn: () => go("settings") },
        { lbl: "Zamknij KStore", icon: "quit", active: false, fn: async () => { try { await api("/api/quit", { method: "POST" }); } catch (_) {} window.close(); } }
      ]
    }
  ];

  const nodes = [];
  for (const sec of sections) {
    nodes.push(el("div", { class: "sb-section-label" }, [el("span", { text: sec.title })]));
    for (const it of sec.items) {
      nodes.push(el("button", {
        class: "sb-item" + (it.active ? " active" : ""),
        type: "button",
        title: it.lbl,
        onclick: it.fn
      }, [
        iconSvg(it.icon, 18, it.active),
        el("span", { class: "sb-label", text: it.lbl }),
        it.cnt ? el("span", { class: "sb-count" + (it.alert ? " alert" : ""), text: String(it.cnt) }) : null
      ]));
    }
  }
  nav.replaceChildren(...nodes);
}

function renderStatusBar() {
  const box = document.getElementById("status-dots");
  if (!state.status) return;
  const m = state.status.managers || {};
  box.replaceChildren(
    el("span", { class: "st-item" }, [el("span", { class: "st-dot" + (m.winget ? " on" : "") }), el("span", { text: "winget" })]),
    el("span", { class: "st-item" }, [el("span", { class: "st-dot" + (m.scoop ? " on" : "") }), el("span", { text: "Scoop" })]),
    el("span", { class: "st-item" }, [el("span", { class: "st-dot" + (m.choco ? " on" : "") }), el("span", { text: "choco" })]),
    el("span", { class: "st-item" }, [el("span", { class: "st-dot on" }), el("span", { text: "GitHub" })]),
    el("span", { class: "st-go", text: "Go" })
  );
}

function renderSourceChips() {
  const bar = document.getElementById("source-chips-bar");
  const show = state.page === "search";
  bar.classList.toggle("hidden", !show);
  if (!show) return;
  bar.replaceChildren(...[
    ["winget", "winget", "box"],
    ["scoop", "Scoop", "layers"],
    ["choco", "Chocolatey", "archive"],
    ["github", "GitHub", "code"]
  ].map(([src, lbl, ic]) => el("button", {
    class: "chip" + (state.searchSource === src ? " active" : ""),
    type: "button",
    onclick: () => runSearch(state.searchQuery, src)
  }, [iconSvg(ic, 14), el("span", { text: lbl })])));
}

function appCard(item) {
  const letter = (item.name || item.id || "?").slice(0, 2).toUpperCase();
  const fav = isFav(item);
  return el("article", { class: "app-card" }, [
    el("div", { class: "card-head" }, [
      el("div", { class: "app-avatar", text: letter, "aria-hidden": "true" }),
      el("div", { class: "card-meta" }, [
        el("button", { class: "card-title-btn", type: "button", text: item.name || item.id, onclick: () => openDetails(item) }),
        el("div", { class: "card-summary", text: item.summary || item.id })
      ]),
      el("button", {
        class: "fav-btn" + (fav ? " active" : ""),
        type: "button",
        "aria-label": fav ? "Usuń z ulubionych" : "Dodaj do ulubionych",
        onclick: () => toggleFav(item)
      }, [iconSvg("heart", 16, fav)])
    ]),
    el("div", { class: "card-foot" }, [
      el("span", { class: "source-badge " + (item.installed ? "installed" : item.source), text: item.installed ? "Zainstalowane" : item.source }),
      item.installed
        ? el("button", { class: "btn tonal small", type: "button", text: "Usuń", onclick: () => enqueueTask({ source: item.source, action: "remove", id: item.id, name: item.name }) })
        : el("button", { class: "btn small", type: "button", text: "Zainstaluj", onclick: () => enqueueTask({ source: item.source, action: "install", id: item.id, name: item.name }) })
    ])
  ]);
}

function shelf(title, icon, items, onMore) {
  if (!items.length) return null;
  return el("section", {}, [
    el("div", { class: "shelf-head" }, [
      el("h2", { class: "shelf-title" }, [iconSvg(icon, 19, true), el("span", { text: title })]),
      onMore ? el("button", { class: "btn text small", type: "button", text: "Pokaż wszystko", onclick: onMore }) : null
    ]),
    el("div", { class: "shelf-row" }, items.map(appCard))
  ]);
}

function renderHome() {
  const nodes = [];
  if (state.status && !state.status.native) {
    nodes.push(el("div", { class: "banner-card notice" }, [
      el("div", { class: "banner-left" }, [
        iconSvg("shield", 22),
        el("div", {}, [
          el("div", { class: "banner-title", text: "Podgląd poza Windows" }),
          el("div", { class: "banner-sub", text: "Interfejs, katalog, ulubione i wyszukiwanie GitHub działają. Operacje winget/Scoop/choco i czyszczenie działają w pliku .exe na Windows 10/11." })
        ])
      ])
    ]));
  }
  if (state.selfUpdate?.hasUpdate) {
    nodes.push(el("div", { class: "banner-card" }, [
      el("div", { class: "banner-left" }, [
        iconSvg("update", 24),
        el("div", {}, [
          el("div", { class: "banner-title", text: "Dostępny KStore Windows " + state.selfUpdate.latest }),
          el("div", { class: "banner-sub", text: "Weryfikacja SHA-256 i automatyczna podmiana pliku .exe" })
        ])
      ]),
      el("button", { class: "btn", type: "button", text: "Zaktualizuj teraz", onclick: () => enqueueTask({ source: "kstore", action: "selfupdate", id: "self", name: "KStore Windows " + state.selfUpdate.latest }) })
    ]));
  }

  // Pasek podsumowania realnych danych jak w Linux HomeView.qml
  nodes.push(el("div", { class: "summary-strip" }, [
    el("div", { class: "summary-tiles" }, [
      el("button", { class: "summary-tile", type: "button", onclick: () => go("catalog", { src: "", cat: "" }) }, [
        iconSvg("apps", 20),
        el("div", {}, [el("div", { class: "summary-num", text: String(state.catalog.length) }), el("div", { class: "summary-lbl", text: "Katalog" })])
      ]),
      el("button", { class: "summary-tile", type: "button", onclick: () => go("installed") }, [
        iconSvg("box", 20),
        el("div", {}, [el("div", { class: "summary-num", text: String(sumGroups(state.installed)) }), el("div", { class: "summary-lbl", text: "Zainstalowane" })])
      ]),
      el("button", { class: "summary-tile" + (state.updatesTotal > 0 ? " alert" : ""), type: "button", onclick: () => go("updates") }, [
        iconSvg("update", 20),
        el("div", {}, [el("div", { class: "summary-num", text: String(state.updatesTotal) }), el("div", { class: "summary-lbl", text: "Aktualizacje" })])
      ]),
      el("button", { class: "summary-tile", type: "button", onclick: () => go("collections") }, [
        iconSvg("archive", 20),
        el("div", {}, [el("div", { class: "summary-num", text: String(state.collections.length) }), el("div", { class: "summary-lbl", text: "Zestawy" })])
      ])
    ]),
    el("div", { class: "summary-refresh" }, [
      state.lastUpdated.catalog ? el("span", { text: fmtTime(state.lastUpdated.catalog) }) : null,
      el("button", { class: "btn tonal small", type: "button", onclick: () => { loadStatus(); loadCatalog(true); } }, [iconSvg("refresh", 14), el("span", { text: "Odśwież" })])
    ])
  ]));

  // Baner zestawów startowych jak w Linux HomeView.qml
  nodes.push(el("div", { class: "banner-card secondary" }, [
    el("div", { class: "banner-left" }, [
      iconSvg("archive", 24, true),
      el("div", {}, [
        el("div", { class: "banner-title", text: "Zestawy startowe" }),
        el("div", { class: "banner-sub", text: "Niezbędnik Windows · BeamMP i Mody · Emulatory · Programista · Twórca · Narzędzia" })
      ])
    ]),
    el("button", { class: "btn", type: "button", text: "Otwórz zestawy", onclick: () => go("collections") })
  ]));

  const favItems = state.catalog.filter(isFav);
  if (favItems.length) nodes.push(shelf("Ulubione", "heart", favItems, () => go("favorites")));

  if (state.catalogLoading && !state.catalog.length) {
    nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Wczytuję katalog Windows..." })]));
  } else if (state.catalogError) {
    nodes.push(el("div", { class: "state-box" }, [
      el("h3", { text: "Nie udało się wczytać katalogu" }),
      el("p", { text: state.catalogError }),
      el("button", { class: "btn tonal", type: "button", text: "Ponów", onclick: () => loadCatalog(true) })
    ]));
  } else {
    nodes.push(shelf("Popularne na Windows", "apps", state.catalog.slice(0, 12), () => go("catalog", { src: "", cat: "" })));
    nodes.push(shelf("Gry i emulatory", "gamepad", state.catalog.filter(x => (x.cats || []).includes("games")), () => go("catalog", { src: "", cat: "games" })));
    nodes.push(shelf("Programowanie", "code", state.catalog.filter(x => (x.cats || []).includes("development")), () => go("catalog", { src: "", cat: "development" })));
    nodes.push(shelf("Multimedia i grafika", "play", state.catalog.filter(x => (x.cats || []).some(c => c === "multimedia" || c === "graphics")), () => go("catalog", { src: "", cat: "multimedia" })));
  }
  return nodes;
}

function renderCatalogGrid() {
  const filter = state.catalogFilter.trim().toLowerCase();
  const list = state.catalog.filter(it => {
    if (state.catalogSource && it.source !== state.catalogSource) return false;
    if (state.catalogCat && !(it.cats || []).includes(state.catalogCat)) return false;
    if (filter && !((it.name + " " + it.id + " " + (it.summary || "")).toLowerCase().includes(filter))) return false;
    return true;
  });
  return list.length === 0
    ? el("div", { class: "state-box" }, [
        el("h3", { text: "Brak pasujących aplikacji" }),
        el("p", { text: "Użyj wyszukiwarki w górnym pasku, aby przeszukać winget, Scoop, Chocolatey albo GitHub." })
      ])
    : el("div", { class: "app-grid" }, list.map(appCard));
}

function renderCatalog() {
  const gridWrap = el("div", { id: "catalog-grid-wrap" }, [renderCatalogGrid()]);
  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [
        el("h1", { text: state.catalogCat ? (CATEGORIES.find(c => c[0] === state.catalogCat)?.[1] || "Katalog") : "Wszystkie aplikacje" }),
        el("p", { text: "Katalog Windows z instalacją przez winget." })
      ])
    ]),
    el("div", { class: "chips-bar", style: "justify-content:flex-start;margin:0" }, CATEGORIES.map(([k, lbl, ic]) =>
      el("button", { class: "chip" + (state.catalogCat === k ? " active" : ""), type: "button", onclick: () => { state.catalogCat = k; renderAll(); } }, [iconSvg(ic, 14), el("span", { text: lbl })])
    )),
    el("div", { class: "input-row" }, [
      el("label", { class: "sr-only", for: "cat-filter" }, "Filtruj katalog"),
      el("input", {
        id: "cat-filter", class: "text-input", type: "search", placeholder: "Filtruj na żywo...", value: state.catalogFilter,
        oninput: (e) => { state.catalogFilter = e.target.value; gridWrap.replaceChildren(renderCatalogGrid()); }
      })
    ]),
    gridWrap
  ];
}

function renderCollections() {
  return [
    el("div", { class: "page-head" }, [el("div", {}, [el("h1", { text: "Zestawy startowe" }), el("p", { text: "Gotowe kolekcje aplikacji na Windows." })])]),
    ...state.collections.map(col => el("section", { class: "collection-card" }, [
      el("div", { class: "shelf-head", style: "margin:0" }, [
        el("div", {}, [el("h3", { text: col.title }), el("p", { text: col.subtitle })]),
        el("button", {
          class: "btn tonal small", type: "button", text: "Zainstaluj brakujące",
          onclick: () => {
            const missing = col.items.filter(x => !x.installed);
            if (!missing.length) { toast("Wszystkie programy z zestawu są zainstalowane"); return; }
            missing.forEach(x => enqueueTask({ source: x.source, action: "install", id: x.id, name: x.name }));
          }
        })
      ]),
      el("div", { class: "chips-bar", style: "justify-content:flex-start;margin:0" }, col.items.map(it =>
        el("button", { class: "chip" + (it.installed ? " active" : ""), type: "button", text: it.name, onclick: () => openDetails(it) })
      ))
    ]))
  ];
}

function renderFavorites() {
  const list = state.catalog.filter(isFav);
  return [
    el("div", { class: "page-head" }, [el("div", {}, [el("h1", { text: "Ulubione aplikacje" }), el("p", { text: "Zapisane w ustawieniach KStore i dołączane do kopii zapasowej." })])]),
    list.length === 0
      ? el("div", { class: "state-box" }, [el("h3", { text: "Brak ulubionych" }), el("p", { text: "Kliknij serduszko na dowolnej karcie, aby dodać aplikację do tej listy." })])
      : el("div", { class: "app-grid" }, list.map(appCard))
  ];
}

function renderSearch() {
  return [
    el("div", { class: "page-head" }, [el("div", {}, [el("h1", { text: state.searchQuery ? `Wyniki dla „${state.searchQuery}”` : "Wyszukiwarka" }), el("p", { text: "Wybierz źródło na chipach powyżej (winget, Scoop, Chocolatey, GitHub)." })])]),
    state.searchLoading
      ? el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: `Szukam w ${state.searchSource}...` })])
      : state.searchError
        ? el("div", { class: "state-box" }, [el("h3", { text: "Błąd wyszukiwania" }), el("p", { text: state.searchError }), el("button", { class: "btn tonal", type: "button", text: "Ponów", onclick: () => runSearch() })])
        : !state.searchQuery
          ? el("div", { class: "state-box" }, [el("h3", { text: "Wpisz nazwę programu" }), el("p", { text: "Naciśnij Ctrl+K, wpisz frazę i zatwierdź Enterem." })])
          : state.searchItems.length === 0
            ? el("div", { class: "state-box" }, [el("h3", { text: "Nic nie znaleziono" }), el("p", { text: "Spróbuj przełączyć źródło na chipach powyżej." })])
            : el("div", { class: "app-grid" }, state.searchItems.map(appCard))
  ];
}

function renderInstalled() {
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Biblioteka" }), el("p", { text: "Programy zainstalowane przez winget, Scoop i Chocolatey." })]),
      el("button", { class: "btn tonal", type: "button", disabled: state.installedLoading, onclick: loadInstalled }, [iconSvg("refresh", 15), el("span", { text: "Odśwież" })])
    ])
  ];
  if (state.installedLoading) { nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Odczytuję zainstalowane pakiety..." })])); return nodes; }
  if (sumGroups(state.installed) === 0) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Brak wykrytych pakietów" }), el("p", { text: "Na Windows lista wczytuje się z winget, Scoop i Chocolatey." })]));
    return nodes;
  }
  for (const [src, lbl] of [["winget", "winget"], ["scoop", "Scoop"], ["choco", "Chocolatey"]]) {
    const list = state.installed[src] || [];
    if (!list.length) continue;
    nodes.push(el("section", {}, [
      el("h2", { class: "shelf-title", style: "margin-bottom:10px", text: `${lbl} (${list.length})` }),
      el("div", { class: "list-stack" }, list.slice(0, 120).map(it => el("div", { class: "row-card" }, [
        el("div", { class: "row-main" }, [el("div", { class: "row-title", text: it.name }), el("div", { class: "row-sub", text: `${it.id}${it.version ? " · " + it.version : ""}` })]),
        el("div", { class: "row-actions" }, [
          el("button", { class: "btn text small", type: "button", text: "Szczegóły", onclick: () => openDetails(it) }),
          el("button", { class: "btn tonal small", type: "button", text: "Usuń", onclick: () => enqueueTask({ source: src, action: "remove", id: it.id, name: it.name }) })
        ])
      ])))
    ]));
  }
  return nodes;
}

function renderUpdates() {
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: state.updatesTotal ? `Dostępne aktualizacje: ${state.updatesTotal}` : "Wszystko aktualne" }), el("p", { text: "Sprawdzanie winget, Scoop i Chocolatey równolegle." })]),
      el("div", { class: "row-actions" }, [
        el("button", { class: "btn tonal", type: "button", disabled: state.updatesLoading, onclick: loadUpdates }, [iconSvg("refresh", 15), el("span", { text: "Sprawdź ponownie" })]),
        state.updatesTotal > 0 ? el("button", {
          class: "btn", type: "button", text: "Aktualizuj wszystko",
          onclick: () => ["winget", "scoop", "choco"].forEach(s => { if ((state.updates[s] || []).length) enqueueTask({ source: s, action: "updateall", id: s, name: s }); })
        }) : null
      ])
    ])
  ];
  if (state.updatesLoading) { nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Sprawdzam aktualizacje..." })])); return nodes; }
  if (state.updatesTotal === 0) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Brak aktualizacji" }), el("p", { text: "Wszystkie wykryte pakiety są aktualne lub menedżery Windows nie są dostępne w tym środowisku." })]));
    return nodes;
  }
  for (const [src, lbl] of [["winget", "winget"], ["scoop", "Scoop"], ["choco", "Chocolatey"]]) {
    const list = state.updates[src] || [];
    if (!list.length) continue;
    nodes.push(el("section", {}, [
      el("div", { class: "shelf-head" }, [
        el("h2", { class: "shelf-title", text: `${lbl} (${list.length})` }),
        el("button", { class: "btn tonal small", type: "button", text: "Aktualizuj źródło", onclick: () => enqueueTask({ source: src, action: "updateall", id: src, name: lbl }) })
      ]),
      el("div", { class: "list-stack" }, list.map(it => el("div", { class: "row-card" }, [
        el("div", { class: "row-main" }, [el("div", { class: "row-title", text: it.name }), el("div", { class: "row-sub", text: `${it.oldVersion || "?"} -> ${it.version || "?"}` })]),
        el("button", { class: "btn small", type: "button", text: "Aktualizuj", onclick: () => enqueueTask({ source: src, action: "update", id: it.id, name: it.name }) })
      ])))
    ]));
  }
  return nodes;
}

function renderFiles() {
  const ghInput = el("input", { id: "gh-repo-input", class: "text-input", type: "text", placeholder: "wlasciciel/repozytorium lub link GitHub" });
  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Z pliku / GitHuba" }), el("p", { text: "Obsługa .exe, .msi, .msix, .appx oraz archiwów .zip." })]),
      el("div", { class: "row-actions" }, [
        el("button", { class: "btn tonal", type: "button", text: "Wybierz plik...", onclick: async () => {
          const res = await api("/api/files/pick", { method: "POST" });
          if (res.ok && res.path) enqueueTask({ source: "file", action: "install", id: res.path, name: res.path.split(/[\\/]/).pop() });
          else if (res.error) toast(res.error, "error");
        } }),
        el("button", { class: "btn outlined", type: "button", text: "Odśwież", onclick: loadFiles })
      ])
    ]),
    el("section", { class: "collection-card" }, [
      el("h3", { text: "Pobierz z GitHub Releases" }),
      el("p", { text: "Automatyczny dobór najlepszego pliku instalacyjnego dla Twojego systemu Windows." }),
      el("form", {
        class: "input-row",
        onsubmit: async (e) => {
          e.preventDefault();
          const val = ghInput.value.trim();
          if (!val) return;
          try {
            const res = await api("/api/github/assets?repo=" + encodeURIComponent(val));
            state.ghRepoResult = res.info;
            renderAll();
          } catch (err) { toast(err.message, "error"); }
        }
      }, [
        el("label", { class: "sr-only", for: "gh-repo-input" }, "Repozytorium GitHub"),
        ghInput,
        el("button", { class: "btn", type: "submit", text: "Sprawdź wydanie" })
      ]),
      state.ghRepoResult ? el("div", { class: "list-stack" }, (state.ghRepoResult.assets || []).length
        ? state.ghRepoResult.assets.map(a => el("div", { class: "row-card" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: a.name }), el("div", { class: "row-sub", text: `${a.kind.toUpperCase()} · ${fmtBytes(a.size)} · ${state.ghRepoResult.tag}` })]),
            el("button", { class: "btn small", type: "button", text: "Pobierz", onclick: () => enqueueTask({ source: "github", action: "asset", id: state.ghRepoResult.repo, name: a.name, asset: a.name }) })
          ]))
        : [el("div", { class: "row-card" }, [el("span", { class: "muted", text: "Brak pasujących plików Windows w najnowszym wydaniu." })])]) : null
    ]),
    el("section", {}, [
      el("h2", { class: "shelf-title", style: "margin-bottom:10px", text: "Pliki w Pobranych i na Pulpicie" }),
      state.filesLoading
        ? el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Skanuję katalogi..." })])
        : !state.files.length
          ? el("div", { class: "state-box" }, [el("h3", { text: "Brak instalatorów" }), el("p", { text: "Pliki .exe, .msi, .msix i .zip pojawią się tutaj automatycznie." })])
          : el("div", { class: "list-stack" }, state.files.map(f => el("div", { class: "row-card" }, [
              el("div", { class: "row-main" }, [el("div", { class: "row-title", text: f.name }), el("div", { class: "row-sub", text: `${(f.kind || "").toUpperCase()} · ${fmtBytes(f.size)} · ${f.summary}` })]),
              el("button", { class: "btn tonal small", type: "button", text: f.kind === "zip" ? "Pokaż folder" : "Instaluj", onclick: () => enqueueTask({ source: "file", action: "install", id: f.path, name: f.name }) })
            ])))
    ])
  ];
}

function renderCleanup() {
  const total = state.cleanup.reduce((acc, x) => acc + (x.bytes || 0), 0);
  const segColors = ["var(--primary)", "var(--error)", "var(--ok)", "var(--on-primary-container)", "#c8a2f0", "var(--subtext)"];
  const nodes = [
    el("section", { class: "cleanup-hero" }, [
      el("div", { class: "cleanup-hero-top" }, [
        el("div", { class: "banner-left" }, [
          el("div", { class: "cleanup-icon-box" }, [iconSvg("trash", 24, true)]),
          el("div", {}, [
            el("div", { style: "font-size:22px;font-weight:700", text: "Porządki systemowe" }),
            el("div", { style: "font-size:13px;opacity:0.88", text: state.cleanupLoading ? "Skanuję katalogi..." : "Do odzyskania: " + fmtBytes(total) })
          ])
        ]),
        el("button", { class: "btn tonal", type: "button", disabled: state.cleanupLoading, onclick: loadCleanup }, [iconSvg("refresh", 15), el("span", { text: "Przelicz" })])
      ]),
      total > 0 ? el("div", {}, [
        el("div", { class: "cleanup-bar-track" }, state.cleanup.map((e, i) => e.bytes > 0 ? el("div", { style: `height:100%;width:${Math.max(2, (e.bytes / total) * 100)}%;background:${segColors[i % segColors.length]}` }) : null)),
        el("div", { class: "cleanup-legend", style: "margin-top:8px" }, state.cleanup.filter(e => e.bytes > 0).map((e, i) => el("span", { class: "legend-item" }, [el("span", { class: "legend-dot", style: `background:${segColors[i % segColors.length]}` }), el("span", { text: e.title.split(" ")[0] + " " + fmtBytes(e.bytes) })])))
      ]) : null
    ])
  ];

  nodes.push(el("div", { class: "list-stack" }, state.cleanup.map(e => {
    const run = () => enqueueTask({ source: "cleanup", action: "cleanup", id: e.key, name: e.title });
    return el("div", { class: "row-card" }, [
      el("div", { class: "row-main" }, [
        el("div", { class: "row-title" }, [el("span", { text: e.title + " " }), e.destructive ? iconSvg("shield", 14) : null]),
        el("div", { class: "row-sub", text: `${e.description} · ${e.files} plików` })
      ]),
      el("div", { class: "row-actions" }, [
        el("strong", { text: fmtBytes(e.bytes), style: "color:" + (e.bytes > 0 ? "var(--primary)" : "var(--subtext)") }),
        el("button", {
          class: "btn small " + (e.destructive ? "danger" : "tonal"), type: "button", disabled: !e.available, text: "Wyczyść",
          onclick: () => {
            if (e.destructive && state.settings.confirmDelete) {
              openModal("Potwierdź czyszczenie", el("p", { text: `Na pewno wykonać: ${e.title}?` }), [
                el("button", { class: "btn outlined", type: "button", text: "Anuluj", onclick: closeModal }),
                el("button", { class: "btn danger", type: "button", text: "Tak, wyczyść", onclick: () => { closeModal(); run(); } })
              ]);
            } else run();
          }
        })
      ])
    ]);
  })));
  return nodes;
}

function renderSettings() {
  const tabs = [
    ["Wygląd i motyw", "palette"],
    ["System Windows", "cpu"],
    ["Kopia zapasowa", "archive"],
    ["Aktualizacje i diagnostyka", "update"]
  ];

  const fileInput = el("input", {
    type: "file", accept: ".json", class: "sr-only", id: "backup-import-input",
    onchange: async (e) => {
      const f = e.target.files?.[0]; if (!f) return;
      try {
        state.backupDiff = await api("/api/backup/inspect", { method: "POST", body: JSON.stringify(JSON.parse(await f.text())) });
        renderAll();
      } catch (err) { toast("Błąd importu: " + err.message, "error"); }
    }
  });

  let pane = null;
  if (state.settingsTab === 0) {
    pane = el("div", { class: "settings-card" }, [
      el("h3", { text: "Wygląd i styl (zgodny z KStore Linux)" }),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Motyw" }), el("div", { class: "row-sub", text: "Automatyczny, ciemny lub jasny" })]),
        el("div", { class: "segmented" }, [["auto", "Auto"], ["dark", "Ciemny"], ["light", "Jasny"]].map(([m, lbl]) =>
          el("button", { class: state.settings.mode === m ? "active" : "", type: "button", text: lbl, onclick: () => saveSettings({ mode: m }) })
        ))
      ]),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Styl powierzchni" }), el("div", { class: "row-sub", text: "Szkło, tonalny lub pełny" })]),
        el("div", { class: "segmented" }, [["glass", "Szkło"], ["tonal", "Tonalny"], ["solid", "Pełny"]].map(([b, lbl]) =>
          el("button", { class: state.settings.bgStyle === b ? "active" : "", type: "button", text: lbl, onclick: () => saveSettings({ bgStyle: b }) })
        ))
      ]),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Styl zakładek w górnym pasku" }), el("div", { class: "row-sub", text: "Pill, miękkie lub podkreślenie" })]),
        el("div", { class: "segmented" }, [["pill", "Pill"], ["soft", "Soft"], ["underline", "Linia"]].map(([t, lbl]) =>
          el("button", { class: state.settings.tabStyle === t ? "active" : "", type: "button", text: lbl, onclick: () => saveSettings({ tabStyle: t }) })
        ))
      ]),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Gradient ambientowy okna" }), el("div", { class: "row-sub", text: "Delikatna poświata koloru akcentu w narożnikach" })]),
        el("button", { class: "chip" + (state.settings.windowGradient ? " active" : ""), type: "button", text: state.settings.windowGradient ? "Włączony" : "Wyłączony", onclick: () => saveSettings({ windowGradient: !state.settings.windowGradient }) })
      ]),
      el("div", { class: "row-title", text: "Paleta kolorów" }),
      el("div", { class: "preset-row" }, PRESETS.map(([id, lbl, hex]) =>
        el("button", { class: "preset-btn" + (state.settings.preset === id ? " active" : ""), type: "button", onclick: () => saveSettings({ preset: id, accent: hex }) }, [
          el("span", { class: "swatch", style: `background:${hex}` }),
          el("span", { text: lbl })
        ])
      ))
    ]);
  } else if (state.settingsTab === 1) {
    pane = el("div", { class: "settings-card" }, [
      el("h3", { text: "Integracja z systemem Windows" }),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Powiadomienia Windows" }), el("div", { class: "row-sub", text: "Toast po ukończeniu instalacji lub aktualizacji" })]),
        el("button", { class: "chip" + (state.settings.notifications ? " active" : ""), type: "button", text: state.settings.notifications ? "Włączone" : "Wyłączone", onclick: () => saveSettings({ notifications: !state.settings.notifications }) })
      ]),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Potwierdzaj operacje usuwające dane" }), el("div", { class: "row-sub", text: "Pytanie przed opróżnieniem Kosza" })]),
        el("button", { class: "chip" + (state.settings.confirmDelete ? " active" : ""), type: "button", text: state.settings.confirmDelete ? "Włączone" : "Wyłączone", onclick: () => saveSettings({ confirmDelete: !state.settings.confirmDelete }) })
      ]),
      el("div", { class: "setting-row" }, [
        el("div", {}, [el("div", { class: "row-title", text: "Autostart z Windows" }), el("div", { class: "row-sub", text: "Wpis w rejestrze HKCU\\...\\Run" })]),
        el("button", {
          class: "chip" + (state.status?.autostart ? " active" : ""), type: "button", disabled: !state.status?.native,
          text: state.status?.autostart ? "Włączony" : "Wyłączony",
          onclick: async () => {
            const res = await api("/api/autostart", { method: "POST", body: JSON.stringify({ enabled: !state.status?.autostart }) });
            if (!res.ok) toast(res.error || "Błąd zapisu autostartu", "error");
            await loadStatus(); renderAll();
          }
        })
      ])
    ]);
  } else if (state.settingsTab === 2) {
    pane = el("div", { class: "settings-card" }, [
      el("h3", { text: "Kopia zapasowa listy pakietów i ulubionych" }),
      el("div", { class: "row-actions" }, [
        el("button", {
          class: "btn tonal", type: "button", text: "Eksportuj kopię JSON",
          onclick: async () => {
            const bk = await api("/api/backup/export");
            const a = document.createElement("a");
            a.href = URL.createObjectURL(new Blob([JSON.stringify(bk, null, 2)], { type: "application/json" }));
            a.download = "kstore-windows-backup.json";
            a.click();
            toast("Zapisano kopię zapasową JSON");
          }
        }),
        fileInput,
        el("label", { class: "btn outlined", for: "backup-import-input", text: "Wczytaj kopię JSON" })
      ]),
      state.backupDiff ? el("div", { class: "banner-card notice" }, [
        el("span", { text: `W kopii: ${state.backupDiff.total} pakietów, brakuje teraz: ${state.backupDiff.missing.length}` }),
        state.backupDiff.missing.length ? el("button", { class: "btn small", type: "button", text: "Doinstaluj brakujące", onclick: () => state.backupDiff.missing.forEach(it => enqueueTask({ source: it.source, action: "install", id: it.id, name: it.name })) }) : null
      ]) : null
    ]);
  } else {
    pane = el("div", { class: "settings-card" }, [
      el("h3", { text: "Auto-aktualizacja i diagnostyka Go" }),
      el("div", { class: "row-actions" }, [
        el("button", { class: "btn tonal", type: "button", text: "Sprawdź aktualizację", onclick: async () => {
          state.selfUpdate = await api("/api/self-check");
          toast(state.selfUpdate.hasUpdate ? "Dostępna wersja " + state.selfUpdate.latest : "Masz najnowszą wersję (" + state.selfUpdate.current + ")");
          renderAll();
        } }),
        el("button", { class: "btn outlined", type: "button", text: "Otwórz folder danych", onclick: () => api("/api/open-downloads") })
      ]),
      state.status ? el("div", { class: "mono-box", text: `KStore Windows ${state.status.version} | ${state.status.platform}/${state.status.arch} | ${state.status.goVersion}\nSystem: ${state.status.managers?.os?.name || "Windows"}\nDane: ${state.status.dataDir}\nKonfiguracja: ${state.status.configDir}` }) : null
    ]);
  }

  return [
    el("div", { class: "page-head" }, [el("div", {}, [el("h1", { text: "Ustawienia" }), el("p", { text: "Personalizacja identyczna jak w KStore Linux." })])]),
    el("div", { class: "settings-layout" }, [
      el("div", { class: "settings-tabs" }, tabs.map(([lbl, ic], idx) =>
        el("button", { class: "settings-tab" + (state.settingsTab === idx ? " active" : ""), type: "button", onclick: () => { state.settingsTab = idx; renderAll(); } }, [iconSvg(ic, 17), el("span", { text: lbl })])
      )),
      pane
    ])
  ];
}

function renderTasks() {
  const box = document.getElementById("tasks-list");
  if (!state.tasks.length) {
    box.replaceChildren(el("div", { class: "state-box" }, [el("h3", { text: "Brak zadań" }), el("p", { text: "Instalacje, aktualizacje, pobierania i porządki pojawią się tutaj." })]));
    return;
  }
  box.replaceChildren(...state.tasks.map(t => {
    const pct = t.progress >= 0 ? Math.round(t.progress * 100) : null;
    const active = t.status === "running" || t.status === "queued";
    const lbl = ({ queued: "W kolejce", running: "Trwa", done: "Gotowe", failed: "Błąd", cancelled: "Anulowano" })[t.status] || t.status;
    return el("div", { class: "task-item" }, [
      el("div", { class: "task-top" }, [el("strong", { text: t.label }), el("span", { class: "source-badge" + (t.status === "done" ? " installed" : ""), text: lbl })]),
      el("div", { class: "row-sub", text: t.line + (t.speed ? " · " + t.speed : "") }),
      pct !== null ? el("div", { class: "progress-track" }, [el("div", { class: "progress-fill", style: `width:${pct}%` })]) : null,
      el("div", { class: "row-actions" }, [
        active ? el("button", { class: "btn tonal small", type: "button", text: "Anuluj", onclick: async () => { await api("/api/tasks/cancel", { method: "POST", body: JSON.stringify({ id: t.id }) }); loadTasks(); } }) : null,
        (t.status === "failed" || t.status === "cancelled") ? el("button", { class: "btn tonal small", type: "button", text: "Ponów", onclick: async () => { await api("/api/tasks/retry", { method: "POST", body: JSON.stringify({ id: t.id }) }); loadTasks(); } }) : null,
        (t.log && t.log.length) ? el("button", { class: "btn text small", type: "button", text: "Log", onclick: () => openModal("Log: " + t.label, el("div", { class: "mono-box", text: t.log.join("\n") }), [el("button", { class: "btn tonal", type: "button", text: "Zamknij", onclick: closeModal })]) }) : null
      ])
    ]);
  }));
}

function renderAll() {
  renderSidebar();
  renderSourceChips();
  updateTabIndicator();
  const root = document.getElementById("view-root");
  let nodes = [];
  switch (state.page) {
    case "home": nodes = renderHome(); break;
    case "catalog": nodes = renderCatalog(); break;
    case "collections": nodes = renderCollections(); break;
    case "favorites": nodes = renderFavorites(); break;
    case "search": nodes = renderSearch(); break;
    case "installed": nodes = renderInstalled(); break;
    case "updates": nodes = renderUpdates(); break;
    case "files": nodes = renderFiles(); break;
    case "cleanup": nodes = renderCleanup(); break;
    case "settings": nodes = renderSettings(); break;
  }
  root.replaceChildren(...nodes.filter(Boolean));
}

function wireEvents() {
  document.getElementById("brand-home").addEventListener("click", () => go("home"));
  document.querySelectorAll(".tab-item").forEach(b => b.addEventListener("click", () => go(b.dataset.tab, b.dataset.tab === "catalog" ? { src: "", cat: "" } : {})));
  document.getElementById("settings-btn").addEventListener("click", () => go("settings"));
  document.getElementById("downloads-btn").addEventListener("click", () => toggleDrawer());
  document.getElementById("status-active-task").addEventListener("click", () => toggleDrawer(true));
  document.getElementById("drawer-close").addEventListener("click", () => toggleDrawer(false));
  document.getElementById("tasks-clear").addEventListener("click", async () => { await api("/api/tasks/clear", { method: "POST" }); loadTasks(); });
  document.getElementById("collapse-btn").addEventListener("click", () => saveSettings({ sidebarCollapsed: !state.settings.sidebarCollapsed }));

  const searchInput = document.getElementById("search-input");
  const searchClear = document.getElementById("search-clear");
  searchInput.addEventListener("input", () => searchClear.classList.toggle("hidden", !searchInput.value));
  searchClear.addEventListener("click", () => { searchInput.value = ""; searchClear.classList.add("hidden"); searchInput.focus(); });
  document.getElementById("search-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const q = searchInput.value.trim();
    if (!q) return;
    go("search");
    runSearch(q, state.searchSource);
  });

  document.getElementById("refresh-btn").addEventListener("click", () => {
    loadStatus(); loadCatalog(true);
    if (state.page === "installed") loadInstalled();
    if (state.page === "updates") loadUpdates();
    if (state.page === "files") loadFiles();
    if (state.page === "cleanup") loadCleanup();
    toast("Odświeżam wszystkie dane...");
  });

  document.getElementById("modal-close").addEventListener("click", closeModal);
  document.getElementById("modal-overlay").addEventListener("click", (e) => { if (e.target.id === "modal-overlay") closeModal(); });

  document.getElementById("menu-toggle").addEventListener("click", () => {
    const sb = document.getElementById("sidebar");
    const open = sb.classList.toggle("open");
    document.getElementById("sidebar-backdrop").classList.toggle("hidden", !open);
    document.getElementById("menu-toggle").setAttribute("aria-expanded", String(open));
  });
  document.getElementById("sidebar-backdrop").addEventListener("click", closeMobileSidebar);

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      if (!document.getElementById("modal-overlay").classList.contains("hidden")) closeModal();
      else if (!document.getElementById("downloads-drawer").classList.contains("hidden")) toggleDrawer(false);
      else closeMobileSidebar();
    }
    if ((e.ctrlKey || e.metaKey) && (e.key.toLowerCase() === "k" || e.key.toLowerCase() === "f")) { e.preventDefault(); searchInput.focus(); searchInput.select(); }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "b") { e.preventDefault(); saveSettings({ sidebarCollapsed: !state.settings.sidebarCollapsed }); }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "r") { e.preventDefault(); document.getElementById("refresh-btn").click(); }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "d") { e.preventDefault(); toggleDrawer(); }
    if ((e.ctrlKey || e.metaKey) && e.key === ",") { e.preventDefault(); go("settings"); }
    if ((e.ctrlKey || e.metaKey) && /^[1-6]$/.test(e.key)) {
      const p = ["home", "catalog", "collections", "installed", "updates", "settings"][parseInt(e.key, 10) - 1];
      if (p) { e.preventDefault(); go(p); }
    }
  });

  window.addEventListener("resize", () => requestAnimationFrame(updateTabIndicator));
  window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", applyTheme);
}

async function init() {
  wireEvents();
  await loadSettings();
  await Promise.all([loadStatus(), loadCatalog(true), loadTasks()]);
  if (state.settings.autoCheck) {
    api("/api/self-check").then(res => { state.selfUpdate = res; if (res.hasUpdate) renderAll(); }).catch(() => {});
  }
  setInterval(() => { api("/api/heartbeat").catch(() => {}); loadTasks(); }, 2000);
}

init();
