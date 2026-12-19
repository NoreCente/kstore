#!/usr/bin/env python3
"""Backend sklepu z aplikacjami (Arch / AUR / Flatpak / AppImage).

Każda komenda wypisuje JSON na stdout (komendy długotrwałe: linie tekstu,
postęp jako "PROGRESS <0..1>", wynik jako "RESULT <json>").
Uruchamiany przez shell.qml, ale działa też ręcznie, np.:
    store.py search flatpak firefox
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.error
import urllib.request

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
DATA_HOME = os.environ.get("XDG_DATA_HOME", HOME + "/.local/share")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "kstore")
APPS_DIR = os.path.join(HOME, "Applications")
DB_PATH = os.path.join(APPS_DIR, ".kstore.json")
DESKTOP_DIR = os.path.join(DATA_HOME, "applications")
ICON_DIR = os.path.join(DATA_HOME, "icons/kstore")
FEED_URL = "https://appimage.github.io/feed.json"
APPIMAGE_DB_URL = "https://appimage.github.io/database/"
KSTORE_VERSION = "7.2.1"
SELF_REPO = os.environ.get("KSTORE_REPO", "RedPands2221/kstore")
UA = f"kstore/{KSTORE_VERSION}"
SETTINGS_PATH = os.path.join(os.environ.get("XDG_CONFIG_HOME", HOME + "/.config"), "kstore", "settings.json")
BACKUP_DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME", HOME + "/.config"), "kstore")
LIMIT = 60


def migrate_legacy_paths():
    """Jednorazowo kopiuje dane z dawnej lokalizacji appstore do kstore (bez usuwania oryginałów)."""
    pairs = [
        (os.path.join(os.environ.get("XDG_CONFIG_HOME", HOME + "/.config"), "appstore", "settings.json"), SETTINGS_PATH, False),
        (os.path.join(APPS_DIR, ".appstore.json"), DB_PATH, False),
        (os.path.join(DATA_HOME, "icons/appstore"), ICON_DIR, True),
        (os.path.join(DATA_HOME, "appstore/wine"), os.path.join(DATA_HOME, "kstore/wine"), True),
    ]
    for src, dst, is_dir in pairs:
        if os.path.exists(src) and not os.path.exists(dst):
            try:
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                if is_dir:
                    shutil.copytree(src, dst)
                else:
                    shutil.copy2(src, dst)
            except OSError:
                pass


migrate_legacy_paths()
os.makedirs(CACHE, exist_ok=True)
ENV_C = dict(os.environ, LC_ALL="C")


# ---------------------------------------------------------------- pomocnicze
def out(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False))
    sys.stdout.write("\n")
    sys.stdout.flush()


def say(line):
    print(line, flush=True)


def run(cmd, env=ENV_C, timeout=120):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=timeout)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 127, "", str(e)


def http(url, data=None, headers=None, timeout=20):
    h = {"User-Agent": UA}
    if headers:
        h.update(headers)
    if data is not None and not isinstance(data, bytes):
        data = json.dumps(data).encode()
        h["Content-Type"] = "application/json"
    for attempt in range(3):  # ponów przy chwilowych błędach serwera / sieci
        req = urllib.request.Request(url, data=data, headers=h)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code < 500 or attempt == 2:
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == 2:
                raise
        time.sleep(1.5 * (attempt + 1))


def http_json(url, **kw):
    return json.loads(http(url, **kw))


def cached(name, max_age, fn):
    """Wynik fn() trzymany w ~/.cache/kstore/<name> przez max_age sekund."""
    path = os.path.join(CACHE, name)
    try:
        if time.time() - os.path.getmtime(path) < max_age:
            with open(path) as f:
                return json.load(f)
    except (OSError, ValueError):
        pass
    try:
        data = fn()
    except Exception:
        try:  # brak sieci – użyj starego cache
            with open(path) as f:
                return json.load(f)
        except (OSError, ValueError):
            raise
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f)
    os.replace(tmp, path)
    return data


def has(cmd):
    return shutil.which(cmd) is not None


def aur_helper():
    """AUR helper: yay albo paru (CachyOS często ma paru zamiast yay)."""
    return shutil.which("yay") or shutil.which("paru") or ""


def item(source, id, name, summary="", version="", icon="", icon_name="", installed=False, **extra):
    d = dict(source=source, id=id, name=name, summary=summary or "", version=version or "",
             icon=icon or "", iconName=icon_name or "", installed=bool(installed))
    d.update(extra)
    return d


def rank(items, query, key=lambda x: x["name"]):
    q = query.lower()

    def score(x):
        n = key(x).lower()
        if n == q:
            return 0
        if n.startswith(q):
            return 1
        if q in n:
            return 2
        return 3
    return sorted(items, key=score)


# ---------------------------------------------------------------- Arch / AUR
def pacman_installed():
    """{nazwa: wersja} dla wszystkich zainstalowanych pakietów."""
    code, o, _ = run(["pacman", "-Q"])
    res = {}
    for line in o.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            res[parts[0]] = parts[1]
    return res


def pacman_foreign():
    code, o, _ = run(["pacman", "-Qmq"])
    return set(o.split())


def parse_pacman_info(text):
    """Parsuje wyjście pacman -Si/-Qi (wiele pakietów)."""
    pkgs, cur, last = [], {}, None
    for line in text.splitlines():
        if not line.strip():
            if cur:
                pkgs.append(cur)
            cur, last = {}, None
            continue
        if line.startswith(" ") and last:
            cur[last] += " " + line.strip()
            continue
        if ":" in line:
            k, v = line.split(":", 1)
            last = k.strip()
            cur[last] = v.strip()
    if cur:
        pkgs.append(cur)
    return pkgs


def search_arch(q):
    code, o, _ = run(["pacman", "-Ss", "--", q])
    inst = pacman_installed()
    res = []
    lines = o.splitlines()
    i = 0
    while i < len(lines):
        m = re.match(r"^(\S+)/(\S+) (\S+)", lines[i])
        if m:
            desc = lines[i + 1].strip() if i + 1 < len(lines) and lines[i + 1].startswith(" ") else ""
            repo, name, ver = m.groups()
            res.append(item("arch", name, name, desc, ver, icon_name=name,
                            installed=name in inst, repo=repo))
            i += 2
        else:
            i += 1
    return rank(res, q)[:LIMIT]


def search_aur(q):
    if len(q) < 2:
        return []
    url = "https://aur.archlinux.org/rpc/v5/search/" + urllib.parse.quote(q) + "?by=name-desc"
    data = http_json(url).get("results", [])
    inst = pacman_installed()
    data.sort(key=lambda r: -(r.get("Popularity") or 0))
    data = data[:200]
    res = [item("aur", r["Name"], r["Name"], r.get("Description"), r.get("Version"),
                icon_name=r["Name"], installed=r["Name"] in inst,
                votes=r.get("NumVotes", 0), popularity=round(r.get("Popularity") or 0, 2),
                outOfDate=bool(r.get("OutOfDate")))
           for r in data]
    # najpierw dokładne trafienia w nazwie, potem popularność
    exact = [x for x in res if q.lower() in x["name"].lower()]
    rest = [x for x in res if x not in exact]
    return (rank(exact, q) + rest)[:LIMIT]


# ---------------------------------------------------------------- Flatpak
def flatpak_installed():
    """{app_id: {name, version, installation}}"""
    if not has("flatpak"):
        return {}
    code, o, _ = run(["flatpak", "list", "--app", "--columns=application,name,version,installation"])
    res = {}
    for line in o.splitlines():
        p = line.split("\t")
        if len(p) >= 4:
            res[p[0]] = dict(name=p[1], version=p[2], installation=p[3])
    return res


def flathub_hit(h, inst):
    return item("flatpak", h["app_id"], h.get("name") or h["app_id"], h.get("summary"), "",
                h.get("icon"), installed=h["app_id"] in inst,
                developer=h.get("developer_name") or "",
                verified=bool(h.get("verification_verified")))


def search_flatpak(q):
    data = http_json("https://flathub.org/api/v2/search", data={"query": q, "filters": []})
    inst = flatpak_installed()
    hits = [h for h in data.get("hits", []) if h.get("type", "desktop-application") in ("desktop-application", "console-application")]
    return [flathub_hit(h, inst) for h in hits[:LIMIT]]


# ---------------------------------------------------------------- AppImage
def feed():
    def fetch():
        items = json.loads(http(FEED_URL, timeout=60))["items"]
        slim = []
        for it in items:
            gh = ""
            dl = ""
            for l in it.get("links") or []:
                if l.get("type") == "GitHub":
                    gh = l.get("url", "")
                elif l.get("type") == "Download":
                    dl = l.get("url", "")
            slim.append(dict(
                name=it.get("name", ""), desc=strip_html(it.get("description") or ""),
                cat=it.get("categories") or [], lic=it.get("license") or "",
                icon=(it.get("icons") or [""])[0] or "",
                shots=it.get("screenshots") or [],
                authors=[a.get("name", "") for a in it.get("authors") or []],
                gh=gh, dl=dl))
        return slim
    return cached("appimage-feed-v2.json", 24 * 3600, fetch)


def db_load():
    try:
        with open(DB_PATH) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def db_save(db):
    os.makedirs(APPS_DIR, exist_ok=True)
    tmp = DB_PATH + ".tmp"
    with open(tmp, "w") as f:
        json.dump(db, f, indent=1, ensure_ascii=False)
    os.replace(tmp, DB_PATH)


def appimage_item(it, db):
    inst = db.get(it["name"])
    return item("appimage", it["name"], it["name"], it["desc"].split("\n")[0][:200],
                inst.get("tag", "") if inst else "",
                APPIMAGE_DB_URL + it["icon"] if it["icon"] else "",
                installed=bool(inst), auto=bool(it["gh"]), categories=it["cat"])


def search_appimage(q):
    db = db_load()
    ql = q.lower()
    hits = [it for it in feed() if ql in it["name"].lower() or ql in it["desc"].lower()]
    hits = rank(hits, q)
    # najpierw te, które da się pobrać automatycznie (GitHub)
    hits.sort(key=lambda it: 0 if it["gh"] else 1)
    return [appimage_item(it, db) for it in rank(hits, q)[:LIMIT]]


def gh_release_asset(repo, kind="appimage"):
    """(tag, nazwa, url, rozmiar) najnowszego AppImage (albo .deb amd64) x86_64 z GitHuba."""
    ext = ".deb" if kind == "deb" else ".appimage"
    repo = repo.strip("/")
    if repo.startswith("http"):
        repo = "/".join(urllib.parse.urlparse(repo).path.strip("/").split("/")[:2])
    rels = http_json(f"https://api.github.com/repos/{repo}/releases?per_page=10",
                     headers={"Accept": "application/vnd.github+json"})
    bad = re.compile(r"(arm|aarch64|armhf|armv7|i[36]86|ia32|\.zsync$|\.sha|\.sig$)", re.I)
    for rel in rels:
        if rel.get("draft"):
            continue
        cands = [a for a in rel.get("assets", [])
                 if a["name"].lower().endswith(ext) and not bad.search(a["name"])]
        if not cands:
            continue
        cands.sort(key=lambda a: 0 if re.search(r"x86_64|amd64|x64", a["name"], re.I) else 1)
        a = cands[0]
        # adres API zamiast browser_download_url – github.com potrafi zwracać 504 dla dużych plików
        return rel.get("tag_name") or rel.get("name") or "", a["name"], a.get("url") or a["browser_download_url"], a.get("size", 0)
    if kind == "deb":
        raise RuntimeError("Brak pliku .deb w wydaniach na GitHubie")
    raise RuntimeError("Brak pliku AppImage w wydaniach na GitHubie – spróbuj „Zainstaluj z .deb”")


def download(url, dest, size_hint=0):
    """Pobieranie przez kstore-backend (Go): wiele połączeń naraz, ponowienia, weryfikacja rozmiaru."""
    backend = os.path.join(HERE, "kstore-backend")
    if not os.access(backend, os.X_OK):
        raise RuntimeError("Brak kstore-backend – zbuduj go: cd backend && go build -o ../kstore-backend .")
    sys.stdout.flush()
    rc = subprocess.run([backend, "download", url, dest, str(int(size_hint or 0))], stdout=sys.stdout, stderr=sys.stdout).returncode
    if rc != 0:
        raise RuntimeError("Pobieranie nie powiodło się")


def slug(s):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", s).strip("-") or "app"


def desktop_escape(s):
    return s.replace("\n", " ").strip()


def write_desktop(key, name, comment, exec_path, icon, categories):
    os.makedirs(DESKTOP_DIR, exist_ok=True)
    path = os.path.join(DESKTOP_DIR, "appimage-" + slug(key) + ".desktop")
    runner = os.path.join(HERE, "run-appimage.sh")
    cats = ";".join(c for c in categories if c) + ";" if categories else "Utility;"
    with open(path, "w") as f:
        f.write("[Desktop Entry]\nType=Application\n")
        f.write(f"Name={desktop_escape(name)}\n")
        if comment:
            f.write(f"Comment={desktop_escape(comment)[:200]}\n")
        f.write(f'Exec="{runner}" "{exec_path}" %U\n')
        f.write(f"Icon={icon}\n")
        f.write(f"Categories={cats}\n")
        f.write("Terminal=false\nX-KStore=true\n")
    subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
    return path


def extract_from_appimage(path):
    """Wyciąga .desktop i ikonę z AppImage (uruchamia go z --appimage-extract)."""
    res = {}
    tmp = tempfile.mkdtemp(prefix="kstore-")
    try:
        for pat in ("*.desktop", ".DirIcon", "*.png", "*.svg"):
            subprocess.run([path, "--appimage-extract", pat], cwd=tmp, capture_output=True, timeout=60)
        root = os.path.join(tmp, "squashfs-root")
        if not os.path.isdir(root):
            return res
        for fn in os.listdir(root):
            full = os.path.join(root, fn)
            if fn.endswith(".desktop") and os.path.isfile(full):
                with open(full, errors="replace") as f:
                    for line in f:
                        if "=" in line and not line.startswith("#"):
                            k, v = line.strip().split("=", 1)
                            if k in ("Name", "Comment", "Categories", "Icon") and k not in res:
                                res[k] = v
        icon = os.path.realpath(os.path.join(root, ".DirIcon"))
        if not os.path.isfile(icon) or not icon.startswith(os.path.realpath(root)):
            icon = ""
            name = res.get("Icon", "")
            for fn in os.listdir(root):
                if fn.startswith(name) and fn.endswith((".png", ".svg")):
                    icon = os.path.join(root, fn)
                    break
        if icon:
            os.makedirs(ICON_DIR, exist_ok=True)
            with open(icon, "rb") as f:
                head = f.read(8)
            ext = ".png" if head.startswith(b"\x89PNG") else ".svg"
            dest = os.path.join(ICON_DIR, slug(os.path.basename(path)) + ext)
            shutil.copyfile(icon, dest)
            res["IconFile"] = dest
    except (OSError, subprocess.TimeoutExpired):
        pass
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return res


def appimage_install(name, update=False):
    f = feed()
    it = next((x for x in f if x["name"] == name), None) or next((x for x in f if x["name"].lower() == name.lower()), None)
    if not it:
        raise RuntimeError("Nie ma takiej aplikacji w katalogu AppImageHub")
    name = it["name"]
    if not it["gh"]:
        raise RuntimeError("Ta aplikacja nie ma wydań na GitHubie – pobierz ją ze strony: " + (it["dl"] or "brak linku"))
    say(f"Szukam najnowszego wydania {it['gh']}…")
    tag, fname, url, size = gh_release_asset(it["gh"])
    db = db_load()
    old = db.get(name)
    if update and old and old.get("tag") == tag:
        say("Już najnowsza wersja: " + tag)
        out_result(dict(ok=True, tag=tag))
        return
    os.makedirs(APPS_DIR, exist_ok=True)
    dest = os.path.join(APPS_DIR, slug(name) + ".AppImage")
    part = dest + ".part"
    say(f"Pobieram {fname} ({size / 1048576:.1f} MB)…")
    download(url, part, size)
    os.chmod(part, 0o755)
    os.replace(part, dest)
    # ikona: z katalogu AppImageHub, a gdy brak – z wnętrza AppImage
    icon = ""
    if it["icon"]:
        try:
            os.makedirs(ICON_DIR, exist_ok=True)
            ext = os.path.splitext(it["icon"])[1] or ".png"
            icon = os.path.join(ICON_DIR, slug(name) + ext)
            with open(icon, "wb") as f:
                f.write(http(APPIMAGE_DB_URL + urllib.parse.quote(it["icon"])))
        except Exception:
            icon = ""
    meta = {}
    if not icon:
        say("Wyciągam ikonę z AppImage…")
        meta = extract_from_appimage(dest)
        icon = meta.get("IconFile", "")
    desktop = write_desktop(name, name, it["desc"].split("\n")[0], dest, icon or "application-x-executable",
                            it["cat"] or meta.get("Categories", "").split(";"))
    db[name] = dict(file=dest, tag=tag, repo=it["gh"], icon=icon, desktop=desktop,
                    summary=it["desc"].split("\n")[0][:200], installed=int(time.time()))
    db_save(db)
    say(f"Zainstalowano {name} {tag} w ~/Applications")
    out_result(dict(ok=True, tag=tag))


def github_install(repo, update=False):
    """Instaluje AppImage z najnowszego wydania dowolnego repozytorium GitHub (owner/repo)."""
    repo = repo.strip().strip("/")
    say(f"Szukam najnowszego wydania {repo}…")
    tag, fname, url, size = gh_release_asset(repo)
    key = "github:" + repo
    db = db_load()
    old = db.get(key)
    if update and old and old.get("tag") == tag:
        say("Już najnowsza wersja: " + tag)
        out_result(dict(ok=True, tag=tag))
        return
    try:
        info = http_json("https://api.github.com/repos/" + repo)
    except Exception:
        info = {}
    name = info.get("name") or repo.split("/")[-1]
    os.makedirs(APPS_DIR, exist_ok=True)
    dest = os.path.join(APPS_DIR, slug(name) + ".AppImage")
    part = dest + ".part"
    say(f"Pobieram {fname} ({size / 1048576:.1f} MB)…")
    download(url, part, size)
    os.chmod(part, 0o755)
    os.replace(part, dest)
    say("Wyciągam nazwę i ikonę z AppImage…")
    meta = extract_from_appimage(dest)
    icon = meta.get("IconFile", "")
    if not icon and (info.get("owner") or {}).get("avatar_url"):
        try:
            os.makedirs(ICON_DIR, exist_ok=True)
            icon = os.path.join(ICON_DIR, slug(key) + ".png")
            with open(icon, "wb") as f:
                f.write(http(info["owner"]["avatar_url"] + "&s=128"))
        except Exception:
            icon = ""
    disp = meta.get("Name") or name
    summary = meta.get("Comment") or info.get("description") or ""
    desktop = write_desktop(key, disp, summary, dest, icon or "application-x-executable",
                            meta.get("Categories", "").split(";"))
    db[key] = dict(file=dest, tag=tag, repo=repo, icon=icon, desktop=desktop, summary=summary[:200],
                   installed=int(time.time()), name=disp, source="github")
    db_save(db)
    say(f"Zainstalowano {disp} {tag} w ~/Applications")
    out_result(dict(ok=True, tag=tag))


def gh_item(r, db):
    key = "github:" + r["full_name"]
    return item("github", r["full_name"], r["name"], r.get("description") or "", "",
                ((r.get("owner") or {}).get("avatar_url") or "") + "&s=128", installed=key in db,
                stars=r.get("stargazers_count", 0), cats=[], developer=(r.get("owner") or {}).get("login", ""),
                auto=True, homepage=r.get("html_url", ""))


def search_github(q):
    """Repozytoria GitHub pasujące do zapytania, które publikują AppImage (temat lub opis)."""
    db = db_load()
    res, seen = [], set()
    for query in (f"{q} topic:appimage", f"{q} appimage in:readme,description"):
        try:
            d = http_json("https://api.github.com/search/repositories?sort=stars&per_page=30&q="
                          + urllib.parse.quote(query), headers={"Accept": "application/vnd.github+json"})
        except Exception as e:
            if not res and "403" in str(e):
                raise RuntimeError("Limit zapytań GitHub (10/min) – spróbuj za chwilę")
            continue
        for r in d.get("items", []):
            hay = (r["full_name"] + " " + (r.get("description") or "")).lower()
            if r["full_name"] not in seen and not r.get("archived") and all(w in hay for w in q.lower().split()):
                seen.add(r["full_name"])
                res.append(gh_item(r, db))
        if len(res) >= 40:
            break
    return rank(res, q)[:LIMIT]


def catalog_github():
    def fetch():
        step("Pobieram popularne projekty z GitHuba…")
        seen = {}
        queries = [
            ("topic:appimage", (1, 2, 3)),
            ("topic:linux-app", (1, 2)),
            ("topic:hyprland", (1,)),
            ("topic:wayland", (1,)),
        ]
        for q, pages in queries:
            for page in pages:
                try:
                    url = (f"https://api.github.com/search/repositories?q={urllib.parse.quote(q)}"
                           f"&sort=stars&per_page=100&page={page}")
                    d = http_json(url, headers={"Accept": "application/vnd.github+json"})
                except Exception:
                    break
                items = d.get("items", [])
                if not items:
                    break
                for r in items:
                    if r.get("archived"):
                        continue
                    key = r["full_name"].lower()
                    if key not in seen:
                        seen[key] = r
        out = sorted(seen.values(), key=lambda r: -(r.get("stargazers_count") or 0))
        if not out:
            raise RuntimeError("GitHub niedostępny")
        return [dict(full_name=r["full_name"], name=r["name"], description=r.get("description") or "",
                     owner=dict(login=(r.get("owner") or {}).get("login", ""), avatar_url=(r.get("owner") or {}).get("avatar_url", "")),
                     stargazers_count=r.get("stargazers_count", 0), html_url=r.get("html_url", ""),
                     topics=r.get("topics") or []) for r in out[:500]]
    return cached("cat-github-v2.json", 24 * 3600, fetch)


def appimage_add_local(path):
    """Integruje z menu AppImage pobrany ręcznie (przenosi go do ~/Applications)."""
    path = os.path.abspath(path)
    if not os.path.isfile(path):
        raise RuntimeError("Nie ma takiego pliku")
    os.makedirs(APPS_DIR, exist_ok=True)
    dest = path
    if os.path.dirname(path) != APPS_DIR:
        dest = os.path.join(APPS_DIR, os.path.basename(path))
        shutil.move(path, dest)
    os.chmod(dest, 0o755)
    say("Wyciągam nazwę i ikonę…")
    meta = extract_from_appimage(dest)
    base = re.sub(r"[-_.](x86_64|amd64|x64|linux).*$", "", os.path.basename(dest)[:-9], flags=re.I)
    name = meta.get("Name") or base
    key = name
    desktop = write_desktop(key, name, meta.get("Comment", ""), dest,
                            meta.get("IconFile") or "application-x-executable",
                            meta.get("Categories", "").split(";"))
    db = db_load()
    db[key] = dict(file=dest, tag="", repo="", icon=meta.get("IconFile", ""), desktop=desktop,
                   summary=meta.get("Comment", ""), installed=int(time.time()), local=True)
    db_save(db)
    say(f"Dodano {name} do menu aplikacji")
    out_result(dict(ok=True))


def appimage_remove(name):
    db = db_load()
    e = db.pop(name, None)
    if not e:
        raise RuntimeError("Ta aplikacja nie jest zainstalowana")
    for k in ("file", "desktop", "icon"):
        p = e.get(k)
        if p and os.path.isfile(p) and (p.startswith(APPS_DIR) or p.startswith(DESKTOP_DIR) or p.startswith(ICON_DIR)):
            os.remove(p)
    db_save(db)
    subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
    say(f"Usunięto {name}")
    out_result(dict(ok=True))


def out_result(d):
    say("RESULT " + json.dumps(d, ensure_ascii=False))


def gh_deb(repo):
    """Pobiera najnowszy .deb (amd64) z wydań GitHub do ~/.cache/kstore/deb i wypisuje ścieżkę."""
    tag, fname, url, size = gh_release_asset(repo, "deb")
    d = os.path.join(CACHE, "deb")
    os.makedirs(d, exist_ok=True)
    dest = os.path.join(d, slug(fname))
    say(f"Pobieram {fname} ({size / 1048576:.1f} MB)…")
    download(url, dest + ".part", size)
    os.replace(dest + ".part", dest)
    print("DEBFILE " + dest, flush=True)


def deb_control(path):
    """Pola z pliku control w .deb (Package, Version, Description…)."""
    try:
        a = subprocess.run(["bsdtar", "-xOf", path, "control.tar.*"], capture_output=True, timeout=60)
        b = subprocess.run(["bsdtar", "-xOf", "-", "./control"], input=a.stdout, capture_output=True, timeout=30)
        res, last = {}, None
        for line in b.stdout.decode("utf-8", "replace").splitlines():
            if line[:1] in (" ", "\t") and last:
                continue
            if ":" in line:
                k, v = line.split(":", 1)
                last = k.strip()
                res[last] = v.strip()
        return res
    except (OSError, subprocess.TimeoutExpired):
        return {}


# Debian → Arch: najczęstsze biblioteki z pakietów .deb (Electron, GTK, Qt, WebKit…)
DEB_MAP = {
    "libc6": "glibc", "libgcc-s1": "gcc-libs", "libgcc1": "gcc-libs", "libstdc++6": "gcc-libs",
    "libasound2": "alsa-lib", "libasound2t64": "alsa-lib", "libatk-bridge2.0-0": "at-spi2-core",
    "libatk1.0-0": "at-spi2-core", "libatspi2.0-0": "at-spi2-core", "libcairo2": "cairo", "libcups2": "libcups",
    "libdbus-1-3": "dbus", "libexpat1": "expat", "libgbm1": "mesa", "libgl1": "libglvnd", "libegl1": "libglvnd",
    "libgdk-pixbuf-2.0-0": "gdk-pixbuf2", "libgdk-pixbuf2.0-0": "gdk-pixbuf2", "libglib2.0-0": "glib2",
    "libglib2.0-bin": "glib2", "libgtk-3-0": "gtk3", "libgtk-4-1": "gtk4", "libgtk2.0-0": "gtk2",
    "libnotify4": "libnotify", "libnspr4": "nspr", "libnss3": "nss", "libpango-1.0-0": "pango",
    "libpangocairo-1.0-0": "pango", "libssl3": "openssl", "libssl1.1": "openssl-1.1", "libudev1": "systemd-libs",
    "libusb-1.0-0": "libusb", "libx11-6": "libx11", "libx11-xcb1": "libx11", "libxcb1": "libxcb",
    "libxcb-dri3-0": "libxcb", "libxcomposite1": "libxcomposite", "libxdamage1": "libxdamage", "libxext6": "libxext",
    "libxfixes3": "libxfixes", "libxkbcommon0": "libxkbcommon", "libxrandr2": "libxrandr", "libxss1": "libxss",
    "libxtst6": "libxtst", "libxi6": "libxi", "libxrender1": "libxrender", "libxcursor1": "libxcursor",
    "libxinerama1": "libxinerama", "libdrm2": "libdrm", "libsecret-1-0": "libsecret", "libuuid1": "util-linux-libs",
    "libappindicator3-1": "libappindicator-gtk3", "libayatana-appindicator3-1": "libayatana-appindicator",
    "libwebkit2gtk-4.1-0": "webkit2gtk-4.1", "libwebkit2gtk-4.0-37": "webkit2gtk", "libjavascriptcoregtk-4.1-0": "webkit2gtk-4.1",
    "libsoup-3.0-0": "libsoup3", "libsoup2.4-1": "libsoup", "libpulse0": "libpulse", "libvulkan1": "vulkan-icd-loader",
    "mesa-vulkan-drivers": "vulkan-icd-loader", "vulkan-icd": "vulkan-icd-loader", "libfontconfig1": "fontconfig",
    "libfreetype6": "freetype2", "zlib1g": "zlib", "libpng16-16": "libpng", "libjpeg8": "libjpeg-turbo",
    "libjpeg62-turbo": "libjpeg-turbo", "libcurl4": "curl", "libcurl3-gnutls": "curl", "libsqlite3-0": "sqlite",
    "libkrb5-3": "krb5", "libgssapi-krb5-2": "krb5", "libtss2-esys-3.0.2-0": "tpm2-tss", "libtss2-mu0": "tpm2-tss",
    "libtss2-tcti-device0": "tpm2-tss", "libqt5core5a": "qt5-base", "libqt5gui5": "qt5-base", "libqt5widgets5": "qt5-base",
    "libqt6core6": "qt6-base", "libqt6gui6": "qt6-base", "libqt6widgets6": "qt6-base", "libsdl2-2.0-0": "sdl2",
    "libopenal1": "openal", "libgstreamer1.0-0": "gstreamer", "libgstreamer-plugins-base1.0-0": "gst-plugins-base-libs",
    "libpipewire-0.3-0": "libpipewire", "libwayland-client0": "wayland", "libwayland-server0": "wayland",
    "libpci3": "pciutils", "libnuma1": "numactl", "libcap2": "libcap", "libsystemd0": "systemd-libs",
    "libavahi-client3": "avahi", "libavahi-common3": "avahi", "libxshmfence1": "libxshmfence", "libxkbfile1": "libxkbfile",
    "libayatana-ido3-0.4-0": "libayatana-ido", "libdbusmenu-glib4": "libdbusmenu-glib", "libdbusmenu-gtk3-4": "libdbusmenu-gtk3",
    "libqt6network6": "qt6-base", "libqt6svg6": "qt6-svg", "libqt6qml6": "qt6-declarative", "libqt6quick6": "qt6-declarative",
    "libqt6multimedia6": "qt6-multimedia", "libicu74": "icu", "libicu76": "icu", "libxml2": "libxml2", "libxslt1.1": "libxslt",
    "libfuse2": "fuse2", "libfuse2t64": "fuse2", "libcurl4t64": "curl", "libglib2.0-0t64": "glib2", "libgtk-3-0t64": "gtk3",
    "libpng16-16t64": "libpng", "libssl3t64": "openssl", "libtiff6": "libtiff", "libwebp7": "libwebp",
    "libvpx9": "libvpx", "libopus0": "opus", "libvorbis0a": "libvorbis", "libflac12t64": "flac",
    "libgcrypt20": "libgcrypt", "libgpg-error0": "libgpg-error", "liblzma5": "xz", "xz-utils": "xz",
    "libbz2-1.0": "bzip2", "libffi8": "libffi", "libpcre2-8-0": "pcre2", "libxml2": "libxml2", "libxslt1.1": "libxslt",
    "libevent-2.1-7": "libevent", "libnghttp2-14": "libnghttp2", "libharfbuzz0b": "harfbuzz", "libepoxy0": "libepoxy",
    "python3": "python", "default-jre": "jre-openjdk", "libgnome-keyring0": "libgnome-keyring",
}


def deb_build(path):
    """Buduje pakiet Arch z pliku .deb (makepkg, bez roota) i wypisuje „PKGFILE <ścieżka>”."""
    ctl = deb_control(path)
    name = re.sub(r"[^a-z0-9@._+-]", "-", (ctl.get("Package") or "").lower()).strip("-")
    if not name:
        raise RuntimeError("To nie wygląda na prawidłowy plik .deb")
    ver = re.sub(r"^\d+:", "", ctl.get("Version") or "1")
    ver = re.sub(r"[^A-Za-z0-9._+]", "_", ver) or "1"
    arch = {"amd64": "x86_64", "all": "any"}.get(ctl.get("Architecture", "amd64"), "")
    if not arch:
        raise RuntimeError("Ten pakiet jest na inną architekturę: " + ctl.get("Architecture", "?"))
    say(f"Pakiet {name} {ver} – tłumaczę zależności…")
    say("PROGRESS 0.05")
    deps, missing = [], []
    for group in (ctl.get("Depends", "") + "," + ctl.get("Pre-Depends", "")).split(","):
        alts = [re.sub(r"\(.*?\)|:any|\[.*?\]", "", a).strip() for a in group.split("|")]
        alts = [a for a in alts if a]
        if not alts:
            continue
        got = None
        for a in alts:
            cand = DEB_MAP.get(a) or (a if run(["pacman", "-Si", a])[0] == 0 else None)
            if cand:
                got = cand
                break
        if got and got not in deps and (run(["pacman", "-Si", got])[0] == 0 or run(["pacman", "-Q", got])[0] == 0):
            deps.append(got)
        else:
            missing.append(alts[0])
    say("Zależności Arch: " + (", ".join(deps) or "brak"))
    if missing:
        say("Pominięte (brak odpowiednika w Arch): " + ", ".join(missing))
    bdir = os.path.join(CACHE, "debbuild", name)
    shutil.rmtree(bdir, ignore_errors=True)
    os.makedirs(bdir)
    os.symlink(os.path.abspath(path), os.path.join(bdir, "package.deb"))
    def q(x):
        return "'" + str(x).replace("'", "'\\''") + "'"
    desc = (ctl.get("Description") or name).split("\n")[0][:200]
    with open(os.path.join(bdir, "PKGBUILD"), "w") as f:
        f.write(f"""# Wygenerowane przez KStore z pliku {os.path.basename(path)}
