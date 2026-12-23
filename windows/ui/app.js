"use strict";

const PRESETS = [
  ["violet", "Fiolet", "#6750a4"],
  ["ocean", "Ocean", "#2563eb"],
  ["emerald", "Szmaragd", "#0f766e"],
  ["amber", "Bursztyn", "#b45309"],
  ["rose", "Różany", "#be185d"],
  ["nord", "Nord", "#4c6f9b"],
  ["graphite", "Grafit", "#475569"]
];

const CATEGORIES = [
  ["", "Wszystkie"],
  ["internet", "Internet"],
  ["games", "Gry i emulatory"],
  ["development", "Programowanie"],
  ["multimedia", "Multimedia"],
  ["graphics", "Grafika"],
  ["office", "Biuro"],
  ["utility", "Narzędzia"],
  ["system", "System"]
];

const state = {
  view: "home",
  status: null,
  settings: { mode: "auto", preset: "violet", accent: "#6750a4", notifications: true, autoCheck: true, confirmDelete: true },
  catalog: [],
  collections: [],
  catalogLoading: false,
  catalogError: "",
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
  filesError: "",
  ghRepoResult: null,
  cleanup: [],
  cleanupLoading: false,
  cleanupError: "",
  tasks: [],
  selfUpdate: null,
  backupDiff: null,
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
    else if (k === "checked") node.checked = Boolean(v);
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
  let i = 0;
  let val = b;
  while (val >= 1024 && i < units.length - 1) { val /= 1024; i++; }
  return val.toFixed(i === 0 ? 0 : 1) + " " + units[i];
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
    actionLabel && onAction ? el("button", { class: "btn secondary small", type: "button", text: actionLabel, onclick: () => { onAction(); node.remove(); } }) : null
  ]);
  reg.append(node);
  setTimeout(() => node.remove(), kind === "error" ? 6000 : 3500);
}

function applyTheme() {
  const m = state.settings.mode || "auto";
  const dark = m === "dark" || (m === "auto" && window.matchMedia("(prefers-color-scheme: dark)").matches);
  document.documentElement.setAttribute("data-theme", dark ? "dark" : "light");
  document.documentElement.setAttribute("data-preset", state.settings.preset || "violet");
}

function setView(view) {
  state.view = view;
  document.querySelectorAll(".nav-item[data-view]").forEach(b => {
    b.classList.toggle("active", b.dataset.view === view);
  });
  closeMobileSidebar();
  if (view === "installed" && sumGroups(state.installed) === 0 && !state.installedLoading) loadInstalled();
  if (view === "updates" && state.updatesTotal === 0 && !state.updatesLoading) loadUpdates();
  if (view === "files" && state.files.length === 0 && !state.filesLoading) loadFiles();
  if (view === "cleanup" && state.cleanup.length === 0 && !state.cleanupLoading) loadCleanup();
  render();
  document.getElementById("main-view").scrollTop = 0;
}

function sumGroups(g) {
  return (g.winget?.length || 0) + (g.scoop?.length || 0) + (g.choco?.length || 0);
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
  const body = document.getElementById("modal-body");
  body.replaceChildren(...(Array.isArray(bodyNodes) ? bodyNodes : [bodyNodes]));
  const foot = document.getElementById("modal-foot");
  foot.replaceChildren(...(Array.isArray(footNodes) ? footNodes : [footNodes]));
  document.getElementById("modal-overlay").classList.remove("hidden");
  document.getElementById("modal-close").focus();
}

function closeModal() {
  document.getElementById("modal-overlay").classList.add("hidden");
  if (state.lastFocus && typeof state.lastFocus.focus === "function") state.lastFocus.focus();
}

function copyText(txt) {
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(txt).then(() => toast("Skopiowano polecenie")).catch(() => toast("Nie udało się skopiować", "error"));
  } else {
    toast("Schowek jest niedostępny w tym oknie", "error");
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
    document.getElementById("brand-ver").textContent = "Windows " + state.status.version;
    renderManagerStatus();
  } catch (err) {
    toast("Błąd odczytu statusu: " + err.message, "error");
  }
}

async function loadSettings() {
  try {
    state.settings = await api("/api/settings");
    applyTheme();
  } catch (_) {}
}

async function saveSettings(patch) {
  state.settings = Object.assign({}, state.settings, patch);
  applyTheme();
  render();
  try {
    await api("/api/settings", { method: "POST", body: JSON.stringify(state.settings) });
  } catch (err) {
    toast("Nie zapisano ustawień: " + err.message, "error");
  }
}

async function loadCatalog(withInstalled = true) {
  state.catalogLoading = true;
  state.catalogError = "";
  render();
  try {
    const data = await api("/api/catalog?installed=" + (withInstalled ? "1" : "0"));
    state.catalog = data.items || [];
    state.collections = data.collections || [];
  } catch (err) {
    state.catalogError = err.message;
  } finally {
    state.catalogLoading = false;
    render();
  }
}

async function runSearch(query = state.searchQuery, source = state.searchSource) {
  state.searchQuery = query.trim();
  state.searchSource = source;
  if (!state.searchQuery) {
    state.searchItems = [];
    state.searchError = "";
    render();
    return;
  }
  state.searchLoading = true;
  state.searchError = "";
  render();
  try {
    const data = await api(`/api/search?source=${encodeURIComponent(source)}&q=${encodeURIComponent(state.searchQuery)}`);
    state.searchItems = data.items || [];
    state.searchError = data.error || "";
  } catch (err) {
    state.searchError = err.message;
    state.searchItems = [];
  } finally {
    state.searchLoading = false;
    render();
  }
}

