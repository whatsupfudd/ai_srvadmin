#!/usr/bin/env python3
from pathlib import Path
import re,json,yaml
r=Path(__file__).resolve().parents[1]
read=lambda p:(r/p).read_text()
y=yaml.safe_load(read('aisrvadmin.yaml'))
a=read('Wapp/wapp/AiSrvAdmin/Actions/Catalogue.elm')
ui=read('Wapp/wapp/AiSrvAdmin/Components/Ui.elm')
p=read('Wapp/wapp/AiSrvAdmin/Pages/Home.elm')
conf=read('Wapp/wapp/AiSrvAdmin/Config.elm')
n=read('Native/src/Wapp/Apps/AiSrvAdmin/ModulesDef.hs')
s=read('Native/src/Wapp/Apps/AiSrvAdmin/Statements.hs')
assert y['uid'] in conf
assert y['libs']==[{'DynRoutes':'js/dynRouter.js'},{'Natives':'aisrvadmin'}]
actions={x['id'] for x in y['functions'] if x['id']!='home'}
assert actions==set(re.findall(r'\("(ais\w+)",\s*\w+,',a))
assert set(re.findall(r'invokeWithSwap "#ais-workspace" "(\w+)"',ui+p))==actions
assert set(re.findall(r'action = "(\w+)"',a))==set(re.findall(r'\("(listCatalogue|saveProvider)",',n))
assert len(re.findall(r'listStmt \w+ =',s))==8
assert 'A.id "ais-workspace"' in ui and 'R.Forward' in a
assert 'ais_resource_description' in s and '.secret' not in s
assert 'fetch(' not in read('Wapp/resources/js/aisrvadmin-ui.js') and 'WebSocket' not in read('Wapp/resources/js/aisrvadmin-ui.js')
assert 'easyWordy_v2.js' in read('Wapp/wapp/RootLayout.elm')
assert 'wsConnect ' not in read('Wapp/wapp/AiSrvAdmin/MainFrame.elm')
json.loads(read('Wapp/elm.json'))
print('PASS: YAML, route/export/target associations, 8 static SQL read branches, application UID, browser boundary, Elm dependency JSON')