pkgname={name}
pkgver={ver}
pkgrel=1
pkgdesc={q(desc + " (z pakietu .deb)")}
arch=({arch})
url={q(ctl.get("Homepage", ""))}
license=('custom')
depends=({" ".join(q(d) for d in deps)})
options=('!strip' '!debug' 'emptydirs')
source=('package.deb')
noextract=('package.deb')
sha256sums=('SKIP')

package() {{
    cd "$srcdir"
    bsdtar -xOf package.deb 'data.tar.*' | bsdtar -xpf - -C "$pkgdir"
    chmod 755 "$pkgdir"
}}
""")
    say("Buduję pakiet Arch (rozpakowanie, bez kompresji)…")
    say("PROGRESS 0.2")
    env = dict(os.environ, PKGEXT=".pkg.tar", PKGDEST=bdir, SRCDEST=bdir, BUILDDIR=bdir)
    p = subprocess.run(["makepkg", "-f", "--nodeps", "--noconfirm", "--skipinteg"], cwd=bdir, env=env,
                       stdout=sys.stdout, stderr=sys.stdout)
    if p.returncode != 0:
        raise RuntimeError("makepkg nie zbudował pakietu")
    pkgs = [f for f in os.listdir(bdir) if f.startswith(name + "-") and ".pkg.tar" in f]
    if not pkgs:
        raise RuntimeError("Brak zbudowanego pakietu")
    say("PROGRESS 0.75")
    print("PKGFILE " + os.path.join(bdir, pkgs[0]), flush=True)


def local_debs():
    inst = pacman_installed()
    res = []
    for d in (HOME + "/Downloads", HOME + "/Pobrane"):
        try:
            for fn in sorted(os.listdir(d)):
                p = os.path.join(d, fn)
                if fn.lower().endswith(".deb") and os.path.isfile(p):
                    ctl = deb_control(p)
                    pkg = (ctl.get("Package") or "").lower()
                    if pkg and pkg in inst:
                        continue  # już zainstalowany (debtap nadaje pakietowi tę samą nazwę)
                    name = pkg or re.sub(r"[_-]\d.*$", "", re.sub(r"[-_.](x86_64|amd64|x64|linux)$", "", fn[:-4], flags=re.I)) or fn[:-4]
                    res.append(item("deb", p, name, (ctl.get("Description") or "").split("\n")[0][:150] or d.replace(HOME, "~") + "/" + fn,
                                    ctl.get("Version", ""), "", icon_name=pkg or "application-x-deb", installed=False,
                                    size=os.path.getsize(p), file=d.replace(HOME, "~") + "/" + fn))
        except OSError:
            pass
    return res


def local_appimages():
    """AppImage w ~/Applications i Pobranych, które nie są jeszcze zintegrowane."""
    db = db_load()
    known = {e.get("file") for e in db.values()}
    dirs = [APPS_DIR, HOME + "/Downloads", HOME + "/Pobrane"]
    res = []
    for d in dirs:
        try:
            for fn in sorted(os.listdir(d)):
                p = os.path.join(d, fn)
                if fn.lower().endswith(".appimage") and os.path.isfile(p) and p not in known:
                    res.append(item("appimage-local", p, fn[:-9], d.replace(HOME, "~"), "", "",
                                    icon_name="application-x-executable", installed=False,
                                    size=os.path.getsize(p)))
        except OSError:
            pass
    return res


# ---------------------------------------------------------------- pełny katalog
CATS = {"graphics": "graphics", "audiovideo": "multimedia", "audio": "multimedia", "video": "multimedia",
        "game": "games", "games": "games", "network": "internet", "office": "office",
        "development": "development", "education": "education", "science": "science",
        "system": "system", "settings": "system", "utility": "utility", "utilities": "utility"}


def norm_cats(cats):
    res = []
    for c in cats or []:
        k = CATS.get(str(c).lower().replace(" ", ""))
        if k and k not in res:
            res.append(k)
    return res


def step(msg):
    sys.stderr.write("STEP " + msg + "\n")
    sys.stderr.flush()


def catalog_flathub():
    def fetch():
        step("Pobieram katalog Flathub…")
        hits, page = [], 1
        while page <= 30:
            d = http_json(f"https://flathub.org/api/v2/collection/popular?page={page}&per_page=250", timeout=40)
            hits += d.get("hits", [])
            if page >= (d.get("totalPages") or 1):
                break
            page += 1
        out = []
        for h in hits:
            if h.get("type", "desktop-application") not in ("desktop-application", "console-application"):
                continue
            out.append(dict(id=h["app_id"], name=h.get("name") or h["app_id"], summary=h.get("summary") or "",
                            icon=h.get("icon") or "", cats=norm_cats([h.get("main_categories")] + (h.get("sub_categories") or [])),
                            dev=h.get("developer_name") or "", verified=bool(h.get("verification_verified")),
                            pop=h.get("installs_last_month") or 0))
        return out
    return cached("cat-flathub.json", 24 * 3600, fetch)


def mirror_url(repo):
    try:
        with open("/etc/pacman.d/mirrorlist") as f:
            for line in f:
                m = re.match(r"^\s*Server\s*=\s*(\S+)", line)
                if m:
                    return m[1].replace("$repo", repo).replace("$arch", "x86_64")
    except OSError:
        pass
    return f"https://geo.mirror.pkgbuild.com/{repo}/os/x86_64"


def catalog_arch():
    """Aplikacje z repozytoriów Arch na podstawie danych AppStream (archlinux-appstream-data),
    pobieranych do cache bez instalacji pakietu. Ikony JXL konwertowane do PNG (djxl)."""
    code, o, _ = run(["pacman", "-Si", "archlinux-appstream-data"])
    info = (parse_pacman_info(o) or [{}])[0]
    ver = info.get("Version", "")
    base = os.path.join(CACHE, "arch-appstream")
    stamp = os.path.join(base, "version")
    out_path = os.path.join(base, "apps.json")
    try:
        if open(stamp).read().strip() == ver and os.path.exists(out_path):
            with open(out_path) as f:
                return json.load(f)
    except OSError:
        pass
    if not ver:
        raise RuntimeError("brak archlinux-appstream-data w bazie pacmana")
    step("Pobieram katalog aplikacji Arch (AppStream)…")
    os.makedirs(base, exist_ok=True)
    pkg = os.path.join(base, "data.pkg.tar.zst")
    url = f"{mirror_url('extra')}/archlinux-appstream-data-{ver}-any.pkg.tar.zst"
    with open(pkg, "wb") as f:
        f.write(http(url, timeout=120))
    ex = os.path.join(base, "x")
    shutil.rmtree(ex, ignore_errors=True)
    os.makedirs(ex)
    subprocess.run(["bsdtar", "-xf", pkg, "-C", ex, "usr/share/swcatalog/xml",
                    "--include", "usr/share/swcatalog/xml/*",
                    "--include", "usr/share/swcatalog/icons/*/64x64/*"], capture_output=True)
    subprocess.run(["bsdtar", "-xf", pkg, "-C", ex, "--include", "usr/share/swcatalog/*"], capture_output=True)
    os.remove(pkg)
    import gzip
    import xml.etree.ElementTree as ET
    apps = {}
    icons_dir = os.path.join(base, "icons")
    os.makedirs(icons_dir, exist_ok=True)
    to_convert = []
    for repo in ("core", "extra", "multilib"):
        xp = os.path.join(ex, "usr/share/swcatalog/xml", repo + ".xml.gz")
        if not os.path.exists(xp):
            continue
        with gzip.open(xp) as f:
            root = ET.parse(f).getroot()
        for c in root.findall("component"):
            if c.get("type") not in ("desktop-application", "desktop", "console-application"):
                continue
            pkgname = c.findtext("pkgname")
            if not pkgname or pkgname in apps:
                continue
            name = next((n.text for n in c.findall("name") if not n.get("{http://www.w3.org/XML/1998/namespace}lang")), None) or pkgname
            summ = next((n.text for n in c.findall("summary") if not n.get("{http://www.w3.org/XML/1998/namespace}lang")), None) or ""
            cats = [x.text for x in c.findall("categories/category")]
            icon = ""
            for ic in c.findall("icon"):
                if ic.get("type") == "cached" and ic.text:
                    src = os.path.join(ex, "usr/share/swcatalog/icons", f"archlinux-arch-{repo}", "64x64", ic.text)
                    if os.path.exists(src):
                        dst = os.path.join(icons_dir, os.path.splitext(ic.text)[0] + ".png")
                        if src.endswith(".png"):
                            shutil.copyfile(src, dst)
                        else:
                            to_convert.append((src, dst))
                        icon = "file://" + dst
                        break
            apps[pkgname] = dict(id=pkgname, name=name.strip(), summary=summ.strip(), icon=icon,
                                 cats=norm_cats(cats), repo=repo, appid=c.findtext("id") or "")
    if to_convert and has("djxl"):
        step(f"Przygotowuję ikony Arch ({len(to_convert)})…")
        for src, dst in to_convert:  # po kolei – bez równoległości (RAM)
            subprocess.run(["djxl", src, dst, "--quiet"], capture_output=True)
    for a in apps.values():
        if a["icon"] and not os.path.exists(a["icon"][7:]):
            a["icon"] = ""
    shutil.rmtree(ex, ignore_errors=True)
    res = list(apps.values())
    with open(out_path, "w") as f:
        json.dump(res, f)
    with open(stamp, "w") as f:
        f.write(ver)
    return res


def arch_popularity():
    """{pakiet: popularność %} z pkgstats.archlinux.de (najpopularniejsze 6000)."""
    def fetch():
        step("Pobieram statystyki popularności (pkgstats)…")
        pop = {}
        for off in range(0, 6000, 250):
            for attempt in range(2):
                try:
                    d = http_json(f"https://pkgstats.archlinux.de/api/packages?limit=250&offset={off}", timeout=30)
                    break
                except Exception:
                    d = {}
                    time.sleep(1)
            for p in d.get("packagePopularities", []):
                pop[p["name"]] = p.get("popularity", 0)
        if not pop:
            raise RuntimeError("pkgstats niedostępne")
        return pop
    try:
        return cached("arch-popularity.json", 7 * 24 * 3600, fetch)
    except Exception:
        return {}


AUR_CAT_RULES = [
    ("games", re.compile(r"\b(game|gaming|steam|proton|lutris|heroic|wine|minecraft|launcher|emulator|retro|fps|rpg|chess|tetris|godot|roblox|sober|vinegar|mangohud|gamescope|gamemode|mod|mods|modding|beammp|beamng|r2modman|thunderstore|nexus|reshade|vkbasalt|lsfg|pcsx2|rpcs3|duckstation|cemu|dolphin|ppsspp|openmw|gzdoom|devilution)\b", re.I)),
    ("development", re.compile(r"\b(ide|editor|compiler|sdk|git|debug|programming|developer|agentic|antigravity|agy|python|rust|golang|node|npm|docker|kubernetes|neovim|vim|vscode|vscodium|zed|cursor|claude|copilot|api|postman|bruno|database|sql|terminal|shell|lsp|clang|cmake|dev|blockbench)\b", re.I)),
    ("graphics", re.compile(r"\b(image|photo|paint|draw|svg|vector|3d|cad|blender|gimp|krita|inkscape|design|figma|screenshot|color|palette|upscale|upscaler|model|render|raw|exif|font)\b", re.I)),
    ("multimedia", re.compile(r"\b(video|audio|music|player|mp3|flac|stream|streaming|podcast|radio|spotify|youtube|ffmpeg|obs|record|editor|daw|synth|codec|subtitle|plex|jellyfin|stremio|tv|media|sound|pipewire|pulse|losslesscut)\b", re.I)),
    ("internet", re.compile(r"\b(browser|web|http|vpn|proxy|torrent|mail|email|chat|discord|slack|telegram|signal|matrix|irc|ssh|ftp|sync|cloud|drive|dns|network|wifi|bluetooth|vesktop|equibop|zen-browser|chrome|brave|firefox|vivaldi|floorp|opera|arc|rustdesk|localsend|moonlight|sunshine)\b", re.I)),
    ("office", re.compile(r"\b(office|pdf|document|markdown|note|notes|obsidian|logseq|notion|calendar|todo|task|spreadsheet|writer|presentation|latex|tex|book|ebook|reader|anki|dictionary|translate)\b", re.I)),
    ("science", re.compile(r"\b(science|math|physics|chemistry|bio|gis|map|astronomy|matlab|julia|jupyter|ai|llm|ollama|cuda|rocm|neural|machine learning|whisper|stable diffusion)\b", re.I)),
    ("education", re.compile(r"\b(education|learn|learning|flashcard|course|quiz|typing|school|university|study|language)\b", re.I)),
    ("system", re.compile(r"\b(kernel|driver|nvidia|amdgpu|bootloader|grub|limine|systemd|hyprland|sway|wayland|xorg|wm|compositor|bar|waybar|rofi|launcher|theme|cursor|icon|gtk|qt|monitor|backup|snapshot|btrfs|timeshift|firewall|security|antivirus|polkit|daemon|service|pacman|aur|yay|paru|rgb|openrgb|cooling|coolercontrol|fan|gpu|overclock|lact|corectrl|sched|scx|remap)\b", re.I)),
    ("utility", re.compile(r"\b(tool|utility|cli|archive|zip|clipboard|password|keepass|bitwarden|calculator|converter|finder|search|file manager|rename|diff|monitor|benchmark|disk|usb|iso|etcher|ventoy|qr|timer|clock|weather)\b", re.I)),
]


def categorize_aur(name, summary):
    text = f"{name} {summary}"
    cats = []
    for cat, rx in AUR_CAT_RULES:
        if rx.search(text):
            cats.append(cat)
            if len(cats) >= 2:
                break
    return cats or ["utility"]


def catalog_aur(top=5000):
    def fetch():
        step("Pobieram listę pakietów AUR…")
        import gzip
        raw = gzip.decompress(http("https://aur.archlinux.org/packages-meta-v1.json.gz", timeout=120))
        data = json.loads(raw)
        del raw
        data = [d for d in data if (d.get("Popularity") or 0) > 0]
        data.sort(key=lambda d: -(d.get("Popularity") or 0))
        return [dict(id=d["Name"], name=d["Name"], summary=d.get("Description") or "", version=d.get("Version") or "",
                     pop=round(d.get("Popularity") or 0, 3), votes=d.get("NumVotes", 0)) for d in data[:top]]
    return cached("cat-aur-v2.json", 24 * 3600, fetch)


EXTRA_ARCH_CATALOG = [
    dict(id="antigravity", name="Antigravity", summary="Google Antigravity 2.0 – wieloagentowa platforma programistyczna",
         icon_name="antigravity", cats=["development", "science"], developer="Google", rank=15),
    dict(id="antigravity-cli", name="Antigravity CLI", summary="Towarzyszące narzędzie CLI dla Google Antigravity (agy)",
         icon_name="antigravity", cats=["development", "science"], developer="Google", rank=30),
    dict(id="prismlauncher", name="Prism Launcher", summary="Wieloinstancjowy launcher Minecraft open-source (Fabric, Forge, NeoForge, Modrinth, CurseForge)",
         icon_name="org.prismlauncher.PrismLauncher", cats=["games"], developer="Prism Launcher", rank=40),
    dict(id="modrinth-app", name="Modrinth App", summary="Nowoczesny launcher Minecraft do modów i paczek modów Modrinth",
         icon_name="modrinth", cats=["games"], developer="Modrinth", rank=42),
    dict(id="heroic-games-launcher", name="Heroic Games Launcher", summary="Open-source launcher do Epic Games, GOG i Amazon Games z obsługą Proton/Wine",
         icon_name="com.heroicgameslauncher.hgl", cats=["games"], developer="Heroic", rank=20),
    dict(id="faugus-launcher", name="Faugus Launcher", summary="Lekki launcher gier Windows dla Linuksa (UMU / Proton)",
         icon_name="lutris", cats=["games"], developer="Faugus", rank=26),
    dict(id="protontricks", name="Protontricks", summary="Narzędzie winetricks do prefiksów Proton (Steam) – zależności i poprawki do gier",
         icon_name="com.github.Matoking.protontricks", cats=["games", "utility"], developer="Matoking", rank=32),
    dict(id="protonup-qt", name="ProtonUp-Qt", summary="Instalator i menedżer GE-Proton, Luxtorpeda i Boxtron dla Steam i Lutris",
         icon_name="protonup-qt", cats=["games", "utility"], developer="DavidoTek", rank=34),
    dict(id="protonplus", name="ProtonPlus", summary="Nowoczesny menedżer narzędzi zgodności Proton / Wine / DXVK",
         icon_name="protonplus", cats=["games", "utility"], developer="Vysp3r", rank=36),
    dict(id="obs-vkcapture", name="OBS VkCapture", summary="Przechwytywanie gier Vulkan i OpenGL dla OBS Studio bez spadku FPS",
         icon_name="com.obsproject.Studio", cats=["games", "multimedia"], developer="nowrep", rank=46),
    dict(id="lact", name="LACT", summary="Kontrola GPU (AMD/NVIDIA/Intel): taktowania, krzywe wentylatorów, limity mocy",
         icon_name="preferences-system-performance", cats=["system", "utility"], developer="ilya-zlobintsev", rank=38),
    dict(id="corectrl", name="CoreCtrl", summary="Profile wydajności i napięć CPU/GPU per aplikacja",
         icon_name="corectrl", cats=["system", "utility"], developer="CoreCtrl", rank=44),
    dict(id="coolercontrol", name="CoolerControl", summary="Monitorowanie temperatur i krzywe wentylatorów / chłodzenia wodnego",
         icon_name="org.coolercontrol.CoolerControl", cats=["system", "utility"], developer="CoolerControl", rank=47),
    dict(id="openrgb", name="OpenRGB", summary="Sterowanie podświetleniem RGB klawiatur, myszek, płyt i kart bez oprogramowania producenta",
         icon_name="openrgb", cats=["system", "utility"], developer="OpenRGB", rank=49),
    dict(id="sunshine", name="Sunshine", summary="Host streamingu gier o niskim opóźnieniu dla Moonlight",
         icon_name="com.moonlight_stream.Moonlight", cats=["games", "multimedia"], developer="LizardByte", rank=50),
    dict(id="moonlight-qt", name="Moonlight", summary="Klient streamingu gier 4K/HDR z PC na inne urządzenia",
         icon_name="com.moonlight_stream.Moonlight", cats=["games", "internet"], developer="Moonlight", rank=51),
    dict(id="equibop", name="Equibop", summary="Klient Discord z wbudowanym Equicord i poprawkami dla Linuksa/Waylanda",
         icon_name="discord", cats=["internet"], developer="Equicord", rank=28),
    dict(id="ghostty", name="Ghostty", summary="Szybki, natywny emulator terminala z akceleracją GPU",
         icon_name="com.mitchellh.ghostty", cats=["development", "system"], developer="Mitchell Hashimoto", rank=24),
    dict(id="zed", name="Zed", summary="Błyskawiczny edytor kodu i narzędzie do współpracy w czasie rzeczywistym",
         icon_name="zed", cats=["development"], developer="Zed Industries", rank=22),
    dict(id="rustdesk", name="RustDesk", summary="Open-source pulpit zdalny napisany w Rust",
         icon_name="rustdesk", cats=["internet", "utility"], developer="RustDesk", rank=39),
    dict(id="dolphin-emu", name="Dolphin Emulator", summary="Emulator konsol Nintendo GameCube i Wii z obsługą HD i modów tekstur",
         icon_name="dolphin-emu", cats=["games"], developer="Dolphin Team", rank=53),
    dict(id="ppsspp", name="PPSSPP", summary="Szybki emulator konsoli PSP z obsługą wyższej rozdzielczości i shaderów",
         icon_name="org.ppsspp.PPSSPP", cats=["games"], developer="PPSSPP", rank=54),
    dict(id="openmw", name="OpenMW", summary="Open-source silnik dla The Elder Scrolls III: Morrowind i nowoczesnych modów",
         icon_name="org.openmw.OpenMW.OpenCS", cats=["games"], developer="OpenMW", rank=56),
]

EXTRA_AUR_CATALOG = [
    # BeamMP i menedżery modów / nakładki shaderów
    dict(id="beammp-launcher", name="BeamMP Launcher", summary="Oficjalny natywny launcher multiplayer BeamMP dla gry BeamNG.drive",
         icon_name="applications-games", cats=["games", "internet"], developer="BeamMP", rank=12),
    dict(id="r2modman-bin", name="r2modman", summary="Menedżer modów Thunderstore dla Lethal Company, Risk of Rain 2, Valheim i innych gier",
         icon_name="applications-games", cats=["games", "utility"], developer="ebkr", rank=16),
    dict(id="nexusmods-app-bin", name="Nexus Mods App", summary="Nowy oficjalny menedżer modów od Nexus Mods dla Linuksa i Windows",
         icon_name="applications-games", cats=["games", "utility"], developer="Nexus Mods", rank=18),
    dict(id="gale-bin", name="Gale Mod Manager", summary="Lekki, nowoczesny klient Thunderstore do zarządzania paczkami modów",
         icon_name="applications-games", cats=["games", "utility"], developer="Kesomannen", rank=25),
    dict(id="limo", name="Limo Mod Manager", summary="Prosty menedżer modów Qt dla gier na Linuksie (Nexus / profile)",
         icon_name="applications-games", cats=["games", "utility"], developer="limo-dev", rank=35),
    dict(id="modorganizer2-installer-bin", name="Mod Organizer 2 Installer", summary="Instalator Mod Organizer 2 dla gier Bethesda (Skyrim, Fallout) pod Protonem",
         icon_name="applications-games", cats=["games", "utility"], developer="rockerbacon", rank=37),
    dict(id="hedgemodmanager-bin", name="HedgeModManager", summary="Menedżer modów i kodów społeczności dla gier na silniku Hedgehog Engine",
         icon_name="applications-games", cats=["games", "utility"], developer="thesupersonic16", rank=57),
    dict(id="steamtinkerlaunch", name="SteamTinkerLaunch", summary="Wrapper dla Steam: ReShade, mody, mangohud, własne skrypty i tweaki uruchamiania",
         icon_name="steam", cats=["games", "utility"], developer="sonic2kk", rank=27),
    dict(id="vkbasalt", name="vkBasalt", summary="Warstwa post-processingu Vulkan: CAS sharpening, FXAA, SMAA, LUT i shadery ReShade",
         icon_name="preferences-desktop-display", cats=["games", "graphics"], developer="DadSchoorse", rank=29),
    dict(id="reshade-steam-proton-git", name="ReShade for Proton", summary="Instalator ReShade i shaderów wizualnych do gier uruchamianych przez Steam / Proton",
         icon_name="preferences-desktop-display", cats=["games", "graphics"], developer="kevinlekiller", rank=31),
    dict(id="lsfg-vk", name="lsfg-vk", summary="Generowanie klatek (Lossless Scaling Frame Generation) w grach na Linuksie",
         icon_name="speedometer", cats=["games", "system"], developer="PancakeTAS", rank=33),
    # Emulatory i silniki gier open-source
    dict(id="pcsx2", name="PCSX2", summary="Emulator konsoli PlayStation 2 z obsługą HD, wide-screen i patchy",
         icon_name="PCSX2", cats=["games"], developer="PCSX2", rank=41),
    dict(id="rpcs3-bin", name="RPCS3", summary="Open-source emulator konsoli PlayStation 3",
         icon_name="rpcs3", cats=["games"], developer="RPCS3", rank=43),
    dict(id="duckstation-qt-bin", name="DuckStation", summary="Szybki i dokładny emulator PlayStation 1 (PSX) z podbijaniem rozdzielczości",
         icon_name="applications-games", cats=["games"], developer="Stenzek", rank=44),
    dict(id="cemu", name="Cemu", summary="Emulator konsoli Nintendo Wii U z pakietami graficznymi i modami",
         icon_name="applications-games", cats=["games"], developer="Cemu", rank=46),
    dict(id="gzdoom", name="GZDoom", summary="Nowoczesny port silnika Doom obsługujący tysiące modów społeczności",
         icon_name="applications-games", cats=["games"], developer="ZDoom", rank=52),
    dict(id="devilutionx", name="DevilutionX", summary="Open-source port Diablo i Hellfire z poprawkami HD i multiplayerem",
         icon_name="applications-games", cats=["games"], developer="diasurgical", rank=59),
    # Narzędzia systemowe i sprzęt
    dict(id="input-remapper", name="Input Remapper", summary="Mapowanie klawiszy, makr, myszek i padów dla X11 oraz Wayland",
         icon_name="input-gaming", cats=["system", "utility"], developer="sezanzeb", rank=48),
    dict(id="scx-manager-bin", name="SCX Manager", summary="Graficzny menedżer schedulerów sched_ext (CachyOS) dla niższego input laga",
         icon_name="preferences-system-performance", cats=["system", "utility"], developer="CachyOS", rank=50),
    dict(id="bottles", name="Bottles", summary="Wygodne zarządzanie środowiskami Wine / Proton i instalatorami Windows",
         icon_name="com.usebottles.bottles", cats=["games", "utility"], developer="Bottles", rank=23),
    # Aplikacje kreatywne, dev i codzienne
    dict(id="antigravity-ide", name="Antigravity IDE", summary="Agentowe środowisko programistyczne Google (IDE)",
         icon_name="antigravity", cats=["development", "science"], developer="Google", rank=45),
    dict(id="minecraft-launcher", name="Minecraft Launcher", summary="Oficjalny launcher Minecraft od Mojang / Microsoft",
         icon_name="minecraft-launcher", cats=["games"], developer="Mojang Studios", rank=48),
    dict(id="atlauncher-bin", name="ATLauncher", summary="Launcher Minecraft z wbudowaną instalacją paczek modów",
         icon_name="atlauncher", cats=["games"], developer="ATLauncher", rank=52),
    dict(id="multimc-bin", name="MultiMC", summary="Lekki launcher open-source do zarządzania wieloma instancjami Minecraft",
         icon_name="multimc", cats=["games"], developer="MultiMC", rank=55),
    dict(id="gdlauncher-carbon-bin", name="GDLauncher Carbon", summary="Launcher Minecraft z nowoczesnym interfejsem i obsługą modpacków",
         icon_name="gdlauncher", cats=["games"], developer="GorillaDevs", rank=58),
    dict(id="xmclauncher-bin", name="X Minecraft Launcher", summary="Nowoczesny launcher open-source (zgodny z EULA Mojang, konto Microsoft)",
         icon_name="minecraft", cats=["games"], developer="Voxelum", rank=60),
    dict(id="vesktop-bin", name="Vesktop", summary="Klient Discord z wbudowanym Vencord i udostępnianiem ekranu z dźwiękiem",
         icon_name="dev.vencord.Vesktop", cats=["internet"], developer="Vencord", rank=21),
    dict(id="zen-browser-bin", name="Zen Browser", summary="Szybka przeglądarka oparta na Firefox z pionowymi kartami i split-view",
         icon_name="firefox", cats=["internet"], developer="Zen Team", rank=17),
    dict(id="localsend-bin", name="LocalSend", summary="Open-source zamiennik AirDrop do wysyłania plików w sieci lokalnej",
         icon_name="localsend", cats=["internet", "utility"], developer="LocalSend", rank=19),
    dict(id="blockbench-bin", name="Blockbench", summary="Edytor modeli 3D low-poly i tekstur (m.in. mody i assety do gier)",
         icon_name="blockbench", cats=["graphics", "games"], developer="JannisX11", rank=51),
    dict(id="freetube-bin", name="FreeTube", summary="Prywatny klient YouTube na pulpit bez reklam i śledzenia",
         icon_name="freetube", cats=["multimedia"], developer="FreeTube", rank=36),
    dict(id="spotube-bin", name="Spotube", summary="Lekki open-source klient muzyki z obsługą wtyczek i tekstów piosenek",
         icon_name="spotube", cats=["multimedia"], developer="KRTirtho", rank=42),
    dict(id="stremio-linux-shell", name="Stremio", summary="Centrum multimedialne z dodatkami do filmów, seriali i transmisji",
         icon_name="smartcode-stremio", cats=["multimedia"], developer="Stremio", rank=44),
    dict(id="losslesscut-bin", name="LosslessCut", summary="Błyskawiczne przycinanie wideo i audio bez utraty jakości i ponownego kodowania",
         icon_name="losslesscut", cats=["multimedia"], developer="mifi", rank=39),
    dict(id="upscayl-bin", name="Upscayl", summary="Powiększanie i wyostrzanie obrazów przy użyciu lokalnego AI",
         icon_name="upscayl", cats=["graphics", "science"], developer="Upscayl", rank=40),
]

ICON_OVERRIDES = {
    "antigravity": "antigravity",
    "antigravity-cli": "antigravity",
    "antigravity-ide": "antigravity",
    "prismlauncher": "org.prismlauncher.PrismLauncher",
    "modrinth-app": "modrinth",
    "atlauncher-bin": "atlauncher",
    "minecraft-launcher": "minecraft-launcher",
    "multimc-bin": "multimc",
    "gdlauncher-carbon-bin": "gdlauncher",
    "xmclauncher-bin": "minecraft",
    "beammp-launcher": "applications-games",
    "r2modman-bin": "applications-games",
    "nexusmods-app-bin": "applications-games",
    "gale-bin": "applications-games",
    "limo": "applications-games",
    "modorganizer2-installer-bin": "applications-games",
    "hedgemodmanager-bin": "applications-games",
    "steamtinkerlaunch": "steam",
    "vkbasalt": "preferences-desktop-display",
    "reshade-steam-proton-git": "preferences-desktop-display",
    "lsfg-vk": "speedometer",
    "heroic-games-launcher": "com.heroicgameslauncher.hgl",
    "faugus-launcher": "lutris",
    "protontricks": "com.github.Matoking.protontricks",
    "protonup-qt": "protonup-qt",
    "protonplus": "protonplus",
    "obs-vkcapture": "com.obsproject.Studio",
    "lact": "preferences-system-performance",
    "corectrl": "corectrl",
    "coolercontrol": "org.coolercontrol.CoolerControl",
    "openrgb": "openrgb",
    "sunshine": "com.moonlight_stream.Moonlight",
    "moonlight-qt": "com.moonlight_stream.Moonlight",
    "input-remapper": "input-gaming",
    "scx-manager-bin": "preferences-system-performance",
    "bottles": "com.usebottles.bottles",
    "pcsx2": "PCSX2",
    "dolphin-emu": "dolphin-emu",
    "rpcs3-bin": "rpcs3",
    "duckstation-qt-bin": "applications-games",
    "ppsspp": "org.ppsspp.PPSSPP",
    "cemu": "applications-games",
    "openmw": "org.openmw.OpenMW.OpenCS",
    "gzdoom": "applications-games",
    "devilutionx": "applications-games",
    "equibop": "discord",
    "vesktop-bin": "dev.vencord.Vesktop",
    "zen-browser-bin": "firefox",
    "ghostty": "com.mitchellh.ghostty",
    "zed": "zed",
    "rustdesk": "rustdesk",
    "localsend-bin": "localsend",
    "blockbench-bin": "blockbench",
    "freetube-bin": "freetube",
    "spotube-bin": "spotube",
    "stremio-linux-shell": "smartcode-stremio",
    "losslesscut-bin": "losslesscut",
    "upscayl-bin": "upscayl",
}


def cmd_catalog():
    inst_p = pacman_installed()
    inst_f = flatpak_installed()
    db = db_load()
    res, errors = [], {}
    seen_arch, seen_aur = set(), set()
    try:
        for i, a in enumerate(catalog_flathub()):
            res.append(item("flatpak", a["id"], a["name"], a["summary"], "", a["icon"], installed=a["id"] in inst_f,
                            cats=a["cats"], developer=a["dev"], verified=a["verified"], rank=i))
    except Exception as e:
        errors["flatpak"] = str(e)
    try:
        arch = catalog_arch()
        pop = arch_popularity()
        # pakiety instalowane głównie jako zależności – nie wypychaj ich na górę „Polecanych”
        for dep in ("avahi", "v4l-utils", "appstream", "cmake", "qt5-tools", "qt6-tools", "fwupd", "passim",
                    "ethtool", "xorg-xkill", "nm-connection-editor", "gnome-keyring", "glib2", "gtk3", "gtk4",
                    "gtk3-demos", "gtk4-demos", "qt6-base", "qt5-base", "electron", "openjdk-src", "bluez-utils",
                    "hwloc", "lstopo", "util-linux", "htop", "xdg-desktop-portal-gtk", "uxterm", "xterm", "nvtop"):
            pop.pop(dep, None)
        arch.sort(key=lambda a: (-(pop.get(a["id"]) or 0), a["name"].lower()))
        for i, a in enumerate(arch):
            seen_arch.add(a["id"])
            res.append(item("arch", a["id"], a["name"], a["summary"], "", a["icon"], icon_name=a["id"],
                            installed=a["id"] in inst_p, cats=a["cats"], repo=a["repo"], rank=i,
                            appid=re.sub(r"\.desktop$", "", a.get("appid") or "")))
    except Exception as e:
        errors["arch"] = str(e)
    # Pakiety z repozytoriów spoza archlinux-appstream-data (np. CachyOS: antigravity, antigravity-cli)
    extra_ids = [e["id"] for e in EXTRA_ARCH_CATALOG if e["id"] not in seen_arch]
    extra_info = {}
    if extra_ids:
        _, eo, _ = run(["pacman", "-Si"] + extra_ids, timeout=20)
        for p in parse_pacman_info(eo):
            if p.get("Name"):
                extra_info[p["Name"]] = p
    for e in EXTRA_ARCH_CATALOG:
        eid = e["id"]
        if eid in seen_arch:
            continue
        if eid in extra_info:
            pi = extra_info[eid]
            seen_arch.add(eid)
            res.append(item("arch", eid, e["name"], e["summary"] or pi.get("Description", ""),
                            pi.get("Version", ""), "", icon_name=e["icon_name"],
                            installed=eid in inst_p, cats=e["cats"], repo=pi.get("Repository", ""),
                            developer=e["developer"], rank=e["rank"], appid=eid))
        else:
            seen_aur.add(eid)
            res.append(item("aur", eid, e["name"], e["summary"], "", "", icon_name=e["icon_name"],
                            installed=eid in inst_p, cats=e["cats"],
                            developer=e["developer"], rank=e["rank"]))
    try:
        f = feed()
        # AppImageHub nie ma statystyk – bierzemy popularność tej samej aplikacji z Flathub (po nazwie)
        fpop = {}
        for i, x in enumerate(r for r in res if r["source"] == "flatpak"):
            fpop.setdefault(re.sub(r"[^a-z0-9]", "", x["name"].lower()), i)
        def akey(it):
            k = re.sub(r"[^a-z0-9]", "", it["name"].lower())
            return (fpop.get(k, 10 ** 6), 0 if it["gh"] else 1, 0 if it["shots"] else 1, 0 if it["icon"] else 1)
        good = sorted(f, key=akey)
        for i, it in enumerate(good):
            x = appimage_item(it, db)
            x["cats"] = norm_cats(it["cat"])
            x["rank"] = i
            res.append(x)
    except Exception as e:
        errors["appimage"] = str(e)
    try:
        for i, r in enumerate(catalog_github()):
            x = gh_item(r, db)
            x["rank"] = i
            res.append(x)
    except Exception as e:
        errors["github"] = str(e)
    try:
        for i, a in enumerate(catalog_aur()):
            if a["id"] in seen_aur:
                continue
            seen_aur.add(a["id"])
            res.append(item("aur", a["id"], a["name"], a["summary"], a["version"], icon_name=a["id"],
                            installed=a["id"] in inst_p, cats=categorize_aur(a["name"], a["summary"]),
                            votes=a["votes"], pop=a.get("pop", 0), rank=i))
    except Exception as e:
        errors["aur"] = str(e)
    for e in EXTRA_AUR_CATALOG:
        if e["id"] not in seen_aur:
            res.append(item("aur", e["id"], e["name"], e["summary"], "", "", icon_name=e["icon_name"],
                            installed=e["id"] in inst_p, cats=e["cats"],
                            developer=e["developer"], rank=e["rank"]))
    return dict(items=res, errors=errors)


# ---------------------------------------------------------------- kolejka zadań (niezależna od okna)
# Zadania działają w osobnym, odłączonym procesie „worker”, więc zamknięcie okna sklepu
# nie przerywa pobierania. Stan: ~/.cache/kstore/tasks.json (okno go obserwuje).
TASKS = os.path.join(CACHE, "tasks.json")
TASKS_LOCK = os.path.join(CACHE, "tasks.lock")
WORKER_LOCK = os.path.join(CACHE, "worker.lock")


class Locked:
    def __init__(self, path):
        self.path = path

    def __enter__(self):
        import fcntl
        self.f = open(self.path, "a")
        fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def __exit__(self, *a):
        import fcntl
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def tasks_read():
    try:
        with open(TASKS) as f:
            return json.load(f).get("tasks", [])
    except (OSError, ValueError):
        return []


def tasks_write(tasks):
    active = [t for t in tasks if t["status"] in ("queued", "running")]
    done = [t for t in tasks if t["status"] not in ("queued", "running")][-30:]
    order = {id(t): i for i, t in enumerate(tasks)}
    tasks = sorted(active + done, key=lambda t: order[id(t)])
    tmp = TASKS + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"tasks": tasks, "updated": time.time()}, f, ensure_ascii=False)
    os.replace(tmp, TASKS)


def task_update(tid, **kw):
    with Locked(TASKS_LOCK):
        tasks = tasks_read()
        for t in tasks:
            if t["id"] == tid:
                t.update(kw)
        tasks_write(tasks)


def notifications_enabled():
    try:
        with open(SETTINGS_PATH) as f:
            return json.load(f).get("desktopNotifications", True)
    except (OSError, ValueError):
        return True


def notify(t, body, progress=None, final=False, urgency="low"):
    if not has("notify-send") or not notifications_enabled():
        return
    icon = t.get("notifyIcon") or "system-software-install"
    cmd = ["notify-send", "-a", "KStore", "-i", icon, "-u", urgency, "-p",
           "-h", f"string:x-canonical-private-synchronous:kstore-{t['id']}"]
    if t.get("nid"):
        cmd += ["-r", str(t["nid"])]
    if progress is not None and not final:
        cmd += ["-h", f"int:value:{int(progress * 100)}"]
    cmd += [t["label"], body]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        nid = r.stdout.strip()
        if nid.isdigit():
            t["nid"] = int(nid)
            task_update(t["id"], nid=int(nid))
    except (OSError, subprocess.TimeoutExpired):
        pass


def cmd_enqueue(spec):
    t = json.loads(spec)
    t.update(id=f"{int(time.time() * 1000)}", status="queued", progress=-1, line="", speed="",
             created=time.time())
    it = t.get("item") or {}
    icon = it.get("icon") or ""
    t["notifyIcon"] = icon[7:] if icon.startswith("file://") else ""
    with Locked(TASKS_LOCK):
        tasks = tasks_read()
        if any(x["key"] == t["key"] and x["status"] in ("queued", "running") for x in tasks):
            return dict(ok=False, error="już w kolejce")
        tasks.append(t)
        tasks_write(tasks)
    subprocess.Popen([sys.executable, os.path.abspath(__file__), "worker"], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return dict(ok=True, id=t["id"])


def cmd_cancel(tid):
    with Locked(TASKS_LOCK):
        tasks = tasks_read()
        for t in tasks:
            if t["id"] == tid and t["status"] == "queued":
                t.update(status="cancelled", line="Anulowano", finished=time.time())
            elif t["id"] == tid and t["status"] == "running" and t.get("pid"):
                if t.get("root"):
                    return dict(ok=False, error="Operacji z uprawnieniami roota nie można przerwać")
                try:
                    os.killpg(t["pid"], 15)
                except OSError:
                    pass
                t["cancelRequested"] = True
        tasks_write(tasks)
    return dict(ok=True)


def cmd_clear():
    with Locked(TASKS_LOCK):
        tasks_write([t for t in tasks_read() if t["status"] in ("queued", "running")])
    return dict(ok=True)


RE_PCT = re.compile(r"(\d{1,3})(?:[.,]\d+)?\s?%")
RE_STEP = re.compile(r"(?:^|\s|\()\s*(\d+)/(\d+)\)?")
RE_SPEED = re.compile(r"(\d+(?:[.,]\d+)?\s?[KMG]i?B/s)")
RE_ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[()][A-Z0-9]")


def verify(t):
    """Sprawdza rzeczywisty stan po zakończeniu (np. yay w terminalu zawsze zwraca 0)."""
    it, a = t.get("item") or {}, t.get("action")
    src, iid = it.get("source"), it.get("id")
    if src == "deb" and a == "install":
        pkg = (deb_control(iid).get("Package") or "").lower()
        return run(["pacman", "-Q", pkg])[0] == 0 if pkg else None
    if a not in ("install", "remove") or src not in ("arch", "aur", "flatpak", "appimage", "github", "wine", "portable"):
        return None
    if src in ("arch", "aur"):
        present = run(["pacman", "-Q", iid])[0] == 0
    elif src == "flatpak":
        present = run(["flatpak", "info", iid])[0] == 0
    elif src == "github":
        present = ("github:" + iid) in db_load()
    elif src in ("wine", "portable"):
        present = iid in db_load()
    else:
        present = iid in db_load() or any(k.lower() == iid.lower() for k in db_load())
    return present if a == "install" else not present


def run_task(t):
    import pty
    import select
    cmd = t["cmd"]
    term = cmd and cmd[0] == "kitty"
    t["nid"] = None
    task_update(t["id"], status="running", started=time.time(), line="Uruchamiam…")
    notify(t, "Rozpoczęto…", 0)
    last_note, last_pct_note = 0, -1
    lines = []
    if term:
        # kitty zawsze kończy się kodem 0 – prawdziwy kod skryptu zapisuje się do pliku
        rc_file = os.path.join(CACHE, f"rc-{t['id']}")
        p = subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             env=dict(os.environ, KSTORE_RC=rc_file))
        task_update(t["id"], pid=p.pid, line="Trwa w oknie terminala…")
        p.wait()
        try:
            with open(rc_file) as f:
                code = int(f.read().strip() or 1)
            os.remove(rc_file)
        except (OSError, ValueError):
            code = 1
            lines.append("Okno terminala zamknięto przed końcem")
    else:
        env = dict(os.environ, COLUMNS="100", LINES="30")
        pid, fd = pty.fork()
        if pid == 0:
            try:
                os.execvpe(cmd[0], cmd, env)
            except OSError as e:
                os.write(2, f"BŁĄD: {e}\n".encode())
                os._exit(127)
        task_update(t["id"], pid=pid)
        buf = b""
        prog, step = -1.0, None
        last_write = 0
        while True:
            try:
                r, _, _ = select.select([fd], [], [], 0.5)
                chunk = os.read(fd, 4096) if r else b""
                if r and not chunk:
                    break
            except OSError:
                break
            buf += chunk
            parts = re.split(rb"[\r\n]", buf)
            buf = parts.pop()
            changed = False
            for raw in parts:
                line = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", RE_ANSI.sub("", raw.decode("utf-8", "replace"))).strip()
                if not line:
                    continue
                if line.startswith("PROGRESS "):
                    try:
                        prog = float(line.split()[1])
                        changed = True
                    except ValueError:
                        pass
                    continue
                if line.startswith("RESULT "):
                    continue
                st = RE_STEP.search(line)
                if st and 0 < int(st[2]) < 1000:
                    step = (int(st[1]), int(st[2]))
                m = RE_PCT.findall(line)
                if m:
                    pc = min(100, int(m[-1])) / 100
                    prog = ((step[0] - 1 + pc) / step[1]) if step and step[1] > 1 else pc
                sp = RE_SPEED.search(line)
                if sp:
                    t["speed"] = sp[1]
                lines.append(line)
                lines[:] = lines[-40:]
                t["line"] = re.sub(r"[#█▏▎▍▌▋▊▉\-]{4,}.*$", "", line).strip() or line
                changed = True
            now = time.time()
            if changed and now - last_write > 0.25:
                last_write = now
                task_update(t["id"], progress=round(prog, 3), line=t["line"][:200], speed=t.get("speed", ""))
                pct = int(prog * 100) if prog >= 0 else -1
                if pct >= 0 and pct - last_pct_note >= 10 and now - last_note > 1.5:
                    last_note, last_pct_note = now, pct
                    notify(t, f"{pct}%" + (f" · {t['speed']}" if t.get("speed") else ""), prog)
        try:
            _, status = os.waitpid(pid, 0)
            code = os.waitstatus_to_exitcode(status)
        except ChildProcessError:
            code = 0
        try:
            os.close(fd)
        except OSError:
            pass
    cur = next((x for x in tasks_read() if x["id"] == t["id"]), {})
    ok = code == 0
    v = verify(t)
    if v is not None:
        ok = v
    if cur.get("cancelRequested"):
        status, msg = "cancelled", "Anulowano"
    elif ok:
        status = "done"
        msg = {"install": "Zainstalowano", "remove": "Usunięto", "update": "Zaktualizowano",
               "updateall": "Zaktualizowano"}.get(t.get("action"), "Gotowe")
    else:
        status = "failed"
        err = next((l for l in reversed(lines) if re.search(r"(error|błąd|BŁĄD|nie |failed|Error)", l, re.I)), "")
        if term and not err:
            err = f"Nie udało się (kod {code}) – szczegóły w oknie terminala"
        if code in (126, 127) and not err:
            err = "Anulowano uwierzytelnianie"
        msg = err or (lines[-1] if lines else f"Błąd (kod {code})")
    task_update(t["id"], status=status, finished=time.time(), progress=1 if status == "done" else -1,
                line=msg[:300], log=lines[-15:])
    t["nid"] = cur.get("nid") or t.get("nid")
    notify(t, msg, final=True, urgency="normal" if status == "done" else "critical")


def cmd_worker():
    import fcntl
    lf = open(WORKER_LOCK, "a")
    try:
        fcntl.flock(lf, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return  # inny worker już działa i weźmie nowe zadania
    signal_ignore()
    while True:
        with Locked(TASKS_LOCK):
            tasks = tasks_read()
            # zadania „running” po awarii workera
            for t in tasks:
                if t["status"] == "running":
                    alive = False
                    if t.get("pid"):
                        try:
                            os.kill(t["pid"], 0)
                            alive = True
                        except OSError:
                            pass
                    if not alive:
                        t.update(status="failed", line="Przerwane", finished=time.time())
            nxt = next((t for t in tasks if t["status"] == "queued"), None)
            tasks_write(tasks)
        if not nxt:
            break
        try:
            run_task(nxt)
        except Exception as e:
            task_update(nxt["id"], status="failed", line="Błąd: " + str(e), finished=time.time())


def signal_ignore():
    import signal
    signal.signal(signal.SIGHUP, signal.SIG_IGN)


def cmd_games():
    """Darmowe gry z Epic Games Store i promocje / bestsellery Steam."""
    res = dict(epic=[], steamSpecials=[], steamTop=[], errors={})

    def epic():
        d = http_json("https://store-site-backend-static.ak.epicgames.com/freeGamesPromotions?locale=pl&country=PL&allowCountries=PL")
        out = []
        for e in d["data"]["Catalog"]["searchStore"]["elements"]:
            promos = e.get("promotions") or {}
            cur = [o for p in promos.get("promotionalOffers") or [] for o in p.get("promotionalOffers") or []
                   if (o.get("discountSetting") or {}).get("discountPercentage") == 0]
            up = [o for p in promos.get("upcomingPromotionalOffers") or [] for o in p.get("promotionalOffers") or []
                  if (o.get("discountSetting") or {}).get("discountPercentage") == 0]
            if not cur and not up:
                continue
            imgs = {i.get("type"): i.get("url") for i in e.get("keyImages") or []}
            slug_ = e.get("productSlug") or ((e.get("catalogNs") or {}).get("mappings") or [{}])[0].get("pageSlug") or e.get("urlSlug") or ""
            o = (cur or up)[0]
            out.append(dict(title=e.get("title", ""), description=e.get("description", ""),
                            image=imgs.get("OfferImageWide") or imgs.get("DieselStoreFrontWide") or imgs.get("Thumbnail") or "",
                            url="https://store.epicgames.com/pl/p/" + slug_ if slug_ else "https://store.epicgames.com/pl/free-games",
                            now=bool(cur), start=o.get("startDate", ""), end=o.get("endDate", ""),
                            price=((e.get("price") or {}).get("totalPrice") or {}).get("fmtPrice", {}).get("originalPrice", "")))
        return out

    def steam():
        d = http_json("https://store.steampowered.com/api/featuredcategories?cc=pl&l=polish")
        def conv(lst):
            return [dict(id=x["id"], title=x.get("name", ""), image=x.get("large_capsule_image") or x.get("header_image") or "",
                         discount=x.get("discount_percent", 0), price=(x.get("final_price") or 0) / 100,
                         oldPrice=(x.get("original_price") or 0) / 100, currency=x.get("currency", "PLN"),
                         linux=bool(x.get("linux_available")),
                         url=f"https://store.steampowered.com/app/{x['id']}") for x in lst if x.get("id")]
        return dict(specials=conv((d.get("specials") or {}).get("items", []))[:16],
                    top=conv((d.get("top_sellers") or {}).get("items", []))[:16])
    try:
        res["epic"] = cached("games-epic.json", 3 * 3600, epic)
    except Exception as e:
        res["errors"]["epic"] = str(e)
    try:
        st = cached("games-steam.json", 3 * 3600, steam)
        res["steamSpecials"], res["steamTop"] = st["specials"], st["top"]
    except Exception as e:
        res["errors"]["steam"] = str(e)
    return res


def cmd_featured():
    def fetch():
        hits = catalog_flathub()[:14]
        res = []
        for h in hits:
            try:
                a = http_json("https://flathub.org/api/v2/appstream/" + urllib.parse.quote(h["id"]), timeout=15)
            except Exception:
                continue
            shot = ""
            for sc in a.get("screenshots") or []:
                sizes = sorted(sc.get("sizes", []), key=lambda z: int(z.get("width", 0)))
                pick = next((z for z in sizes if int(z.get("width", 0)) >= 1000), sizes[-1] if sizes else None)
                if pick:
                    shot = pick["src"]
                    break
            if not shot:
                continue
            res.append(dict(id=h["id"], shot=shot, color=((a.get("branding") or [{}])[0] or {}).get("value", "")))
            if len(res) >= 8:
                break
        return res
    return cached("featured.json", 24 * 3600, fetch)


# ---------------------------------------------------------------- pliki i GitHub: wszystkie formaty
# .pkg.tar.* (pacman -U), AppImage, .flatpak/.flatpakref, .deb, .rpm, archiwa z programem Linux,
# .exe/.msi i archiwa z programem Windows (Wine, osobny prefiks dla każdego programu).
WINE_DIR = os.path.join(DATA_HOME, "kstore/wine")
PORTABLE_DIR = APPS_DIR
DL_DIR = os.path.join(CACHE, "downloads")

KINDS = [("pacman", r"\.pkg\.tar\.(zst|xz|gz)$", 0), ("appimage", r"\.appimage$", 1),
         ("flatpak", r"\.flatpak(ref)?$", 2), ("deb", r"\.deb$", 3), ("rpm", r"\.rpm$", 4),
         ("archive", r"(\.tar\.(gz|xz|zst|bz2)|\.tgz|\.zip|\.7z)$", 5), ("exe", r"\.(exe|msi)$", 7)]
KIND_LABELS = {"pacman": "Pakiet Arch", "appimage": "AppImage", "flatpak": "Flatpak", "deb": "Pakiet .deb",
               "rpm": "Pakiet .rpm", "archive": "Archiwum (Linux)", "winzip": "Archiwum (Windows)",
               "exe": "Program Windows"}
RE_BAD_ARCH = re.compile(r"(arm64|aarch64|armhf|armv7|armel|[-_.]arm[-_.]|i[36]86|ia32|ppc64|s390x|riscv|mips|loong)", re.I)
RE_OTHER_OS = re.compile(r"(darwin|macos|mac[-_]?os|osx|\.dmg$|apple|freebsd|openbsd|android|\.apk$|ios[-_.])", re.I)
RE_WIN = re.compile(r"(win(dows)?(32|64)?[-_.]|[-_.]win(32|64)?\b|\.exe$|\.msi$)", re.I)
RE_NOISE = re.compile(r"(\.(sha\d*|sig|asc|pem|sbom|blockmap|zsync|txt|json|ya?ml|md5|sum|b3)$|source|[-_.]src[-_.]|debug|symbols|dbgsym)", re.I)


def settings():
    try:
        with open(SETTINGS_PATH) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def classify(name):
    """(rodzaj, priorytet) pliku albo None, jeśli nie da się go zainstalować na tym systemie."""
    n = name.lower()
    if RE_NOISE.search(n) or RE_BAD_ARCH.search(n):
        return None
    for kind, rx, prio in KINDS:
        if re.search(rx, n):
            if kind == "exe":
                return kind, prio
            if RE_OTHER_OS.search(n):
                return None
            if kind == "archive" and RE_WIN.search(n) and "linux" not in n:
                return "winzip", 8
            return kind, prio
    return None


def gh_assets(repo):
    """Najnowsze wydanie repozytorium z listą plików, które da się zainstalować (najlepszy pierwszy)."""
    repo = repo.strip().strip("/")
    m = re.match(r"^(?:https?://)?(?:www\.)?github\.com/([^/\s]+)/([^/\s#?]+)", repo)
    if m:
        repo = m[1] + "/" + re.sub(r"\.git$", "", m[2])
    if not re.match(r"^[\w.-]+/[\w.-]+$", repo):
        raise RuntimeError("Podaj repozytorium jako właściciel/nazwa albo link do GitHuba")
    rels = http_json(f"https://api.github.com/repos/{repo}/releases?per_page=8",
                     headers={"Accept": "application/vnd.github+json"})
    for rel in rels:
        if rel.get("draft"):
            continue
        assets = []
        for a in rel.get("assets", []):
            c = classify(a["name"])
            if not c:
                continue
            x64 = 0 if re.search(r"x86[-_]?64|amd64|x64|linux64", a["name"], re.I) else 1
            assets.append(dict(name=a["name"], url=a.get("url") or a["browser_download_url"], size=a.get("size", 0),
                               kind=c[0], label=KIND_LABELS.get(c[0], c[0]), prio=c[1], x64=x64,
                               downloads=a.get("download_count", 0)))
        if assets:
            assets.sort(key=lambda a: (a["prio"], a["x64"], -a["downloads"]))
            return dict(repo=repo, tag=rel.get("tag_name") or "", title=rel.get("name") or "",
                        prerelease=bool(rel.get("prerelease")), published=rel.get("published_at") or "",
                        assets=assets, body=strip_html(rel.get("body") or "")[:3000])
    raise RuntimeError("W wydaniach tego repozytorium nie ma plików dla Linuksa ani Windows")


def cmd_gh_assets(repo):
    info = gh_assets(repo)
    try:
        r = http_json("https://api.github.com/repos/" + info["repo"])
        info.update(name=r.get("name", ""), description=r.get("description") or "", stars=r.get("stargazers_count", 0),
                    avatar=((r.get("owner") or {}).get("avatar_url") or "") + "&s=128", homepage=r.get("html_url", ""))
    except Exception:
        info.setdefault("name", info["repo"].split("/")[-1])
    return info


def gh_install_any(repo, asset_name="", update=False):
    """Pobiera najlepszy (albo wskazany) plik z wydania GitHub i instaluje go odpowiednią metodą."""
    say(f"Sprawdzam wydania {repo}…")
    info = cmd_gh_assets(repo)
    repo = info["repo"]
    key = "github:" + repo
    old = db_load().get(key)
    if update and old and old.get("tag") == info["tag"]:
        say("Już najnowsza wersja: " + info["tag"])
        return
    a = next((x for x in info["assets"] if x["name"] == asset_name), None) if asset_name else None
    if not a and old and old.get("asset_kind"):
        a = next((x for x in info["assets"] if x["kind"] == old["asset_kind"]), None)
    a = a or info["assets"][0]
    say(f"Wybrany plik: {a['name']} ({a['label']}, {a['size'] / 1048576:.1f} MB)")
    if a["kind"] == "appimage":
        github_install(repo, update)  # zna już API i ikony
        db = db_load()
        if key in db:
            db[key]["asset_kind"] = "appimage"
            db_save(db)
        return
    os.makedirs(DL_DIR, exist_ok=True)
    dest = os.path.join(DL_DIR, slug(a["name"]))
    download(a["url"], dest + ".part", a["size"])
    os.replace(dest + ".part", dest)
    meta = dict(key=key, repo=repo, tag=info["tag"], name=info.get("name") or repo.split("/")[-1],
                summary=info.get("description", ""), avatar=info.get("avatar", ""), asset_kind=a["kind"])
    install_file(dest, a["kind"], meta)


def fetch_icon(url, key):
    if not url:
        return ""
    try:
        os.makedirs(ICON_DIR, exist_ok=True)
        p = os.path.join(ICON_DIR, slug(key) + ".png")
        with open(p, "wb") as f:
            f.write(http(url))
        return p
    except Exception:
        return ""


def record(key, **kw):
    db = db_load()
    e = db.get(key, {})
    e.update(kw, installed=int(time.time()))
    db[key] = e
    db_save(db)


def run_stream(cmd, env=None, cwd=None):
    """Uruchamia polecenie i przekazuje jego wyjście do kolejki KStore; zwraca kod wyjścia."""
    p = subprocess.Popen(cmd, stdout=sys.stdout, stderr=sys.stdout, env=env, cwd=cwd)
    return p.wait()


def elevate_cmd(argv):
    """Buduje polecenie z uprawnieniami roota przez natywne okno hasła KStore (sudo -A), z fallbackiem na pkexec."""
    askpass = os.path.join(HERE, "askpass.sh")
    if has("sudo") and os.access(askpass, os.X_OK):
        os.environ["SUDO_ASKPASS"] = askpass
        return ["sudo", "-A"] + list(argv)
    return ["pkexec"] + list(argv)


def install_file(path, kind=None, meta=None):
    path = os.path.abspath(path)
    meta = meta or {}
    if not os.path.isfile(path):
        raise RuntimeError("Nie ma takiego pliku")
    kind = kind or (classify(os.path.basename(path)) or (None,))[0]
    if kind is None:
        # .exe bez rozpoznanej nazwy itp. – po zawartości
        with open(path, "rb") as f:
            head = f.read(4)
        kind = "exe" if head[:2] == b"MZ" else None
    if kind is None:
        raise RuntimeError("Nieznany format pliku")
    say(f"Rodzaj pliku: {KIND_LABELS.get(kind, kind)}")
    if kind == "appimage":
        appimage_add_local(path)
    elif kind == "deb":
        if run_stream(["sh", os.path.join(HERE, "deb-install.sh"), path]) != 0:
            raise RuntimeError("Instalacja .deb nie powiodła się")
    elif kind == "rpm":
        pkg = rpm_build(path)
        say("Instaluję pakiet (okno z hasłem)…")
        say("PROGRESS 0.8")
        if run_stream(elevate_cmd(["pacman", "-U", "--noconfirm", pkg])) != 0:
            raise RuntimeError("pacman nie zainstalował pakietu")
        shutil.rmtree(os.path.dirname(pkg), ignore_errors=True)
    elif kind == "pacman":
        if os.path.exists("/var/lib/pacman/db.lck"):
            raise RuntimeError("Inny program używa teraz pacmana")
        say("Instaluję pakiet Arch (okno z hasłem)…")
        if run_stream(elevate_cmd(["pacman", "-U", "--noconfirm", path])) != 0:
            raise RuntimeError("pacman nie zainstalował pakietu")
    elif kind == "flatpak":
        if not has("flatpak"):
            raise RuntimeError("Flatpak nie jest zainstalowany")
        run(["flatpak", "remote-add", "--user", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo"], env=os.environ)
        flag = "--from" if path.endswith(".flatpakref") else "--bundle"
        if run_stream(["flatpak", "install", "--user", "-y", flag, path]) != 0:
            raise RuntimeError("flatpak nie zainstalował pliku")
    elif kind == "archive":
        portable_install(path, meta)
    elif kind in ("exe", "winzip"):
        wine_install(path, meta, kind)
    else:
        raise RuntimeError("Nieobsługiwany format")
    if meta.get("key") and kind in ("deb", "rpm", "pacman", "flatpak"):
        record(meta["key"], tag=meta.get("tag", ""), repo=meta.get("repo", ""), name=meta.get("name", ""),
               summary=meta.get("summary", ""), source="github", asset_kind=kind, managed=kind)
    say("PROGRESS 1")
    say("Gotowe")


def rpm_build(path):
    """Pakiet Arch z .rpm (bez zależności – rpm nie ma odpowiedników nazw w Arch)."""
    fn = os.path.basename(path)
    m = re.match(r"^(.+?)-(\d[\w.+~]*)-([\w.]+?)\.(x86_64|noarch|amd64)\.rpm$", fn)
    name = re.sub(r"[^a-z0-9@._+-]", "-", (m[1] if m else fn[:-4]).lower())
    ver = re.sub(r"[^A-Za-z0-9._+]", "_", m[2] if m else "1")
    bdir = os.path.join(CACHE, "rpmbuild", name)
    shutil.rmtree(bdir, ignore_errors=True)
    os.makedirs(bdir)
    os.symlink(path, os.path.join(bdir, "package.rpm"))
    with open(os.path.join(bdir, "PKGBUILD"), "w") as f:
        f.write(f"""pkgname={name}