async function loadInstalled() {
  state.installedLoading = true;
  state.installedError = "";
  render();
  try {
    const data = await api("/api/installed");
    state.installed = data.groups || { winget: [], scoop: [], choco: [] };
  } catch (err) {
    state.installedError = err.message;
  } finally {
    state.installedLoading = false;
    render();
  }
}

async function loadUpdates() {
  state.updatesLoading = true;
  state.updatesError = "";
  render();
  try {
    const data = await api("/api/updates");
    state.updates = data.groups || { winget: [], scoop: [], choco: [] };
    state.updatesTotal = data.total || 0;
    const badge = document.getElementById("updates-badge");
    badge.textContent = String(state.updatesTotal);
    badge.classList.toggle("hidden", state.updatesTotal === 0);
  } catch (err) {
    state.updatesError = err.message;
  } finally {
    state.updatesLoading = false;
    render();
  }
}

async function loadFiles() {
  state.filesLoading = true;
  state.filesError = "";
  render();
  try {
    const data = await api("/api/files");
    state.files = data.items || [];
  } catch (err) {
    state.filesError = err.message;
  } finally {
    state.filesLoading = false;
    render();
  }
}

async function loadCleanup() {
  state.cleanupLoading = true;
  state.cleanupError = "";
  render();
  try {
    const data = await api("/api/cleanup");
    state.cleanup = data.entries || [];
  } catch (err) {
    state.cleanupError = err.message;
  } finally {
    state.cleanupLoading = false;
    render();
  }
}

async function loadTasks() {
  try {
    const data = await api("/api/tasks");
    state.tasks = data.tasks || [];
    const activeCount = state.tasks.filter(t => t.status === "running" || t.status === "queued").length;
    const badge = document.getElementById("tasks-badge");
    badge.textContent = String(activeCount);
    badge.classList.toggle("hidden", activeCount === 0);
    if (!document.getElementById("downloads-drawer").classList.contains("hidden")) {
      renderTasks();
    }
  } catch (_) {}
}

async function openDetails(item) {
  openModal(item.name || item.id, el("div", { class: "state-box" }, [
    el("div", { class: "spinner" }),
    el("p", { text: "Pobieram szczegóły pakietu..." })
  ]), [el("button", { class: "btn secondary", type: "button", text: "Zamknij", onclick: closeModal })]);

  try {
    const d = await api(`/api/details?source=${encodeURIComponent(item.source)}&id=${encodeURIComponent(item.id)}`);
    const kv = el("div", { class: "detail-kv" });
    for (const pair of (d.fields || [])) {
      kv.append(el("div", { class: "detail-k", text: pair[0] }), el("div", { text: pair[1] }));
    }
    const content = [
      el("div", { class: "filter-row" }, [
        el("span", { class: "src-tag", text: item.source }),
        item.installed ? el("span", { class: "src-tag installed", text: "Zainstalowane" }) : null
      ]),
      d.summary ? el("p", { text: d.summary }) : el("p", { class: "muted", text: "Brak dodatkowego opisu dla tego pakietu." }),
      (d.fields || []).length ? kv : null,
      d.command ? el("div", { class: "mono-box", text: d.command }) : null
    ];

    if (item.source === "github" && Array.isArray(d.assets) && d.assets.length > 0) {
      content.push(el("h3", { text: "Pliki instalacyjne Windows" }));
      const panel = el("div", { class: "list-panel" });
      for (const a of d.assets) {
        panel.append(el("div", { class: "list-row" }, [
          el("div", { class: "row-main" }, [
            el("div", { class: "row-title", text: a.name }),
            el("div", { class: "row-sub", text: a.kind.toUpperCase() + "  ·  " + fmtBytes(a.size) })
          ]),
          el("button", { class: "btn small", type: "button", text: "Pobierz", onclick: () => { closeModal(); enqueueTask({ source: "github", action: "asset", id: item.id, name: a.name, asset: a.name }); } })
        ]));
      }
      content.push(panel);
    }

    const foot = [
      d.command ? el("button", { class: "btn secondary", type: "button", text: "Kopiuj komendę", onclick: () => copyText(d.command) }) : null,
      d.homepage ? el("button", { class: "btn secondary", type: "button", text: "Otwórz stronę", onclick: () => api("/api/open-url", { method: "POST", body: JSON.stringify({ url: d.homepage }) }) }) : null,
      item.installed
        ? el("button", { class: "btn danger", type: "button", text: "Odinstaluj", onclick: () => { closeModal(); enqueueTask({ source: item.source, action: "remove", id: item.id, name: item.name }); } })
        : el("button", { class: "btn", type: "button", text: "Zainstaluj", onclick: () => { closeModal(); enqueueTask({ source: item.source, action: "install", id: item.id, name: item.name }); } })
    ];
    openModal(d.name || item.name || item.id, content, foot);
  } catch (err) {
    openModal(item.name || item.id, el("div", { class: "state-box" }, [
      el("h3", { text: "Nie udało się pobrać szczegółów" }),
      el("p", { text: err.message })
    ]), [el("button", { class: "btn secondary", type: "button", text: "Zamknij", onclick: closeModal })]);
  }
}

