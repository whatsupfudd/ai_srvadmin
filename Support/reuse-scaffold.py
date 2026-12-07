#!/usr/bin/env python3
"""Copy the qualified shared infrastructure, not the old application logic."""
from pathlib import Path
import argparse, shutil
p=argparse.ArgumentParser();p.add_argument('ateventure',type=Path);p.add_argument('--replace',action='store_true');a=p.parse_args()
root=Path(__file__).resolve().parents[1]
src=a.ateventure/'Wapp'; dst=root/'Wapp'
files=[('wapp/RootLayout.elm','wapp/RootLayout.elm'),('elm.json','elm.json'),('wapp/AteVenture/MainFrame.elm','wapp/AiSrvAdmin/MainFrame.elm')]
for f,t in files:
    if not (src/f).is_file(): raise SystemExit(f'Missing scaffold: {src/f}')
    if (dst/t).exists() and not a.replace: raise SystemExit(f'Already exists: {dst/t}; use --replace if intended')
for f,t in files:
    out=dst/t;out.parent.mkdir(parents=True,exist_ok=True)
    if 'MainFrame' in f:
        text=(src/f).read_text().replace('AteVenture','AiSrvAdmin').replace('AiSrvAdmin demonstration','AiSrvAdmin workspace')
        out.write_text(text)
    else: shutil.copyfile(src/f,out)
print('Scaffold copied; confirm API host, application registration, common assets and Lib paths.')