pkgver={ver}
pkgrel=1
pkgdesc='{name} (z pakietu .rpm)'
arch=(x86_64)
license=('custom')
options=('!strip' '!debug' 'emptydirs')
source=('package.rpm')
noextract=('package.rpm')
sha256sums=('SKIP')
package() {{
    bsdtar -xpf "$srcdir/package.rpm" -C "$pkgdir"
    chmod 755 "$pkgdir"
}}
""")
    say(f"Buduję pakiet Arch z {fn}…")
    say("PROGRESS 0.3")
    env = dict(os.environ, PKGEXT=".pkg.tar", PKGDEST=bdir, SRCDEST=bdir, BUILDDIR=bdir)
    if run_stream(["makepkg", "-f", "--nodeps", "--noconfirm", "--skipinteg"], env=env, cwd=bdir) != 0:
        raise RuntimeError("makepkg nie zbudował pakietu")
    pk = [x for x in os.listdir(bdir) if ".pkg.tar" in x]
    if not pk:
        raise RuntimeError("Brak zbudowanego pakietu")
    return os.path.join(bdir, pk[0])


def is_elf(p):
    try:
        with open(p, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def extract_archive(path, dest):
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    say("Rozpakowuję archiwum…")
    if run(["bsdtar", "-xf", path, "-C", dest], timeout=600)[0] != 0:
        raise RuntimeError("Nie udało się rozpakować archiwum")
    items = os.listdir(dest)
    if len(items) == 1 and os.path.isdir(os.path.join(dest, items[0])):  # spłaszcz jeden katalog
        inner = os.path.join(dest, items[0])
        for x in os.listdir(inner):
            shutil.move(os.path.join(inner, x), os.path.join(dest, x))
        os.rmdir(inner)


def best_file(root, hint, test):
    hint = re.sub(r"[^a-z0-9]", "", hint.lower())
    cands = []
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x.lower() not in ("lib", "lib64", "locales", "resources", "swiftshader", "share")]
        for fn in files:
            p = os.path.join(d, fn)
            if test(p, fn):
                n = re.sub(r"[^a-z0-9]", "", fn.lower().rsplit(".", 1)[0])
                score = (0 if n == hint else 1 if hint and (hint in n or n in hint) else 2, p.count("/"), -os.path.getsize(p))
                cands.append((score, p))
    cands.sort()
    return cands[0][1] if cands else ""


def find_icon(root, hint):
    return best_file(root, hint, lambda p, fn: fn.lower().endswith((".png", ".svg")) and os.path.getsize(p) > 1500)


def portable_install(path, meta):
    name = meta.get("name") or re.sub(r"[-_.](linux|x86_64|amd64|x64).*$", "", os.path.basename(path), flags=re.I).split(".")[0]
    key = meta.get("key") or "portable:" + slug(name)
    dest = os.path.join(PORTABLE_DIR, slug(name))
    extract_archive(path, dest)
    # AppImage w środku archiwum
    ai = best_file(dest, name, lambda p, fn: fn.lower().endswith(".appimage"))
    exe = ai or best_file(dest, name, lambda p, fn: is_elf(p) and not fn.endswith((".so",)) and ".so." not in fn)
    if not exe:
        shutil.rmtree(dest, ignore_errors=True)
        raise RuntimeError("W archiwum nie ma programu dla Linuksa")
    os.chmod(exe, os.stat(exe).st_mode | 0o755)
    icon = find_icon(dest, name) or fetch_icon(meta.get("avatar"), key) or "application-x-executable"
    desktop = os.path.join(DESKTOP_DIR, "kstore-" + slug(key) + ".desktop")
    with open(desktop, "w") as f:
        f.write(f"[Desktop Entry]\nType=Application\nName={desktop_escape(name)}\n")
        if meta.get("summary"):
            f.write(f"Comment={desktop_escape(meta['summary'])[:200]}\n")
        runner = f'"{os.path.join(HERE, "run-appimage.sh")}" ' if ai else ""
        f.write(f'Exec={runner}"{exe}" %U\nPath={os.path.dirname(exe)}\nIcon={icon}\nCategories=Utility;\nTerminal=false\nX-KStore=true\n')
    subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
    record(key, type="portable", dir=dest, file=exe, desktop=desktop, icon=icon if icon.startswith("/") else "",
           name=name, summary=meta.get("summary", ""), tag=meta.get("tag", ""), repo=meta.get("repo", ""),
           asset_kind="archive", source="github" if meta.get("repo") else "file")
    say(f"Zainstalowano {name} w {dest.replace(HOME, '~')}")


def wine_env(prefix):
    env = dict(os.environ, WINEPREFIX=prefix, WINEDEBUG="-all")
    return env


def wine_install(path, meta, kind="exe"):
    if not has("wine"):
        raise RuntimeError("Wine nie jest zainstalowany (Ustawienia → Wine)")
    st = settings()
    stem = re.sub(r"([-_ ]?(setup|installer|install|x64|x86_64|win(64|32)?|portable)\b.*$)|(\.(exe|msi|zip|7z))$", "",
                  os.path.basename(path), flags=re.I) or os.path.basename(path)
    name = meta.get("name") or stem
    key = meta.get("key") or "wine:" + slug(name)
    prefix = os.path.join(WINE_DIR, "wspolny" if st.get("wineSharedPrefix") else slug(name))
    env = wine_env(prefix)
    os.makedirs(prefix, exist_ok=True)
    say("Przygotowuję prefiks Wine (pierwszy raz trwa chwilę)…")
    say("PROGRESS 0.1")
    run_stream(["wineboot", "-u"], env=env)
    dpi = int(st.get("wineDpi") or 96)
    run(["wine", "reg", "add", r"HKCU\Control Panel\Desktop", "/v", "LogPixels", "/t", "REG_DWORD", "/d", str(dpi), "/f"], env=env)
    wdesk = os.path.join(DESKTOP_DIR, "wine")
    before = set()
    for d, _, fs in os.walk(wdesk):
        before |= {os.path.join(d, f) for f in fs if f.endswith(".desktop")}
    main_exe = ""
    if kind == "winzip":
        dest = os.path.join(prefix, "drive_c", "KStore", slug(name))
        extract_archive(path, dest)
        main_exe = best_file(dest, name, lambda p, fn: fn.lower().endswith(".exe") and not re.search(r"(unins|crash|update|helper|setup)", fn, re.I))
        if not main_exe:
            raise RuntimeError("W archiwum nie ma pliku .exe")
    else:
        say("Uruchamiam instalator – dokończ instalację w jego oknie…")
        say("PROGRESS 0.3")
        cmd = ["wine", "msiexec", "/i", path] if path.lower().endswith(".msi") else ["wine", path]
        run_stream(cmd, env=env, cwd=os.path.dirname(path))
        run(["wineserver", "-w"], env=env, timeout=3600)
    say("PROGRESS 0.85")
    after = set()
    for d, _, fs in os.walk(wdesk):
        after |= {os.path.join(d, f) for f in fs if f.endswith(".desktop")}
    new = sorted(after - before)
    desktops = [p for p in new if not re.search(r"(uninstall|odinstaluj|readme|help)", os.path.basename(p), re.I)]
    if not desktops:
        # program przenośny albo instalator bez skrótów: skrót do samego pliku
        if not main_exe:
            store_dir = os.path.join(prefix, "drive_c", "KStore")
            os.makedirs(store_dir, exist_ok=True)
            main_exe = os.path.join(store_dir, os.path.basename(path))
            if not path.lower().endswith(".msi"):
                shutil.copy2(path, main_exe)
        desk = os.path.join(DESKTOP_DIR, "kstore-" + slug(key) + ".desktop")
        icon = fetch_icon(meta.get("avatar"), key) or "wine"
        with open(desk, "w") as f:
            f.write(f"[Desktop Entry]\nType=Application\nName={desktop_escape(name)}\nComment=Program Windows (Wine)\n"
                    f'Exec=env WINEPREFIX="{prefix}" WINEDEBUG=-all wine "{main_exe}"\nPath={os.path.dirname(main_exe)}\n'
                    f"Icon={icon}\nCategories=Wine;\nTerminal=false\nX-KStore=true\n")
        desktops = [desk]
    subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
    disp = name
    try:
        with open(desktops[0], errors="replace") as f:
            for line in f:
                if line.startswith("Name="):
                    disp = line.strip()[5:]
                    break
    except OSError:
        pass
    record(key, type="wine", prefix=prefix, desktops=desktops, desktop=desktops[0], name=disp, file=main_exe,
           summary=meta.get("summary") or "Program Windows (Wine)", tag=meta.get("tag", ""), repo=meta.get("repo", ""),
           asset_kind=kind, source="github" if meta.get("repo") else "file", shared=bool(st.get("wineSharedPrefix")))
    say(f"Zainstalowano {disp} (Wine)")


def generic_remove(key):
    """Usuwa wpis z bazy KStore (AppImage, archiwum, Wine, GitHub) razem z plikami."""
    db = db_load()
    e = db.get(key)
    if not e:
        return appimage_remove(key)
    t = e.get("type")
    managed = e.get("managed")
    if managed in ("deb", "rpm", "pacman"):
        raise RuntimeError("Ten program jest pakietem systemowym – usuń go z listy Arch/AUR w Bibliotece")
    if t == "wine":
        for d in e.get("desktops", []):
            if os.path.isfile(d):
                os.remove(d)
        pre = e.get("prefix", "")
        if pre.startswith(WINE_DIR) and not e.get("shared"):
            shutil.rmtree(pre, ignore_errors=True)
        db.pop(key, None)
        db_save(db)
        subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
        say(f"Usunięto {e.get('name', key)}")
        return
    if t == "portable":
        d = e.get("dir", "")
        if d.startswith(APPS_DIR + "/"):
            shutil.rmtree(d, ignore_errors=True)
        for k in ("desktop", "icon"):
            p = e.get(k)
            if p and os.path.isfile(p) and (p.startswith(DESKTOP_DIR) or p.startswith(ICON_DIR)):
                os.remove(p)
        db.pop(key, None)
        db_save(db)
        subprocess.run(["update-desktop-database", DESKTOP_DIR], capture_output=True)
        say(f"Usunięto {e.get('name', key)}")
        return
    return appimage_remove(key)


def local_files():
    """Pliki do zainstalowania w Pobranych (wszystkie obsługiwane formaty)."""
    res, seen = [], set()
    known = {e.get("file") for e in db_load().values()}
    inst = pacman_installed()
    for d in (HOME + "/Downloads", HOME + "/Pobrane", HOME + "/Pulpit", HOME + "/Desktop"):
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for fn in names:
            p = os.path.join(d, fn)
            if p in seen or p in known or not os.path.isfile(p):
                continue
            c = classify(fn)
            if not c and fn.lower().endswith((".exe", ".msi")):
                c = ("exe", 7)
            if not c:
                continue
            kind = c[0]
            name = fn
            summ = d.replace(HOME, "~") + "/" + fn
            if kind == "deb":
                ctl = deb_control(p)
                pkg = (ctl.get("Package") or "").lower()
                if pkg and pkg in inst:
                    continue
                name = pkg or fn
                summ = (ctl.get("Description") or summ).split("\n")[0][:150]
            seen.add(p)
            res.append(item("file", p, re.sub(r"\.(pkg\.tar\.\w+|tar\.\w+|appimage|flatpakref|flatpak|deb|rpm|zip|7z|tgz|exe|msi)$", "", name, flags=re.I),
                            summ, "", "", icon_name={"exe": "wine", "winzip": "wine", "deb": "application-x-deb"}.get(kind, "application-x-executable"),
                            installed=False, kind=kind, kindLabel=KIND_LABELS.get(kind, kind), size=os.path.getsize(p),
                            mtime=int(os.path.getmtime(p))))
    res.sort(key=lambda x: -x["mtime"])
    return res


def pick_file():
    """Okno wyboru pliku (zenity / kdialog)."""
    pat = "*.exe *.msi *.deb *.rpm *.AppImage *.appimage *.flatpak *.flatpakref *.pkg.tar.zst *.pkg.tar.xz *.tar.gz *.tar.xz *.zip *.7z"
    start = HOME + "/Pobrane/" if os.path.isdir(HOME + "/Pobrane") else HOME + "/"
    if has("zenity"):
        r = run(["zenity", "--file-selection", "--title=Wybierz plik do zainstalowania", "--filename=" + start,
                 "--file-filter=Programy i pakiety | " + pat, "--file-filter=Wszystkie pliki | *"], env=os.environ, timeout=3600)
    elif has("kdialog"):
        r = run(["kdialog", "--getopenfilename", start, pat], env=os.environ, timeout=3600)
    else:
        raise RuntimeError("Brak zenity/kdialog")
    return dict(path=r[1].strip()) if r[0] == 0 and r[1].strip() else dict(path="")


# ---------------------------------------------------------------- porządki
def du(path):
    code, o, _ = run(["du", "-sb", path], timeout=120)
    try:
        return int(o.split()[0])
    except (ValueError, IndexError):
        return 0


def cmd_cleanup_info():
    """Co można posprzątać: osierocone pakiety, pamięci podręczne, nieużywane runtime'y Flatpak."""
    orphans = [x for x in run(["pacman", "-Qdtq"])[1].split() if x]
    osize = 0
    if orphans:
        for p in parse_pacman_info(run(["pacman", "-Qi"] + orphans)[1]):
            m = re.match(r"([\d.,]+)\s*(\w+)", p.get("Installed Size", ""))
            if m:
                osize += float(m[1].replace(",", ".")) * {"B": 1, "KiB": 1024, "MiB": 1024 ** 2, "GiB": 1024 ** 3}.get(m[2], 1)
    unused = []
    if has("flatpak"):
        code, o, _ = run(["flatpak", "uninstall", "--unused", "--user"], env=dict(ENV_C), timeout=60)
        # bez -y flatpak tylko wypisuje listę i czeka na potwierdzenie (stdin zamknięty = anulowanie)
        unused = re.findall(r"^\s*\d+\.\s+\S*\s*(\S+)", o, re.M)
    return dict(
        orphans=orphans, orphansSize=int(osize),
        pacmanCache=du("/var/cache/pacman/pkg"),
        yayCache=du(os.path.join(HOME, ".cache/yay")) + du(os.path.join(HOME, ".cache/paru")),
        storeCache=du(CACHE),
        flatpakUnused=unused,
        trash=du(os.path.join(HOME, ".local/share/Trash")),
        journal=du("/var/log/journal"))