function renderManagerStatus() {
  const box = document.getElementById("mgr-status");
  if (!state.status) return;
  const m = state.status.managers || {};
  box.replaceChildren(
    el("div", { class: "mgr-row" }, [el("span", { class: "status-dot" + (m.winget ? " on" : "") }), el("span", { text: m.winget ? "winget gotowy" : "brak winget" })]),
    el("div", { class: "mgr-row" }, [el("span", { class: "status-dot" + (m.scoop ? " on" : "") }), el("span", { text: m.scoop ? "Scoop gotowy" : "brak Scoop" })]),
    el("div", { class: "mgr-row" }, [el("span", { class: "status-dot" + (m.choco ? " on" : "") }), el("span", { text: m.choco ? "Chocolatey gotowy" : "brak Chocolatey" })])
  );
}

function appCard(item) {
  return el("article", { class: "app-card" }, [
    el("div", { class: "app-card-top" }, [
      el("div", {}, [
        el("h3", { class: "app-card-title", text: item.name || item.id }),
        el("div", { class: "app-card-id", text: item.id })
      ]),
      el("span", { class: "src-tag" + (item.installed ? " installed" : ""), text: item.installed ? "Zainstalowane" : item.source })
    ]),
    el("p", { class: "app-card-desc", text: item.summary || (item.version ? "Wersja " + item.version : "") }),
    el("div", { class: "app-card-foot" }, [
      el("button", { class: "btn ghost small", type: "button", text: "Szczegóły", onclick: () => openDetails(item) }),
      item.installed
        ? el("button", { class: "btn secondary small", type: "button", text: "Usuń", onclick: () => enqueueTask({ source: item.source, action: "remove", id: item.id, name: item.name }) })
        : el("button", { class: "btn small", type: "button", text: "Zainstaluj", onclick: () => enqueueTask({ source: item.source, action: "install", id: item.id, name: item.name }) })
    ])
  ]);
}

function renderHome() {
  const nodes = [];
  if (state.status && !state.status.native) {
    nodes.push(el("div", { class: "notice-bar accent" }, [
      el("span", { text: "Podgląd działa poza systemem Windows. Wyszukiwanie GitHub i katalog działają, a instalacje winget/Scoop/Chocolatey i czyszczenie uruchomią się w pliku .exe na Windows 10/11." })
    ]));
  }
  if (state.selfUpdate && state.selfUpdate.hasUpdate) {
    nodes.push(el("div", { class: "notice-bar accent" }, [
      el("span", { text: `Dostępna nowa wersja KStore Windows: ${state.selfUpdate.latest}` }),
      el("button", { class: "btn small", type: "button", text: "Zaktualizuj teraz", onclick: () => enqueueTask({ source: "kstore", action: "selfupdate", id: "self", name: "KStore Windows " + state.selfUpdate.latest }) })
    ]));
  }

  nodes.push(el("section", { class: "hero-banner" }, [
    el("div", { class: "hero-copy" }, [
      el("h1", { text: "KStore dla Windows" }),
      el("p", { text: "Jeden natywny program bez Pythona i bez Electrona: winget, Scoop, Chocolatey, wydania z GitHuba (.exe, .msi, .msix, .zip), zestawy startowe i porządki w systemie." })
    ]),
    el("div", { class: "hero-actions" }, [
      el("button", { class: "btn", type: "button", text: "Przeglądaj katalog", onclick: () => setView("catalog") }),
      el("button", { class: "btn secondary", type: "button", text: "Sprawdź aktualizacje", onclick: () => { setView("updates"); loadUpdates(); } })
    ])
  ]));

  const cols = state.collections.slice(0, 4);
  if (cols.length) {
    nodes.push(el("section", {}, [
      el("div", { class: "section-head" }, [
        el("h2", { text: "Zestawy startowe" }),
        el("button", { class: "btn ghost small", type: "button", text: "Wszystkie zestawy", onclick: () => setView("collections") })
      ]),
      el("div", { class: "app-grid" }, cols.map(c => el("div", { class: "collection-card" }, [
        el("div", {}, [el("h3", { text: c.title }), el("p", { text: c.subtitle })]),
        el("div", { class: "app-card-foot" }, [
          el("span", { class: "muted", text: c.items.length + " programów" }),
          el("button", { class: "btn secondary small", type: "button", text: "Otwórz zestaw", onclick: () => setView("collections") })
        ])
      ])))
    ]));
  }

  if (state.catalogLoading) {
    nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Wczytuję katalog aplikacji Windows..." })]));
  } else if (state.catalogError) {
    nodes.push(el("div", { class: "state-box" }, [
      el("h3", { text: "Błąd wczytywania katalogu" }),
      el("p", { text: state.catalogError }),
      el("button", { class: "btn secondary", type: "button", text: "Ponów", onclick: () => loadCatalog(true) })
    ]));
  } else {
    nodes.push(el("section", {}, [
      el("div", { class: "section-head" }, [
        el("h2", { text: "Wybrane aplikacje na Windows" }),
        el("button", { class: "btn ghost small", type: "button", text: "Zobacz pełny katalog", onclick: () => setView("catalog") })
      ]),
      el("div", { class: "app-grid" }, state.catalog.slice(0, 12).map(appCard))
    ]));
  }
  return nodes;
}

