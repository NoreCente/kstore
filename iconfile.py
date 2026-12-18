#!/usr/bin/env python3
"""Resolve a batch of icon names without Qt's theme engine or repeated find jobs."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

home = Path.home()
data = [Path(p) for p in os.environ.get('XDG_DATA_DIRS', '').split(':') if p]
data += [Path('/usr/local/share'), Path('/usr/share')]
data = list(dict.fromkeys(data))
roots = [home / '.local/share/icons', home / '.icons'] + [p / 'icons' for p in data]
roots = list(dict.fromkeys(p for p in roots if p.is_dir()))
theme = os.environ.get('ICON_THEME', '')
for settings in (home / '.config/gtk-3.0/settings.ini', home / '.config/gtk-4.0/settings.ini'):
 if theme: break
 try:
  for line in settings.read_text().splitlines():
   if line.strip().startswith('gtk-icon-theme-name='):
    theme = line.split('=',1)[1].strip()
    break
 except OSError: pass
themes = list(dict.fromkeys([theme] if theme else [])) + ['hicolor','Papirus','Papirus-Dark','breeze','breeze-dark','Adwaita']
sizes = ['48x48','64x64','32x32','128x128','256x256','96x96','scalable','512x512','24x24','22x22','16x16']
categories = ['apps','applications','categories','mimetypes','places','devices','status','legacy']

signature = [theme, str(roots)]
for root in roots:
 for p in [root] + [root / t for t in themes] + [root / t / s for t in themes for s in sizes]:
  try: signature.append(str(p)+':'+str(p.stat().st_mtime_ns))
  except OSError: pass
key = hashlib.sha256('\n'.join(signature).encode()).hexdigest()
cache_dir = Path(os.environ.get('XDG_CACHE_HOME', str(home / '.cache'))) / 'appstore'
cache_dir.mkdir(parents=True, exist_ok=True)
cache_file = cache_dir / 'icon-files-v1.json'
lock = open(cache_dir / 'icon-files.lock', 'a')
fcntl.flock(lock, fcntl.LOCK_EX)
try: cache = json.loads(cache_file.read_text())
except (OSError,ValueError): cache = {}
found = cache.get('files', {}) if cache.get('key') == key else {}


def direct(name):
 if name.startswith('/'):
  return name if Path(name).is_file() else ''
 own = ''
 if '|' in name: name, own = name.split('|',1)
 name = name.removesuffix('.png').removesuffix('.svg')
 for ext in ('png','svg','xpm'):
  if own and Path(own).is_dir():
   for p in (Path(own)/f'{name}.{ext}', Path(own)/'hicolor/48x48/apps'/f'{name}.{ext}'):
    if p.is_file(): return str(p)
  for root in roots:
   for t in themes:
    for s in sizes:
     for c in categories:
      for p in (root/t/s/c/f'{name}.{ext}', root/t/c/s.split('x')[0]/f'{name}.{ext}'):
       if p.is_file(): return str(p)
  for d in data:
   p = d/'pixmaps'/f'{name}.{ext}'
   if p.is_file(): return str(p)
 return ''

names = list(dict.fromkeys(sys.argv[1:]))
missing = []
for name in names:
 if name not in found:
  found[name] = direct(name)
  if not found[name] and not name.startswith('/'): missing.append(name)
# A single bounded walk for all odd-layout icons in this batch.
if missing:
 wanted = {}
 for name in missing:
  base = name.split('|',1)[0].removesuffix('.png').removesuffix('.svg')
  for ext in ('png','svg','xpm'): wanted.setdefault(base+'.'+ext, []).append(name)
 extra_roots = [Path(n.split('|',1)[1]) for n in missing if '|' in n]
 for root in extra_roots + roots:
  seen = set()
  for directory, dirs, files in os.walk(root, followlinks=True):
   try:
    st = os.stat(directory); inode = (st.st_dev, st.st_ino)
   except OSError: dirs[:] = []; continue
   if inode in seen: dirs[:] = []; continue
   seen.add(inode)
   if len(Path(directory).relative_to(root).parts) >= 5: dirs[:] = []
   for file in files:
    for name in wanted.get(file, []):
     if not found[name]: found[name] = str(Path(directory)/file)
  if all(found[n] for n in missing): break
cache_file.write_text(json.dumps({'key':key,'files':found}))
for name in sys.argv[1:]: print(name+'\t'+found.get(name,''))