def cmd_cleanup(what):
    if what == "orphans":
        orphans = [x for x in run(["pacman", "-Qdtq"])[1].split() if x]
        if not orphans:
            say("Brak osieroconych pakietów")
            return
        cmd_pacman(["-Rns", "--noconfirm"] + orphans)
    elif what == "pacman-cache":
        cmd_pacman(["-Scc", "--noconfirm"])
    elif what == "yay-cache":
        shutil.rmtree(os.path.join(HOME, ".cache/yay"), ignore_errors=True)
        shutil.rmtree(os.path.join(HOME, ".cache/paru"), ignore_errors=True)
        say("Wyczyszczono pamięć podręczną yay/paru")
    elif what == "flatpak-unused":
        os.execvp("flatpak", ["flatpak", "uninstall", "--unused", "--user", "-y"])
    elif what == "trash":
        os.execvp("gio", ["gio", "trash", "--empty"])
    elif what == "store-cache":
        for fn in os.listdir(CACHE):
            if fn.startswith(("cat-", "featured", "games-", "flathub-", "appimage-feed", "arch-popularity")) or fn in ("downloads", "deb", "debbuild", "rpmbuild"):
                p = os.path.join(CACHE, fn)
                shutil.rmtree(p, ignore_errors=True) if os.path.isdir(p) else os.remove(p)
        say("Wyczyszczono pamięć podręczną KStore")
    else:
        raise RuntimeError("Nieznane zadanie: " + what)