function renderCatalogGrid() {
  const filter = state.catalogFilter.trim().toLowerCase();
  const list = state.catalog.filter(it => {
    if (state.catalogCat && !(it.cats || []).includes(state.catalogCat)) return false;
    if (filter && !((it.name + " " + it.id + " " + (it.summary || "")).toLowerCase().includes(filter))) return false;
    return true;
  });
  return list.length === 0
    ? el("div", { class: "state-box" }, [
        el("h3", { text: "Brak pasujących pozycji w katalogu" }),
        el("p", { text: "Użyj wyszukiwarki na górnym pasku, aby sprawdzić pełne repozytoria winget, Scoop, Chocolatey lub GitHub." })
      ])
    : el("div", { class: "app-grid" }, list.map(appCard));
}

function renderCatalog() {
  const resultsWrap = el("div", { id: "catalog-results" }, [renderCatalogGrid()]);
  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [
        el("h1", { text: "Katalog Windows" }),
        el("p", { text: "Polecane aplikacje gotowe do instalacji przez winget." })
      ])
    ]),
    el("div", { class: "filter-row" }, CATEGORIES.map(([k, lbl]) =>
      el("button", { class: "chip" + (state.catalogCat === k ? " active" : ""), type: "button", text: lbl, onclick: () => { state.catalogCat = k; render(); } })
    )),
    el("div", { class: "input-row" }, [
      el("label", { class: "sr-only", for: "cat-filter" }, "Filtruj katalog"),
      el("input", {
        id: "cat-filter",
        class: "text-input",
        type: "search",
        placeholder: "Filtruj listę powyżej...",
        value: state.catalogFilter,
        oninput: (e) => {
          state.catalogFilter = e.target.value;
          resultsWrap.replaceChildren(renderCatalogGrid());
        }
      })
    ]),
    resultsWrap
  ];
}

function renderCollections() {
  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [
        el("h1", { text: "Zestawy startowe" }),
        el("p", { text: "Gotowe pakiety aplikacji dla różnych zastosowań na Windows." })
      ])
    ]),
    ...state.collections.map(col => el("section", { class: "collection-card" }, [
      el("div", { class: "section-head" }, [
        el("div", {}, [el("h3", { text: col.title }), el("p", { text: col.subtitle })]),
        el("button", {
          class: "btn secondary small",
          type: "button",
          text: "Zainstaluj brakujące",
          onclick: () => {
            const missing = col.items.filter(x => !x.installed);
            if (!missing.length) { toast("Wszystkie programy z zestawu są już zainstalowane"); return; }
            missing.forEach(x => enqueueTask({ source: x.source, action: "install", id: x.id, name: x.name }));
          }
        })
      ]),
      el("div", { class: "pill-list" }, col.items.map(it =>
        el("button", {
          class: "chip" + (it.installed ? " active" : ""),
          type: "button",
          text: it.name + (it.installed ? " (zainstalowane)" : ""),
          onclick: () => openDetails(it)
        })
      ))
    ]))
  ];
}

function renderSearch() {
  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [
        el("h1", { text: "Wyszukiwarka pakietów" }),
        el("p", { text: state.searchQuery ? `Wyniki dla: ${state.searchQuery}` : "Wpisz nazwę programu w polu wyszukiwania na górze." })
      ])
    ]),
    el("div", { class: "filter-row" }, [
      ["winget", "winget"],
      ["scoop", "Scoop"],
      ["choco", "Chocolatey"],
      ["github", "GitHub Releases"]
    ].map(([src, lbl]) => el("button", {
      class: "chip" + (state.searchSource === src ? " active" : ""),
      type: "button",
      text: lbl,
      onclick: () => runSearch(state.searchQuery, src)
    }))),
    state.searchLoading
      ? el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: `Szukam w ${state.searchSource}...` })])
      : state.searchError
        ? el("div", { class: "state-box" }, [el("h3", { text: "Nie udało się wyszukać" }), el("p", { text: state.searchError }), el("button", { class: "btn secondary", type: "button", text: "Ponów", onclick: () => runSearch() })])
        : !state.searchQuery
          ? el("div", { class: "state-box" }, [el("h3", { text: "Zacznij od frazy" }), el("p", { text: "Naciśnij Ctrl+K, wpisz nazwę (np. Firefox, Blender, PowerToys) i zatwierdź Enterem." })])
          : state.searchItems.length === 0
            ? el("div", { class: "state-box" }, [el("h3", { text: "Brak wyników" }), el("p", { text: "Spróbuj innego źródła (winget, Scoop, Chocolatey albo GitHub)." })])
            : el("div", { class: "app-grid" }, state.searchItems.map(appCard))
  ];
}

function renderInstalled() {
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Zainstalowane aplikacje" }), el("p", { text: "Programy wykryte w winget, Scoop i Chocolatey." })]),
      el("button", { class: "btn secondary", type: "button", text: "Odśwież listę", disabled: state.installedLoading, onclick: loadInstalled })
    ])
  ];
  if (state.installedLoading) {
    nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Odczytuję zainstalowane pakiety..." })]));
    return nodes;
  }
  if (state.installedError) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Błąd odczytu" }), el("p", { text: state.installedError }), el("button", { class: "btn secondary", type: "button", text: "Ponów", onclick: loadInstalled })]));
    return nodes;
  }
  if (sumGroups(state.installed) === 0) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Brak wykrytych pakietów" }), el("p", { text: "Upewnij się, że winget, Scoop lub Chocolatey są zainstalowane na tym komputerze Windows." })]));
    return nodes;
  }
  for (const [src, label] of [["winget", "winget"], ["scoop", "Scoop"], ["choco", "Chocolatey"]]) {
    const list = state.installed[src] || [];
    if (!list.length) continue;
    nodes.push(el("section", {}, [
      el("div", { class: "section-head" }, [el("h2", { text: `${label} (${list.length})` })]),
      el("div", { class: "list-panel" }, list.slice(0, 120).map(it => el("div", { class: "list-row" }, [
        el("div", { class: "row-main" }, [
          el("div", { class: "row-title", text: it.name }),
          el("div", { class: "row-sub", text: `${it.id}${it.version ? "  ·  " + it.version : ""}` })
        ]),
        el("div", { class: "row-actions" }, [
          el("button", { class: "btn ghost small", type: "button", text: "Szczegóły", onclick: () => openDetails(it) }),
          el("button", { class: "btn secondary small", type: "button", text: "Odinstaluj", onclick: () => enqueueTask({ source: src, action: "remove", id: it.id, name: it.name }) })
        ])
      ])))
    ]));
  }
  return nodes;
}

function renderUpdates() {
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Aktualizacje" }), el("p", { text: state.updatesTotal ? `Dostępne aktualizacje: ${state.updatesTotal}` : "Sprawdź nowe wersje programów w menedżerach Windows." })]),
      el("div", { class: "hero-actions" }, [
        el("button", { class: "btn secondary", type: "button", text: "Sprawdź ponownie", disabled: state.updatesLoading, onclick: loadUpdates }),
        state.updatesTotal > 0 ? el("button", {
          class: "btn",
          type: "button",
          text: "Aktualizuj wszystko",
          onclick: () => {
            for (const src of ["winget", "scoop", "choco"]) {
              if ((state.updates[src] || []).length) enqueueTask({ source: src, action: "updateall", id: src, name: src });
            }
          }
        }) : null
      ])
    ])
  ];
  if (state.updatesLoading) {
    nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Sprawdzam aktualizacje..." })]));
    return nodes;
  }
  if (state.updatesError) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Błąd sprawdzania aktualizacji" }), el("p", { text: state.updatesError })]));
    return nodes;
  }
  if (state.updatesTotal === 0) {
    nodes.push(el("div", { class: "state-box" }, [el("h3", { text: "Wszystko wygląda na aktualne" }), el("p", { text: "Kliknij Sprawdź ponownie po zainstalowaniu winget, Scoop lub Chocolatey albo nowych aplikacji." })]));
    return nodes;
  }
  for (const [src, label] of [["winget", "winget"], ["scoop", "Scoop"], ["choco", "Chocolatey"]]) {
    const list = state.updates[src] || [];
    if (!list.length) continue;
    nodes.push(el("section", {}, [
      el("div", { class: "section-head" }, [
        el("h2", { text: `${label} (${list.length})` }),
        el("button", { class: "btn secondary small", type: "button", text: `Aktualizuj ${label}`, onclick: () => enqueueTask({ source: src, action: "updateall", id: src, name: label }) })
      ]),
      el("div", { class: "list-panel" }, list.map(it => el("div", { class: "list-row" }, [
        el("div", { class: "row-main" }, [
          el("div", { class: "row-title", text: it.name }),
          el("div", { class: "row-sub", text: `${it.oldVersion || "?"}  ->  ${it.version || "?"}` })
        ]),
        el("button", { class: "btn small", type: "button", text: "Aktualizuj", onclick: () => enqueueTask({ source: src, action: "update", id: it.id, name: it.name }) })
      ])))
    ]));
  }
  return nodes;
}