# ---------------------------------------------------------------- komendy
def cmd_search(source, q):
    q = q.strip()
    if not q:
        return []
    return {"arch": search_arch, "aur": search_aur, "flatpak": search_flatpak,
            "appimage": search_appimage, "github": search_github}[source](q)


ARCH_PICKS = [
    # Przeglądarki i komunikacja
    "firefox", "chromium", "thunderbird", "discord", "telegram-desktop", "signal-desktop", "element-desktop",
    "qbittorrent", "transmission-gtk", "filezilla", "remmina",
    # Multimedia i grafika
    "vlc", "mpv", "gimp", "inkscape", "krita", "blender", "obs-studio", "kdenlive", "audacity", "handbrake",
    "darktable", "rawtherapee", "lmms", "shotcut", "flameshot", "ffmpeg", "yt-dlp",
    # Biuro i notatki
    "libreoffice-fresh", "obsidian", "evince", "okular", "calibre", "zathura", "anki",
    # Gry i emulacja
    "steam", "lutris", "gamemode", "mangohud", "gamescope", "wine", "winetricks", "goverlay",
    "retroarch", "prismlauncher", "modrinth-app", "godot",
    "heroic-games-launcher", "faugus-launcher", "protontricks", "protonup-qt", "protonplus",
    "obs-vkcapture", "sunshine", "moonlight-qt", "dolphin-emu", "ppsspp", "openmw",
    # Programowanie i CLI
    "neovim", "helix", "git", "lazygit", "github-cli", "ripgrep", "fd", "bat", "fzf", "jq", "eza", "zoxide",
    "starship", "tmux", "yazi", "docker", "podman", "python", "go", "rust", "cmake", "clang", "zed", "ghostty",
    # System, bezpieczeństwo i Wayland/Hyprland
    "btop", "fastfetch", "htop", "keepassxc", "timeshift", "gparted", "baobab", "gnome-boxes", "virt-manager",
    "kitty", "alacritty", "foot", "waybar", "hyprlock", "hypridle", "grim", "slurp", "wl-clipboard", "cliphist",
    "swaync", "nwg-look", "ollama", "antigravity", "antigravity-cli",
    "lact", "corectrl", "coolercontrol", "openrgb", "equibop", "rustdesk",
]