function renderFiles() {
  const ghInput = el("input", { id: "gh-repo-input", class: "text-input", type: "text", placeholder: "np. PrismLauncher/PrismLauncher lub pełny link GitHub" });
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Z pliku i z GitHuba" }), el("p", { text: "Instaluj pliki .exe, .msi, .msix, .appx i archiwa .zip albo pobieraj wydania z GitHub Releases." })]),
      el("div", { class: "hero-actions" }, [
        el("button", { class: "btn secondary", type: "button", text: "Wybierz plik z dysku", onclick: async () => {
          try {
            const res = await api("/api/files/pick", { method: "POST" });
            if (res.ok && res.path) enqueueTask({ source: "file", action: "install", id: res.path, name: res.path.split(/[\\/]/).pop() });
            else if (res.error) toast(res.error, "error");
          } catch (err) { toast(err.message, "error"); }
        } }),
        el("button", { class: "btn secondary", type: "button", text: "Odśwież Pobrane", onclick: loadFiles })
      ])
    ]),
    el("section", { class: "collection-card" }, [
      el("h3", { text: "Pobierz z GitHub Releases" }),
      el("p", { text: "KStore wykryje instalator dla architektury Twojego Windowsa." }),
      el("form", {
        class: "input-row",
        onsubmit: async (e) => {
          e.preventDefault();
          const val = ghInput.value.trim();
          if (!val) return;
          try {
            const res = await api("/api/github/assets?repo=" + encodeURIComponent(val));
            state.ghRepoResult = res.info;
            render();
          } catch (err) { toast(err.message, "error"); }
        }
      }, [
        el("label", { class: "sr-only", for: "gh-repo-input" }, "Repozytorium GitHub"),
        ghInput,
        el("button", { class: "btn", type: "submit", text: "Sprawdź wydanie" })
      ]),
      state.ghRepoResult ? el("div", { class: "list-panel" }, (state.ghRepoResult.assets || []).length
        ? state.ghRepoResult.assets.map(a => el("div", { class: "list-row" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: a.name }), el("div", { class: "row-sub", text: `${a.kind.toUpperCase()}  ·  ${fmtBytes(a.size)}  ·  ${state.ghRepoResult.tag}` })]),
            el("button", { class: "btn small", type: "button", text: "Pobierz i uruchom", onclick: () => enqueueTask({ source: "github", action: "asset", id: state.ghRepoResult.repo, name: a.name, asset: a.name }) })
          ]))
        : [el("div", { class: "list-row" }, [el("span", { class: "muted", text: "Brak pasujących instalatorów Windows w najnowszym wydaniu." })])]) : null
    ])
  ];

  nodes.push(el("section", {}, [
    el("div", { class: "section-head" }, [el("h2", { text: "Pliki w folderze Pobrane i na Pulpicie" })]),
    state.filesLoading
      ? el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Skanuję folder Pobrane..." })])
      : state.files.length === 0
        ? el("div", { class: "state-box" }, [el("h3", { text: "Brak znalezionych instalatorów" }), el("p", { text: "Pobrane pliki .exe, .msi, .msix i .zip pojawią się tutaj automatycznie." })])
        : el("div", { class: "list-panel" }, state.files.map(f => el("div", { class: "list-row" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: f.name }), el("div", { class: "row-sub", text: `${(f.kind || "").toUpperCase()}  ·  ${fmtBytes(f.size)}  ·  ${f.summary}` })]),
            el("button", { class: "btn secondary small", type: "button", text: f.kind === "zip" ? "Pokaż w folderze" : "Uruchom instalator", onclick: () => enqueueTask({ source: "file", action: "install", id: f.path, name: f.name }) })
          ])))
  ]));
  return nodes;
}

function renderCleanup() {
  const nodes = [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Porządki systemowe" }), el("p", { text: "Bezpieczne czyszczenie pamięci podręcznych, plików tymczasowych i Kosza." })]),
      el("button", { class: "btn secondary", type: "button", text: "Przelicz ponownie", disabled: state.cleanupLoading, onclick: loadCleanup })
    ])
  ];
  if (state.cleanupLoading) {
    nodes.push(el("div", { class: "state-box" }, [el("div", { class: "spinner" }), el("p", { text: "Obliczam zajęte miejsce..." })]));
    return nodes;
  }
  const panel = el("div", { class: "list-panel" });
  for (const e of state.cleanup) {
    const run = () => enqueueTask({ source: "cleanup", action: "cleanup", id: e.key, name: e.title });
    panel.append(el("div", { class: "list-row" }, [
      el("div", { class: "row-main" }, [
        el("div", { class: "row-title", text: e.title }),
        el("div", { class: "row-sub", text: `${e.description}  ·  ${e.files} plików` })
      ]),
      el("div", { class: "row-actions" }, [
        el("strong", { text: fmtBytes(e.bytes) }),
        el("button", {
          class: "btn small" + (e.destructive ? " danger" : " secondary"),
          type: "button",
          disabled: !e.available,
          text: "Wyczyść",
          onclick: () => {
            if (e.destructive && state.settings.confirmDelete) {
              openModal("Potwierdź czyszczenie", el("p", { text: `Na pewno wykonać: ${e.title}? Tej operacji nie można cofnąć.` }), [
                el("button", { class: "btn secondary", type: "button", text: "Anuluj", onclick: closeModal }),
                el("button", { class: "btn danger", type: "button", text: "Tak, wyczyść", onclick: () => { closeModal(); run(); } })
              ]);
            } else {
              run();
            }
          }
        })
      ])
    ]));
  }
  nodes.push(panel);
  return nodes;
}