COLLECTIONS = [
    {
        "id": "gaming",
        "title": "Pakiet Gracza",
        "subtitle": "Steam, Lutris, MangoHud, GameMode, Wine i narzędzia do gier na Linuksie",
        "icon": "sports_esports",
        "packages": [
            ("arch", "steam", "Steam"),
            ("arch", "lutris", "Lutris"),
            ("arch", "gamemode", "GameMode"),
            ("arch", "mangohud", "MangoHud"),
            ("arch", "gamescope", "Gamescope"),
            ("arch", "goverlay", "GOverlay"),
            ("arch", "wine", "Wine"),
            ("arch", "winetricks", "Winetricks"),
            ("arch", "discord", "Discord"),
            ("arch", "obs-studio", "OBS Studio"),
            ("arch", "prismlauncher", "Prism Launcher"),
            ("aur", "heroic-games-launcher-bin", "Heroic Games Launcher"),
        ],
    },
    {
        "id": "dev",
        "title": "Programista",
        "subtitle": "Nowoczesne edytory, git, kontenery i szybkie narzędzia terminala",
        "icon": "code",
        "packages": [
            ("arch", "neovim", "Neovim"),
            ("arch", "helix", "Helix"),
            ("arch", "git", "Git"),
            ("arch", "lazygit", "LazyGit"),
            ("arch", "github-cli", "GitHub CLI"),
            ("arch", "ripgrep", "ripgrep"),
            ("arch", "fd", "fd"),
            ("arch", "bat", "bat"),
            ("arch", "fzf", "fzf"),
            ("arch", "eza", "eza"),
            ("arch", "jq", "jq"),
            ("arch", "btop", "btop"),
            ("arch", "starship", "Starship"),
            ("arch", "docker", "Docker"),
            ("arch", "antigravity", "Antigravity"),
            ("arch", "antigravity-cli", "Antigravity CLI"),
            ("aur", "antigravity-ide", "Antigravity IDE"),
            ("aur", "vscodium-bin", "VSCodium"),
        ],
    },
    {
        "id": "creator",
        "title": "Twórca i Multimedia",
        "subtitle": "Grafika 2D/3D, montaż wideo, audio i streaming",
        "icon": "palette",
        "packages": [
            ("arch", "blender", "Blender"),
            ("arch", "gimp", "GIMP"),
            ("arch", "inkscape", "Inkscape"),
            ("arch", "krita", "Krita"),
            ("arch", "kdenlive", "Kdenlive"),
            ("arch", "obs-studio", "OBS Studio"),
            ("arch", "audacity", "Audacity"),
            ("arch", "darktable", "Darktable"),
            ("arch", "lmms", "LMMS"),
            ("arch", "handbrake", "HandBrake"),
            ("arch", "vlc", "VLC"),
            ("arch", "mpv", "mpv"),
        ],
    },
    {
        "id": "daily",
        "title": "Codzienny start",
        "subtitle": "Przeglądarka, komunikatory, hasła, biuro i udostępnianie plików",
        "icon": "home",
        "packages": [
            ("arch", "firefox", "Firefox"),
            ("arch", "thunderbird", "Thunderbird"),
            ("arch", "telegram-desktop", "Telegram"),
            ("arch", "signal-desktop", "Signal"),
            ("arch", "qbittorrent", "qBittorrent"),
            ("arch", "keepassxc", "KeePassXC"),
            ("arch", "libreoffice-fresh", "LibreOffice"),
            ("arch", "flameshot", "Flameshot"),
            ("arch", "fastfetch", "fastfetch"),
            ("aur", "localsend-bin", "LocalSend"),
        ],
    },
    {
        "id": "wayland",
        "title": "Hyprland i Wayland",
        "subtitle": "Pasek, terminale, blokada ekranu, zrzuty i schowek dla Waylanda",
        "icon": "desktop_windows",
        "packages": [
            ("arch", "waybar", "Waybar"),
            ("arch", "kitty", "Kitty"),
            ("arch", "foot", "Foot"),
            ("arch", "alacritty", "Alacritty"),
            ("arch", "hyprlock", "hyprlock"),
            ("arch", "hypridle", "hypridle"),
            ("arch", "grim", "grim"),
            ("arch", "slurp", "slurp"),
            ("arch", "wl-clipboard", "wl-clipboard"),
            ("arch", "cliphist", "cliphist"),
            ("arch", "swaync", "SwayNC"),
            ("arch", "nwg-look", "nwg-look"),
        ],
    },
    {
        "id": "mods",
        "group": "gaming",
        "title": "BeamMP, Mody i Narzędzia do gier",
        "subtitle": "Multiplayer BeamMP, menedżery modów (r2modman, Nexus, MO2, Gale), shadery ReShade/vkBasalt i narzędzia Proton",
        "icon": "extension",
        "packages": [
            ("aur", "beammp-launcher", "BeamMP Launcher"),
            ("aur", "r2modman-bin", "r2modman"),
            ("aur", "nexusmods-app-bin", "Nexus Mods App"),
            ("aur", "gale-bin", "Gale Mod Manager"),
            ("aur", "limo", "Limo Mod Manager"),
            ("aur", "modorganizer2-installer-bin", "Mod Organizer 2"),
            ("aur", "hedgemodmanager-bin", "HedgeModManager"),
            ("aur", "steamtinkerlaunch", "SteamTinkerLaunch"),
            ("aur", "vkbasalt", "vkBasalt"),
            ("aur", "reshade-steam-proton-git", "ReShade for Proton"),
            ("arch", "protontricks", "Protontricks"),
            ("arch", "protonup-qt", "ProtonUp-Qt"),
            ("arch", "protonplus", "ProtonPlus"),
            ("aur", "lsfg-vk", "lsfg-vk"),
        ],
    },
    {
        "id": "emulators",
        "group": "gaming",
        "title": "Emulatory i Klasyki",
        "subtitle": "RetroArch, PCSX2, Dolphin, RPCS3, DuckStation, PPSSPP, Cemu, OpenMW, GZDoom i DevilutionX",
        "icon": "stadia_controller",
        "packages": [
            ("arch", "retroarch", "RetroArch"),
            ("arch", "dolphin-emu", "Dolphin Emulator"),
            ("aur", "pcsx2", "PCSX2"),
            ("aur", "rpcs3-bin", "RPCS3"),
            ("aur", "duckstation-qt-bin", "DuckStation"),
            ("arch", "ppsspp", "PPSSPP"),
            ("aur", "cemu", "Cemu"),
            ("arch", "openmw", "OpenMW"),
            ("aur", "gzdoom", "GZDoom"),
            ("aur", "devilutionx", "DevilutionX"),
        ],
    },
    {
        "id": "streaming_hw",
        "group": "system",
        "title": "Sprzęt, RGB i Streaming",
        "subtitle": "Kontrola GPU/wentylatorów (LACT, CoreCtrl, CoolerControl), RGB, mapowanie padów i streaming gier",
        "icon": "memory",
        "packages": [
            ("arch", "lact", "LACT"),
            ("arch", "corectrl", "CoreCtrl"),
            ("arch", "coolercontrol", "CoolerControl"),
            ("arch", "openrgb", "OpenRGB"),
            ("aur", "input-remapper", "Input Remapper"),
            ("aur", "scx-manager-bin", "SCX Manager"),
            ("arch", "sunshine", "Sunshine"),
            ("arch", "moonlight-qt", "Moonlight"),
            ("arch", "obs-vkcapture", "OBS VkCapture"),
        ],
    },
    {
        "id": "extras_apps",
        "group": "daily",
        "title": "Polecane aplikacje i Media",
        "subtitle": "Heroic, Faugus, Bottles, Vesktop, Equibop, Zen Browser, Ghostty, Zed, LocalSend, FreeTube, Upscayl i więcej",
        "icon": "auto_awesome",
        "packages": [
            ("arch", "heroic-games-launcher", "Heroic Games Launcher"),
            ("arch", "faugus-launcher", "Faugus Launcher"),
            ("aur", "bottles", "Bottles"),
            ("arch", "equibop", "Equibop"),
            ("aur", "vesktop-bin", "Vesktop"),
            ("aur", "zen-browser-bin", "Zen Browser"),
            ("arch", "ghostty", "Ghostty"),
            ("arch", "zed", "Zed"),
            ("arch", "rustdesk", "RustDesk"),
            ("aur", "localsend-bin", "LocalSend"),
            ("arch", "godot", "Godot"),
            ("aur", "blockbench-bin", "Blockbench"),
            ("aur", "freetube-bin", "FreeTube"),
            ("aur", "spotube-bin", "Spotube"),
            ("aur", "stremio-linux-shell", "Stremio"),
            ("aur", "losslesscut-bin", "LosslessCut"),
            ("aur", "upscayl-bin", "Upscayl"),
        ],
    },
    {
        "id": "minecraft",
        "title": "Launchery Minecraft",
        "subtitle": "Oficjalne i open-source launchery Minecraft (wymagają konta Microsoft z licencją)",
        "icon": "deployed_code",
        "packages": [
            ("arch", "prismlauncher", "Prism Launcher"),
            ("arch", "modrinth-app", "Modrinth App"),
            ("aur", "minecraft-launcher", "Minecraft Launcher"),
            ("aur", "atlauncher-bin", "ATLauncher"),
            ("aur", "multimc-bin", "MultiMC"),
            ("aur", "gdlauncher-carbon-bin", "GDLauncher Carbon"),
            ("aur", "xmclauncher-bin", "X Minecraft Launcher"),
        ],
    },
    {
        "id": "ai",
        "title": "AI i Nauka",
        "subtitle": "Lokalne modele LLM, Python, notatki i środowiska obliczeniowe",
        "icon": "smart_toy",
        "packages": [
            ("arch", "antigravity", "Antigravity"),
            ("arch", "antigravity-cli", "Antigravity CLI"),
            ("aur", "antigravity-ide", "Antigravity IDE"),
            ("arch", "ollama", "Ollama"),
            ("arch", "python", "Python"),
            ("arch", "obsidian", "Obsidian"),
            ("arch", "anki", "Anki"),
            ("arch", "zathura", "Zathura"),
            ("arch", "calibre", "Calibre"),
            ("aur", "lmstudio-bin", "LM Studio"),
        ],
    },
]


def cmd_collections():
    inst_p = pacman_installed()
    inst_f = flatpak_installed()
    arch_ids = sorted({pid for col in COLLECTIONS for src, pid, _ in col["packages"] if src == "arch"})
    arch_info = {}
    if arch_ids:
        _, o, _ = run(["pacman", "-Si"] + arch_ids, timeout=30)
        for p in parse_pacman_info(o):
            n = p.get("Name")
            if n:
                arch_info[n] = p
    aur_cache = {}
    try:
        with open(os.path.join(CACHE, "cat-aur-v2.json")) as f:
            for a in json.load(f):
                aur_cache[a["id"]] = a
    except (OSError, ValueError):
        pass
    out_cols = []
    for col in COLLECTIONS:
        pkgs = []
        inst_cnt = 0
        for src, pid, label in col["packages"]:
            installed = (pid in inst_f) if src == "flatpak" else (pid in inst_p)
            if installed:
                inst_cnt += 1
            icon_name = ICON_OVERRIDES.get(pid, "antigravity" if pid.startswith("antigravity") else pid)
            if src == "arch" and pid in arch_info:
                pi = arch_info[pid]
                pkgs.append(item("arch", pid, label, pi.get("Description", ""), pi.get("Version", ""),
                                 icon_name=icon_name, installed=installed, repo=pi.get("Repository", "")))
            elif src == "arch":
                if installed:
                    pkgs.append(item("arch", pid, label, "", "", icon_name=icon_name, installed=True))
                elif pid in aur_cache:
                    a = aur_cache[pid]
                    pkgs.append(item("aur", pid, label, a.get("summary", ""), a.get("version", ""),
                                     icon_name=icon_name, installed=False, votes=a.get("votes", 0)))
                elif pid.startswith("antigravity"):
                    pkgs.append(item("aur", pid, label, "Google Antigravity (AUR)", "",
                                     icon_name=icon_name, installed=False))
            elif src == "aur":
                a = aur_cache.get(pid, {})
                pkgs.append(item("aur", pid, label, a.get("summary", ""), a.get("version", ""),
                                 icon_name=icon_name, installed=installed, votes=a.get("votes", 0)))
        out_cols.append(dict(id=col["id"], group=col.get("group", "other"), title=col["title"], subtitle=col["subtitle"],
                             icon=col["icon"], installedCount=inst_cnt, totalCount=len(pkgs), items=pkgs))
    return out_cols


def cmd_backup_export(path=""):
    """Zapisuje listę jawnie zainstalowanych pakietów (Arch, AUR, Flatpak, AppImage/GitHub) do JSON."""
    foreign = pacman_foreign()
    _, o, _ = run(["pacman", "-Qqe"])
    all_exp = [l.strip() for l in o.splitlines() if l.strip()]
    arch_pkgs = sorted(p for p in all_exp if p not in foreign)
    aur_pkgs = sorted(p for p in all_exp if p in foreign)
    fp_pkgs = sorted(flatpak_installed().keys())
    db = db_load()
    apps_local = sorted(k for k in db.keys())
    data = {
        "app": "KStore",
        "version": KSTORE_VERSION,
        "created": time.strftime("%Y-%m-%d %H:%M:%S"),
        "arch": arch_pkgs,
        "aur": aur_pkgs,
        "flatpak": fp_pkgs,
        "local": apps_local,
    }
    if not path:
        os.makedirs(BACKUP_DIR, exist_ok=True)
        path = os.path.join(BACKUP_DIR, f"backup-{time.strftime('%Y%m%d-%H%M%S')}.json")
    path = os.path.abspath(os.path.expanduser(path))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    return dict(ok=True, path=path, counts=dict(arch=len(arch_pkgs), aur=len(aur_pkgs), flatpak=len(fp_pkgs), local=len(apps_local)))


def version_tuple(v):
    nums = [int(x) for x in re.findall(r"\d+", str(v or ""))]
    while len(nums) < 3:
        nums.append(0)
    return tuple(nums[:4])


def cmd_self_check(current=KSTORE_VERSION, repo=None):
    """Sprawdza na GitHub Releases, czy jest nowsza wersja KStore."""
    import platform
    repo = repo or SELF_REPO
    arch = platform.machine()
    try:
        data = http_json(f"https://api.github.com/repos/{repo}/releases/latest",
                         headers={"Accept": "application/vnd.github+json"}, timeout=15)
    except Exception as e:
        return dict(ok=False, current=current, latest=current, hasUpdate=False, error=str(e), repo=repo)
    tag = str(data.get("tag_name") or "").strip()
    latest = tag.lstrip("vV") or current
    pkg_url, pkg_name, sha_url = "", "", ""
    for a in data.get("assets") or []:
        name = a.get("name") or ""
        if name.startswith("kstore-") and name.endswith(f"-{arch}.pkg.tar.zst"):
            pkg_url = a.get("browser_download_url") or ""
            pkg_name = name
        elif name.startswith("kstore-") and name.endswith(f"-{arch}.pkg.tar.zst.sha256"):
            sha_url = a.get("browser_download_url") or ""
    has_update = version_tuple(latest) > version_tuple(current)
    return dict(
        ok=True,
        current=current,
        latest=latest,
        tag=tag,
        hasUpdate=has_update,
        notes=(data.get("body") or "").strip()[:1200],
        publishedAt=(data.get("published_at") or "")[:10],
        htmlUrl=data.get("html_url") or f"https://github.com/{repo}/releases",
        pkgUrl=pkg_url,
        pkgName=pkg_name,
        shaUrl=sha_url,
        arch=arch,
        repo=repo,
    )


def cmd_self_update():
    """Pobiera najnowszą wersję KStore z GitHub Releases, weryfikuje SHA-256 i instaluje przez sudo -A pacman -U (z fallbackiem na pkexec)."""
    import hashlib
    if os.path.exists("/var/lib/pacman/db.lck"):
        raise RuntimeError("Inny program używa teraz pacmana – spróbuj za chwilę.")
    say("Sprawdzam najnowsze wydanie KStore…")
    say("PROGRESS 0.05")
    info = cmd_self_check()
    if not info.get("ok"):
        raise RuntimeError("Nie udało się sprawdzić aktualizacji: " + info.get("error", "brak połączenia"))
    if not info.get("hasUpdate"):
        say("PROGRESS 1")
        say(f"Masz już najnowszą wersję KStore ({info['current']})")
        return
    if not info.get("pkgUrl"):
        raise RuntimeError(f"Brak gotowego pakietu dla architektury {info.get('arch')} – użyj install.sh --source")
    tmp = tempfile.mkdtemp(prefix="kstore-selfupd-")
    try:
        pkg_path = os.path.join(tmp, info["pkgName"])
        say(f"Pobieram {info['pkgName']}…")
        download(info["pkgUrl"], pkg_path)
        if info.get("shaUrl"):
            say("Weryfikuję sumę kontrolną SHA-256…")
            expected = http(info["shaUrl"], timeout=20).decode("utf-8", errors="ignore").strip().split()[0].lower()
            h = hashlib.sha256()
            with open(pkg_path, "rb") as f:
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    h.update(chunk)
            actual = h.hexdigest().lower()
            if expected and actual != expected:
                raise RuntimeError(f"Błąd weryfikacji SHA-256 ({actual[:12]} != {expected[:12]}) – przerwano aktualizację")
            say("Suma SHA-256 poprawna")
        say(f"Instaluję KStore {info['latest']} – wpisz hasło w oknie…")
        say("PROGRESS 0.85")
        if run_stream(elevate_cmd(["pacman", "-U", "--noconfirm", pkg_path])) != 0:
            raise RuntimeError("Nie udało się zainstalować aktualizacji KStore")
        say("PROGRESS 1")
        say(f"Zaktualizowano KStore do wersji {info['latest']} – uruchom ponownie sklep")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def cmd_backup_import(path=""):
    """Wczytuje kopię zapasową JSON i zwraca brakujące pakiety do zainstalowania."""
    if not path:
        if has("zenity"):
            code, o, _ = run(["zenity", "--file-selection", "--title=KStore – wczytaj kopię zapasową",
                              "--file-filter=Kopia JSON | *.json"], env=os.environ, timeout=300)
            path = o.strip() if code == 0 else ""
        elif has("kdialog"):
            code, o, _ = run(["kdialog", "--getopenfilename", BACKUP_DIR, "*.json"], env=os.environ, timeout=300)
            path = o.strip() if code == 0 else ""
        else:
            # Fallback: najnowszy plik backup-*.json w katalogu konfiguracji
            if os.path.isdir(BACKUP_DIR):
                cands = sorted(f for f in os.listdir(BACKUP_DIR) if f.startswith("backup-") and f.endswith(".json"))
                if cands:
                    path = os.path.join(BACKUP_DIR, cands[-1])
    if not path or not os.path.isfile(path):
        return dict(ok=False, error="Nie wybrano pliku kopii zapasowej")
    with open(path) as f:
        data = json.load(f)
    inst_p = pacman_installed()
    inst_f = flatpak_installed()
    missing = []
    for p in data.get("arch", []):
        if p not in inst_p:
            missing.append(item("arch", p, p, "Z kopii zapasowej (Arch)", "", icon_name=p, installed=False))
    for p in data.get("aur", []):
        if p not in inst_p:
            missing.append(item("aur", p, p, "Z kopii zapasowej (AUR)", "", icon_name=p, installed=False))
    for p in data.get("flatpak", []):
        if p not in inst_f:
            missing.append(item("flatpak", p, p.split(".")[-1], "Z kopii zapasowej (Flatpak)", "", icon_name=p, installed=False))
    return dict(ok=True, path=path, created=data.get("created", ""), missing=missing,
                total=len(data.get("arch", [])) + len(data.get("aur", [])) + len(data.get("flatpak", [])))