function renderSettings() {
  const fileInput = el("input", {
    type: "file",
    accept: ".json",
    class: "sr-only",
    id: "backup-import-input",
    onchange: async (e) => {
      const f = e.target.files?.[0];
      if (!f) return;
      try {
        const parsed = JSON.parse(await f.text());
        state.backupDiff = await api("/api/backup/inspect", { method: "POST", body: JSON.stringify(parsed) });
        render();
      } catch (err) { toast("Błąd importu kopii: " + err.message, "error"); }
    }
  });

  return [
    el("div", { class: "page-head" }, [
      el("div", {}, [el("h1", { text: "Ustawienia" }), el("p", { text: "Wygląd, integracja z Windows, kopia zapasowa i aktualizacje KStore." })])
    ]),
    el("div", { class: "settings-grid" }, [
      el("section", { class: "collection-card" }, [
        el("h3", { text: "Wygląd" }),
        el("div", { class: "filter-row" }, [
          ["auto", "Automatyczny"],
          ["dark", "Ciemny"],
          ["light", "Jasny"]
        ].map(([m, lbl]) => el("button", { class: "chip" + (state.settings.mode === m ? " active" : ""), type: "button", text: lbl, onclick: () => saveSettings({ mode: m }) }))),
        el("div", { class: "preset-row" }, PRESETS.map(([id, lbl, hex]) =>
          el("button", {
            class: "preset-btn" + (state.settings.preset === id ? " active" : ""),
            type: "button",
            onclick: () => saveSettings({ preset: id, accent: hex })
          }, [el("span", { class: "swatch", style: `background:${hex}` }), el("span", { text: lbl })])
        ))
      ]),
      el("section", { class: "collection-card" }, [
        el("h3", { text: "System i zachowanie" }),
        el("div", { class: "list-panel" }, [
          el("div", { class: "list-row" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: "Powiadomienia Windows" }), el("div", { class: "row-sub", text: "Powiadomienie toast po zakończeniu zadania" })]),
            el("button", { class: "chip" + (state.settings.notifications ? " active" : ""), type: "button", text: state.settings.notifications ? "Włączone" : "Wyłączone", onclick: () => saveSettings({ notifications: !state.settings.notifications }) })
          ]),
          el("div", { class: "list-row" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: "Potwierdzaj usuwanie danych" }), el("div", { class: "row-sub", text: "Pyta przed opróżnieniem Kosza Windows" })]),
            el("button", { class: "chip" + (state.settings.confirmDelete ? " active" : ""), type: "button", text: state.settings.confirmDelete ? "Włączone" : "Wyłączone", onclick: () => saveSettings({ confirmDelete: !state.settings.confirmDelete }) })
          ]),
          el("div", { class: "list-row" }, [
            el("div", { class: "row-main" }, [el("div", { class: "row-title", text: "Autostart z Windows" }), el("div", { class: "row-sub", text: "Dodaje wpis KStore w HKCU\\...\\Run" })]),
            el("button", {
              class: "chip" + (state.status?.autostart ? " active" : ""),
              type: "button",
              disabled: !state.status?.native,
              text: state.status?.autostart ? "Włączony" : "Wyłączony",
              onclick: async () => {
                const res = await api("/api/autostart", { method: "POST", body: JSON.stringify({ enabled: !state.status?.autostart }) });
                if (!res.ok) toast(res.error || "Nie udało się zmienić autostartu", "error");
                await loadStatus();
                render();
              }
            })
          ])
        ])
      ]),
      el("section", { class: "collection-card" }, [
        el("h3", { text: "Kopia zapasowa pakietów" }),
        el("p", { text: "Eksportuje listę winget, Scoop, Chocolatey i ustawienia do pliku JSON." }),
        el("div", { class: "hero-actions" }, [
          el("button", {
            class: "btn secondary",
            type: "button",
            text: "Eksportuj kopię JSON",
            onclick: async () => {
              const bk = await api("/api/backup/export");
              const blob = new Blob([JSON.stringify(bk, null, 2)], { type: "application/json" });
              const a = document.createElement("a");
              a.href = URL.createObjectURL(blob);
              a.download = "kstore-windows-backup.json";
              a.click();
              URL.revokeObjectURL(a.href);
              toast("Wyeksportowano kopię zapasową");
            }
          }),
          fileInput,
          el("label", { class: "btn secondary", for: "backup-import-input", text: "Wczytaj kopię JSON" })
        ]),
        state.backupDiff ? el("div", { class: "notice-bar" }, [
          el("span", { text: `W kopii: ${state.backupDiff.total} pakietów, brakuje teraz: ${state.backupDiff.missing.length}` }),
          state.backupDiff.missing.length ? el("button", {
            class: "btn small",
            type: "button",
            text: "Doinstaluj brakujące",
            onclick: () => state.backupDiff.missing.forEach(it => enqueueTask({ source: it.source, action: "install", id: it.id, name: it.name }))
          }) : null
        ]) : null
      ]),
      el("section", { class: "collection-card" }, [
        el("h3", { text: "Aktualizacje i diagnostyka" }),
        el("div", { class: "hero-actions" }, [
          el("button", { class: "btn secondary", type: "button", text: "Sprawdź aktualizację KStore", onclick: async () => {
            state.selfUpdate = await api("/api/self-check");
            toast(state.selfUpdate.hasUpdate ? "Dostępna wersja " + state.selfUpdate.latest : "Masz najnowszą wersję Windows (" + state.selfUpdate.current + ")");
            render();
          } }),
          el("button", { class: "btn secondary", type: "button", text: "Otwórz folder danych", onclick: () => api("/api/open-downloads") })
        ]),
        state.status ? el("div", { class: "mono-box", text: `KStore Windows ${state.status.version} | ${state.status.platform}/${state.status.arch} | ${state.status.goVersion}\nSystem: ${state.status.managers?.os?.name || "Windows"} ${state.status.managers?.os?.version || ""}\nDane: ${state.status.dataDir}\nKonfiguracja: ${state.status.configDir}` }) : null
      ])
    ])
  ];
}