def cmd_discover():
    res = {}
    try:
        def pop():
            d = http_json("https://flathub.org/api/v2/collection/popular?page=1&per_page=24")
            return d.get("hits", [])
        def trend():
            d = http_json("https://flathub.org/api/v2/collection/trending?page=1&per_page=24")
            return d.get("hits", [])
        inst = flatpak_installed()
        res["flatpakPopular"] = [flathub_hit(h, inst) for h in cached("flathub-popular.json", 6 * 3600, pop)]
        res["flatpakTrending"] = [flathub_hit(h, inst) for h in cached("flathub-trending.json", 6 * 3600, trend)]
    except Exception as e:
        res["flatpakError"] = str(e)
    try:
        f = feed()
        db = db_load()
        # stały na dany dzień wybór aplikacji z ikoną, zrzutem i wydaniami na GitHubie
        good = [it for it in f if it["gh"] and it["icon"] and it["shots"]]
        day = int(time.time() // 86400)
        step = max(1, len(good) // 24)
        pick = [good[(day * 7 + i * step) % len(good)] for i in range(min(24, len(good)))]
        res["appimage"] = [appimage_item(it, db) for it in pick]
    except Exception as e:
        res["appimageError"] = str(e)
    code, o, _ = run(["pacman", "-Si"] + ARCH_PICKS)
    inst = pacman_installed()
    res["arch"] = [item("arch", p.get("Name", ""), p.get("Name", ""), p.get("Description"),
                        p.get("Version"), icon_name=p.get("Name", ""),
                        installed=p.get("Name") in inst, repo=p.get("Repository", ""))
                   for p in parse_pacman_info(o) if p.get("Name")]
    return res


def cmd_installed():
    res = []
    foreign = pacman_foreign()
    code, o, _ = run(["pacman", "-Qei"])
    for p in parse_pacman_info(o):
        n = p.get("Name")
        if not n:
            continue
        src = "aur" if n in foreign else "arch"
        res.append(item(src, n, n, p.get("Description"), p.get("Version"), icon_name=n, installed=True,
                        size=p.get("Installed Size", "")))
    for app_id, f in flatpak_installed().items():
        res.append(item("flatpak", app_id, f["name"], "", f["version"],
                        icon_name=app_id, installed=True, installation=f["installation"]))
    for name, e in db_load().items():
        if name.startswith("github:"):
            res.append(item("github", name[7:], e.get("name") or name[7:], e.get("summary"), e.get("tag"),
                            ("file://" + e["icon"]) if e.get("icon") else "", installed=True,
                            icon_name="application-x-executable", kind=e.get("asset_kind", "appimage")))
            continue
        if e.get("type") in ("wine", "portable"):
            res.append(item(e["type"], name, e.get("name") or name, e.get("summary"), e.get("tag"),
                            ("file://" + e["icon"]) if e.get("icon") else "", installed=True,
                            icon_name="wine" if e["type"] == "wine" else "application-x-executable"))
            continue
        res.append(item("appimage", name, name, e.get("summary"), e.get("tag"),
                        ("file://" + e["icon"]) if e.get("icon") else "", installed=True,
                        icon_name="application-x-executable", local=bool(e.get("local"))))
    return dict(items=res, local=local_appimages(), debs=local_debs(), files=local_files())


def arch_updates():
    """Jak checkupdates: synchronizuje kopię bazy w /tmp (bez roota)."""
    dbdir = os.path.join(tempfile.gettempdir(), f"kstore-db-{os.getuid()}")
    os.makedirs(os.path.join(dbdir, "sync"), exist_ok=True)
    local = os.path.join(dbdir, "local")
    if not os.path.islink(local):
        if os.path.exists(local):
            shutil.rmtree(local)
        os.symlink("/var/lib/pacman/local", local)
    if not has("fakeroot"):
        return [], "brak fakeroot (base-devel)"
    # tylko jedno sprawdzanie naraz; blokada pozostała po przerwanym sprawdzaniu jest usuwana
    with Locked(os.path.join(dbdir, "kstore.lock")):
        try:
            os.remove(os.path.join(dbdir, "db.lck"))
        except OSError:
            pass
        code, _, err = run(["fakeroot", "--", "pacman", "-Sy", "--disable-sandbox", "--dbpath", dbdir, "--logfile", "/dev/null"], timeout=180)
    if code != 0:
        return [], err.strip()[-300:]
    code, o, _ = run(["pacman", "-Qu", "--dbpath", dbdir])
    res = []
    for line in o.splitlines():
        m = re.match(r"^(\S+) (\S+) -> (\S+)", line)
        if m and "[ignored]" not in line:
            res.append(item("arch", m[1], m[1], "", m[3], icon_name=m[1], installed=True, oldVersion=m[2]))
    return res, ""


def aur_updates():
    foreign = sorted(pacman_foreign())
    if not foreign:
        return []
    inst = pacman_installed()
    res = []
    # Zapytania partiami po 100 pakietów – unikamy przekroczenia limitu długości URL w AUR RPC.
    for i in range(0, len(foreign), 100):
        chunk = foreign[i:i + 100]
        url = "https://aur.archlinux.org/rpc/v5/info?" + "&".join("arg[]=" + urllib.parse.quote(n) for n in chunk)
        for r in http_json(url).get("results", []):
            n, new = r["Name"], r.get("Version", "")
            old = inst.get(n, "")
            if not new or new == old:
                continue
            code, o, _ = run(["vercmp", new, old])
            if o.strip().lstrip("-").isdigit() and int(o) > 0:
                res.append(item("aur", n, n, r.get("Description"), new, icon_name=n, installed=True, oldVersion=old))
    return res


def flatpak_updates():
    if not has("flatpak"):
        return []
    inst = flatpak_installed()
    res = []
    code, o, _ = run(["flatpak", "remote-ls", "--updates", "--app", "--columns=application,version"], timeout=120)
    for line in o.splitlines():
        p = line.split("\t")
        if p and p[0]:
            f = inst.get(p[0], {})
            res.append(item("flatpak", p[0], f.get("name", p[0]), "", p[1] if len(p) > 1 else "",
                            icon_name=p[0], installed=True, oldVersion=f.get("version", "")))
    return res


def appimage_updates(gh=False):
    res = []
    for name, e in db_load().items():
        if not e.get("repo") or name.startswith("github:") != gh:
            continue
        try:
            if e.get("asset_kind") and e.get("asset_kind") != "appimage":
                tag = gh_assets(e["repo"])["tag"]
            else:
                tag, *_ = gh_release_asset(e["repo"])
        except Exception:
            continue
        if tag and tag != e.get("tag"):
            res.append(item("github" if gh else "appimage", name[7:] if gh else name, e.get("name") or name, e.get("summary"), tag,
                            ("file://" + e["icon"]) if e.get("icon") else "", installed=True,
                            oldVersion=e.get("tag", "")))
    return res


def cmd_updates(source):
    try:
        if source == "arch":
            items, err = arch_updates()
            return dict(items=items, error=err)
        fn = {"aur": aur_updates, "flatpak": flatpak_updates, "appimage": appimage_updates,
              "github": lambda: appimage_updates(True)}[source]
        return dict(items=fn(), error="")
    except Exception as e:
        return dict(items=[], error=str(e))


def strip_html(s):
    s = re.sub(r"<li>\s*", "• ", s or "")
    s = re.sub(r"</(p|li|ul|ol)>", "\n", s)
    s = re.sub(r"<[^>]+>", "", s)
    s = re.sub(r"\n{3,}", "\n\n", s)
    s = "\n".join(l.strip() for l in s.split("\n"))
    return s.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", '"').strip()


def cmd_details(source, id):
    d = dict(source=source, id=id, description="", screenshots=[], homepage="", fields=[])
    if source in ("arch", "aur"):
        code, o, _ = run(["pacman", "-Qi", id])
        local = code == 0
        if source == "arch" or local:
            if not local:
                code, o, _ = run(["pacman", "-Si", id])
            info = (parse_pacman_info(o) or [{}])[0]
            d["description"] = info.get("Description", "")
            d["homepage"] = info.get("URL", "")
            for k, label in (("Version", "Wersja"), ("Repository", "Repozytorium"), ("Licenses", "Licencja"),
                             ("Installed Size", "Rozmiar po instalacji"), ("Download Size", "Do pobrania"),
                             ("Depends On", "Zależności"), ("Install Date", "Data instalacji")):
                if info.get(k) and info[k] != "None":
                    d["fields"].append([label, info[k]])
        if source == "aur":
            try:
                r = (http_json("https://aur.archlinux.org/rpc/v5/info?arg[]=" + urllib.parse.quote(id)).get("results") or [{}])[0]
                d["description"] = d["description"] or r.get("Description", "")
                d["homepage"] = d["homepage"] or r.get("URL", "")
                d["fields"] += [["Wersja w AUR", r.get("Version", "")], ["Głosy", str(r.get("NumVotes", 0))],
                                ["Opiekun", r.get("Maintainer") or "brak (osierocony)"],
                                ["Strona AUR", "https://aur.archlinux.org/packages/" + id]]
                if r.get("OutOfDate"):
                    d["fields"].append(["Uwaga", "oznaczony jako nieaktualny"])
            except Exception:
                pass
    elif source == "flatpak":
        try:
            a = http_json("https://flathub.org/api/v2/appstream/" + urllib.parse.quote(id))
            d["description"] = strip_html(a.get("description", ""))
            d["name"] = a.get("name") or ""
            d["summary"] = a.get("summary") or ""
            d["icon"] = a.get("icon") or ""
            d["homepage"] = (a.get("urls") or {}).get("homepage") or ""
            for s in a.get("screenshots") or []:
                sizes = sorted(s.get("sizes", []), key=lambda z: int(z.get("width", 0)))
                pick = next((z for z in sizes if int(z.get("width", 0)) >= 600), sizes[-1] if sizes else None)
                if pick:
                    d["screenshots"].append(pick["src"])
            rel = (a.get("releases") or [{}])[0]
            d["fields"] += [["Wersja", rel.get("version") or ""], ["Twórca", a.get("developer_name") or ""],
                            ["Licencja", a.get("project_license") or ""],
                            ["Strona Flathub", "https://flathub.org/apps/" + id]]
        except Exception as e:
            d["description"] = "Nie udało się pobrać opisu: " + str(e)
    elif source == "github":
        try:
            r = http_json("https://api.github.com/repos/" + id)
            d["name"] = r.get("name", "")
            d["summary"] = r.get("description") or ""
            d["icon"] = ((r.get("owner") or {}).get("avatar_url") or "") + "&s=128"
            d["homepage"] = r.get("homepage") or r.get("html_url", "")
            d["fields"] += [["Gwiazdki", f"{r.get('stargazers_count', 0):,}".replace(",", " ")],
                            ["Licencja", ((r.get("license") or {}).get("spdx_id") or "")],
                            ["Repozytorium", r.get("html_url", "")], ["Język", r.get("language") or ""]]
            try:
                rel = http_json(f"https://api.github.com/repos/{id}/releases/latest")
                d["description"] = (r.get("description") or "") + "\n\nNajnowsze wydanie " + (rel.get("tag_name") or "") + ":\n" + strip_html(rel.get("body") or "")[:2500]
                d["fields"].append(["Pliki AppImage", ", ".join(a["name"] for a in rel.get("assets", []) if a["name"].lower().endswith(".appimage")) or "brak w najnowszym wydaniu"])
            except Exception:
                d["description"] = r.get("description") or ""
        except Exception as e:
            d["description"] = "Nie udało się pobrać informacji: " + str(e)
        e = db_load().get("github:" + id, {})
        if e:
            d["fields"] += [["Zainstalowana wersja", e.get("tag") or "?"], ["Plik", e.get("file", "").replace(HOME, "~")]]
    elif source == "appimage":
        it = next((x for x in feed() if x["name"] == id), None)
        e = db_load().get(id, {})
        if it:
            d["description"] = it["desc"]
            d["screenshots"] = [APPIMAGE_DB_URL + s for s in it["shots"][:4]]
            d["homepage"] = ("https://github.com/" + it["gh"]) if it["gh"] else it["dl"]
            d["fields"] += [["Licencja", it["lic"]], ["Autorzy", ", ".join(it["authors"])],
                            ["Kategorie", ", ".join(it["cat"])],
                            ["Pobieranie", "automatyczne (GitHub)" if it["gh"] else "ręczne – ze strony projektu"]]
        else:
            d["description"] = e.get("summary", "")
        if e:
            d["fields"] += [["Zainstalowana wersja", e.get("tag") or "?"], ["Plik", e.get("file", "").replace(HOME, "~")]]
    d["fields"] = [f for f in d["fields"] if f[1]]
    return d


def terminal_command(binary):
    """Buduje polecenie uruchamiające program konsolowy w pierwszym dostępnym terminalu."""
    env_term = os.environ.get("TERMINAL", "").strip()
    candidates = ([env_term] if env_term else []) + [
        "kitty", "alacritty", "foot", "wezterm", "konsole", "gnome-terminal", "xfce4-terminal", "xterm"
    ]
    for term in candidates:
        path = shutil.which(term)
        if not path:
            continue
        name = os.path.basename(path)
        if name == "kitty":
            return [path, "--hold", binary]
        if name == "konsole":
            return [path, "--hold", "-e", binary]
        if name == "alacritty":
            return [path, "-e", "sh", "-c", '"$1"; printf "\\nNaciśnij Enter…"; read -r _', "sh", binary]
        if name == "foot":
            return [path, "-H", binary]
        if name == "wezterm":
            return [path, "start", "--always-new-process", "--", "sh", "-c", '"$1"; printf "\\nNaciśnij Enter…"; read -r _', "sh", binary]
        if name == "gnome-terminal":
            return [path, "--", "sh", "-c", '"$1"; printf "\\nNaciśnij Enter…"; read -r _', "sh", binary]
        if name == "xfce4-terminal":
            return [path, "--hold", "-x", binary]
        if name == "xterm":
            return [path, "-hold", "-e", binary]
        return [path, "-e", binary]
    return None


def cmd_launch(source, id):
    if source == "flatpak":
        subprocess.Popen(["flatpak", "run", id], start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return dict(ok=True)
    if source in ("wine", "portable") or (source == "github" and ("kstore-" in db_load().get("github:" + id, {}).get("desktop", "") or "appstore-" in db_load().get("github:" + id, {}).get("desktop", ""))):
        e = db_load().get(id if source != "github" else "github:" + id, {})
        if e.get("desktop") and has("gio"):
            subprocess.Popen(["gio", "launch", e["desktop"]], start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return dict(ok=True)
    if source in ("appimage", "github"):
        e = db_load().get(("github:" + id) if source == "github" else id, {})
        if e.get("file"):
            subprocess.Popen([os.path.join(HERE, "run-appimage.sh"), e["file"]], start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return dict(ok=True)
        return dict(ok=False, error="Brak pliku")
    code, o, _ = run(["pacman", "-Qlq", id])
    desktops = [l for l in o.splitlines() if re.match(r"^/usr/share/applications/[^/]+\.desktop$", l)]
    if desktops:
        did = os.path.basename(desktops[0])[:-8]
        subprocess.Popen(["gtk-launch", did], start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return dict(ok=True)
    bins = [l for l in o.splitlines() if l.startswith("/usr/bin/") and not l.endswith("/")]
    if bins:  # program konsolowy – w terminalu
        tcmd = terminal_command(bins[0])
        if not tcmd:
            return dict(ok=False, error="Nie znaleziono emulatora terminala (ustaw $TERMINAL)")
        subprocess.Popen(tcmd, start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return dict(ok=True)
    return dict(ok=False, error="Ten pakiet nie ma programu do uruchomienia")


def cmd_launchable(source, id):
    if source in ("flatpak", "appimage", "github", "wine", "portable"):
        return True
    code, o, _ = run(["pacman", "-Qlq", id])
    return any(re.match(r"^/usr/share/applications/[^/]+\.desktop$", l) or
               (l.startswith("/usr/bin/") and not l.endswith("/")) for l in o.splitlines())


def scheme_name():
    try:
        with open(HOME + "/.config/illogical-impulse/config.json") as f:
            t = json.load(f).get("appearance", {}).get("palette", {}).get("type", "auto")
        if t and t != "auto":
            return t
    except (OSError, ValueError):
        pass
    return "scheme-tonal-spot"


def cmd_theme(mode, color):
    """Paleta Material z matugena: color = '#rrggbb' albo 'wallpaper'."""
    if color == "wallpaper":
        try:
            with open(HOME + "/.local/state/quickshell/user/generated/color.txt") as f:
                color = f.read().strip()
        except OSError:
            color = ""
        if not re.match(r"^#?[0-9a-fA-F]{6}$", color):
            try:
                with open(HOME + "/.local/state/quickshell/user/generated/colors.json") as f:
                    color = json.load(f)["primary"]
            except (OSError, ValueError, KeyError):
                color = "#4f7cff"
    if not color.startswith("#"):
        color = "#" + color
    code, o, err = run(["matugen", "color", "hex", color, "-m", mode, "-t", scheme_name(),
                        "--json", "hex", "--dry-run"], env=os.environ)
    if code != 0:
        return {}
    j = json.loads(o)
    return {k: v.get(mode, v.get("default", {})).get("color") for k, v in j["colors"].items()}


def cmd_status():
    helper = aur_helper()
    return dict(flatpak=has("flatpak"), yay=bool(helper), aurHelper=os.path.basename(helper) if helper else "",
                wine=has("wine"), fuse2=os.path.exists("/usr/lib/libfuse.so.2"),
                pacmanLocked=os.path.exists("/var/lib/pacman/db.lck"),
                flathub=has("flatpak") and "flathub" in run(["flatpak", "remotes", "--columns=name"])[1].split())


def cmd_flatpak_install(id):
    fp = shutil.which("flatpak") or ("/usr/bin/flatpak" if os.path.exists("/usr/bin/flatpak") else None)
    if not fp:
        raise RuntimeError("Flatpak nie jest zainstalowany (zainstaluj: sudo pacman -S flatpak)")
    run([fp, "remote-add", "--user", "--if-not-exists", "flathub",
         "https://dl.flathub.org/repo/flathub.flatpakrepo"], env=os.environ)
    os.execv(fp, [fp, "install", "--user", "-y", "flathub", id])


def aur_helper_flags(helper_name):
    """Zwraca flagi nieinteraktywne dopasowane do yay albo paru."""
    common = ["--noconfirm", "--sudo", "sudo", "--sudoflags", "-A", "--removemake", "--cleanafter"]
    if helper_name == "paru":
        return ["--skipreview"] + common
    return ["--answerclean", "None", "--answerdiff", "None", "--answeredit", "None",
            "--answerupgrade", "None"] + common


def cmd_yay(args):
    """AUR helper (yay/paru) bez terminala: bez pytań, uprawnienia roota przez sudo --askpass."""
    if os.path.exists("/var/lib/pacman/db.lck"):
        raise RuntimeError("Inny program używa teraz pacmana. Spróbuj za chwilę.")
    helper = aur_helper()
    if not helper:
        raise RuntimeError("Brak yay/paru – zainstaluj AUR helper, aby korzystać z AUR")
    # sudo z graficznym oknem hasła zamiast pkexec: helper woła uprawnienia roota wiele razy na jedną
    # instalację, a sudo pamięta hasło – jedno pytanie zamiast kilku okien polkit pod rząd
    os.environ["SUDO_ASKPASS"] = os.path.join(HERE, "askpass.sh")
    os.execvp(helper, [helper] + args + aur_helper_flags(os.path.basename(helper)))


def cmd_pacman(args):
    """sudo -A pacman … (natywne okno hasła KStore) z fallbackiem na pkexec."""
    if os.path.exists("/var/lib/pacman/db.lck"):
        raise RuntimeError("Inny program używa teraz pacmana (np. instalacja jądra). Spróbuj za chwilę.")
    cmd = elevate_cmd(["pacman"] + args)
    os.execvp(cmd[0], cmd)


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__)
        return
    c = a[0]
    try:
        if c == "search":
            out(cmd_search(a[1], " ".join(a[2:])))
        elif c == "discover":
            out(cmd_discover())
        elif c == "gh-assets":
            out(cmd_gh_assets(a[1]))
        elif c == "gh-install":
            gh_install_any(a[1], a[2] if len(a) > 2 else "")
        elif c == "gh-update":
            gh_install_any(a[1], "", update=True)
        elif c == "file-install":
            install_file(a[1])
        elif c == "remove-entry":
            generic_remove(a[1])
        elif c == "local-files":
            out(local_files())
        elif c == "pick-file":
            out(pick_file())
        elif c == "cleanup-info":
            out(cmd_cleanup_info())
        elif c == "cleanup":
            cmd_cleanup(a[1])
        elif c == "enqueue":
            out(cmd_enqueue(a[1]))
        elif c == "worker":
            cmd_worker()
        elif c == "cancel":
            out(cmd_cancel(a[1]))
        elif c == "clear":
            out(cmd_clear())
        elif c == "featured":
            out(cmd_featured())
        elif c == "catalog":
            out(cmd_catalog())
        elif c == "collections":
            out(cmd_collections())
        elif c == "backup-export":
            out(cmd_backup_export(a[1] if len(a) > 1 else ""))
        elif c == "backup-import":
            out(cmd_backup_import(a[1] if len(a) > 1 else ""))
        elif c == "self-check":
            out(cmd_self_check(a[1] if len(a) > 1 else KSTORE_VERSION))
        elif c == "self-update":
            cmd_self_update()
        elif c == "installed":
            out(cmd_installed())
        elif c == "updates":
            out(cmd_updates(a[1]))
        elif c == "details":
            out(cmd_details(a[1], a[2]))
        elif c == "launch":
            out(cmd_launch(a[1], a[2]))
        elif c == "launchable":
            out(cmd_launchable(a[1], a[2]))
        elif c == "theme":
            out(cmd_theme(a[1], a[2]))
        elif c == "status":
            out(cmd_status())
        elif c == "deb-build":
            deb_build(a[1])
        elif c == "gh-deb":
            gh_deb(a[1])
        elif c == "github-install":
            github_install(a[1])
        elif c == "github-update":
            github_install(a[1], update=True)
        elif c == "games":
            out(cmd_games())
        elif c == "appimage-install":
            appimage_install(a[1])
        elif c == "appimage-update":
            appimage_install(a[1], update=True)
        elif c == "appimage-remove":
            appimage_remove(a[1])
        elif c == "appimage-add":
            appimage_add_local(a[1])
        elif c == "flatpak-install":
            cmd_flatpak_install(a[1])
        elif c == "yay":
            cmd_yay(a[1:])
        elif c == "pacman":
            cmd_pacman(a[1:])
        else:
            raise RuntimeError("Nieznana komenda: " + c)
    except Exception as e:
        if c in ("search", "discover", "catalog", "collections", "backup-export", "backup-import", "self-check", "cleanup-info", "gh-assets", "local-files", "pick-file", "installed", "details", "theme", "status", "launch"):
            out({"error": str(e)} if c != "search" else [{"error": str(e)}])
        else:
            say("BŁĄD: " + str(e))
        sys.exit(1)


if __name__ == "__main__":
    main()