function renderTasks() {
  const box = document.getElementById("tasks-list");
  if (!state.tasks.length) {
    box.replaceChildren(el("div", { class: "state-box" }, [el("h3", { text: "Brak zadań" }), el("p", { text: "Instalacje, aktualizacje, pobierania z GitHuba i czyszczenie pojawią się tutaj." })]));
    return;
  }
  const nodes = state.tasks.map(t => {
    const pct = t.progress >= 0 ? Math.round(t.progress * 100) : null;
    const isRunning = t.status === "running" || t.status === "queued";
    const statusLabel = ({ queued: "W kolejce", running: "Trwa", done: "Gotowe", failed: "Błąd", cancelled: "Anulowano" })[t.status] || t.status;
    return el("div", { class: "task-item" }, [
      el("div", { class: "task-top" }, [
        el("strong", { text: t.label }),
        el("span", { class: "src-tag" + (t.status === "done" ? " installed" : ""), text: statusLabel })
      ]),
      el("div", { class: "row-sub", text: t.line + (t.speed ? "  ·  " + t.speed : "") }),
      pct !== null ? el("div", { class: "progress-track" }, [el("div", { class: "progress-fill", style: `width:${pct}%` })]) : null,
      el("div", { class: "row-actions" }, [
        isRunning ? el("button", { class: "btn secondary small", type: "button", text: "Anuluj", onclick: async () => { await api("/api/tasks/cancel", { method: "POST", body: JSON.stringify({ id: t.id }) }); loadTasks(); } }) : null,
        (t.status === "failed" || t.status === "cancelled") ? el("button", { class: "btn secondary small", type: "button", text: "Ponów", onclick: async () => { await api("/api/tasks/retry", { method: "POST", body: JSON.stringify({ id: t.id }) }); loadTasks(); } }) : null,
        (t.log && t.log.length) ? el("button", { class: "btn ghost small", type: "button", text: "Log", onclick: () => openModal("Log: " + t.label, el("div", { class: "mono-box", text: t.log.join("\n") }), [el("button", { class: "btn secondary", type: "button", text: "Zamknij", onclick: closeModal })]) }) : null
      ])
    ]);
  });
  box.replaceChildren(...nodes);
}

function render() {
  const root = document.getElementById("view-root");
  let nodes = [];
  switch (state.view) {
    case "home": nodes = renderHome(); break;
    case "catalog": nodes = renderCatalog(); break;
    case "collections": nodes = renderCollections(); break;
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
  document.querySelectorAll(".nav-item[data-view]").forEach(b => {
    b.addEventListener("click", () => setView(b.dataset.view));
  });

  const searchInput = document.getElementById("search-input");
  const searchClear = document.getElementById("search-clear");
  searchInput.addEventListener("input", () => {
    searchClear.classList.toggle("hidden", !searchInput.value);
  });
  searchClear.addEventListener("click", () => {
    searchInput.value = "";
    searchClear.classList.add("hidden");
    searchInput.focus();
  });
  document.getElementById("search-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const q = searchInput.value.trim();
    if (!q) return;
    setView("search");
    runSearch(q, state.searchSource);
  });

  document.getElementById("refresh-btn").addEventListener("click", () => {
    loadStatus();
    loadCatalog(true);
    if (state.view === "installed") loadInstalled();
    if (state.view === "updates") loadUpdates();
    if (state.view === "files") loadFiles();
    if (state.view === "cleanup") loadCleanup();
    toast("Odświeżono dane");
  });

  document.getElementById("downloads-btn").addEventListener("click", () => toggleDrawer());
  document.getElementById("drawer-close").addEventListener("click", () => toggleDrawer(false));
  document.getElementById("tasks-clear").addEventListener("click", async () => {
    await api("/api/tasks/clear", { method: "POST" });
    loadTasks();
  });

  document.getElementById("modal-close").addEventListener("click", closeModal);
  document.getElementById("modal-overlay").addEventListener("click", (e) => {
    if (e.target.id === "modal-overlay") closeModal();
  });

  document.getElementById("menu-toggle").addEventListener("click", () => {
    const sb = document.getElementById("sidebar");
    const open = sb.classList.toggle("open");
    document.getElementById("sidebar-backdrop").classList.toggle("hidden", !open);
    document.getElementById("menu-toggle").setAttribute("aria-expanded", String(open));
  });
  document.getElementById("sidebar-backdrop").addEventListener("click", closeMobileSidebar);

  document.getElementById("quit-btn").addEventListener("click", async () => {
    try { await api("/api/quit", { method: "POST" }); } catch (_) {}
    window.close();
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      if (!document.getElementById("modal-overlay").classList.contains("hidden")) closeModal();
      else if (!document.getElementById("downloads-drawer").classList.contains("hidden")) toggleDrawer(false);
      else closeMobileSidebar();
    }
    if ((e.ctrlKey || e.metaKey) && (e.key.toLowerCase() === "k" || e.key.toLowerCase() === "f")) {
      e.preventDefault();
      searchInput.focus();
      searchInput.select();
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "r") {
      e.preventDefault();
      document.getElementById("refresh-btn").click();
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "d") {
      e.preventDefault();
      toggleDrawer();
    }
    if ((e.ctrlKey || e.metaKey) && /^[1-7]$/.test(e.key)) {
      const views = ["home", "catalog", "collections", "installed", "updates", "files", "settings"];
      const idx = parseInt(e.key, 10) - 1;
      if (views[idx]) { e.preventDefault(); setView(views[idx]); }
    }
  });

  window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", applyTheme);
}

async function init() {
  wireEvents();
  await loadSettings();
  await Promise.all([loadStatus(), loadCatalog(true), loadTasks()]);
  if (state.settings.autoCheck) {
    api("/api/self-check").then(res => { state.selfUpdate = res; if (res.hasUpdate) render(); }).catch(() => {});
  }
  setInterval(() => {
    api("/api/heartbeat").catch(() => {});
    loadTasks();
  }, 2000);
}

init();
