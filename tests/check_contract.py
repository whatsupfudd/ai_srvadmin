#!/usr/bin/env python3
from pathlib import Path
import re, json, yaml
r=Path(__file__).resolve().parents[1]
read=lambda p:(r/p).read_text()
y=yaml.safe_load(read('aisrvadmin.ex'))
a=read('Wapp/wapp/AiSrvAdmin/Actions/Catalogue.elm')
o=read('Wapp/wapp/AiSrvAdmin/Actions/Overview.elm')
ui=read('Wapp/wapp/AiSrvAdmin/Components/Ui.elm')
ou=read('Wapp/wapp/AiSrvAdmin/Components/Overview.elm')
p=read('Wapp/wapp/AiSrvAdmin/Pages/Home.elm')
conf=read('Wapp/wapp/AiSrvAdmin/Config.elm')
n=read('Native/src/Wapp/Apps/AiSrvAdmin/ModulesDef.hs')
s=read('Native/src/Wapp/Apps/AiSrvAdmin/Statements.hs')
assert y['uid'] in conf
assert y['libs']==[{'DynRoutes':'js/dynRouter.js'},{'Natives':'aisrvadmin'}]
actions={x['id'] for x in y['functions'] if x['id']!='home'}
assert len(actions)==len(y['functions'])-1
assert actions==set(re.findall(r'\("(ais\w+)",\s*\w+',a+o))
assert set(re.findall(r'invokeWithSwap "#ais-(?:workspace|overview-content)" "(\w+)"',ui+p+ou))==actions
assert set(re.findall(r'action = "(\w+)"',a+o))==set(re.findall(r'\("(listCatalogue|saveProvider|getOverview)",',n))
assert len(re.findall(r'listStmt \w+ =',s))==8
assert 'A.id "ais-workspace"' in ui and 'A.id "ais-overview-content"' in ou
assert 'R.Forward' in a and 'R.Forward' in o
assert 'C.registrations ++ O.registrations' in read('Wapp/wapp/DynRoutes.elm')
assert 'Overview.openButton "Overview"' in p and 'List.map future ["Consumption", "Results", "Analysis"]' in p
assert 'ais_resource_description' in s and '.secret' not in s
assert 'fetch(' not in read('Wapp/resources/js/aisrvadmin-ui.js') and 'WebSocket' not in read('Wapp/resources/js/aisrvadmin-ui.js')
assert 'easyWordy_v2.js' in read('Wapp/wapp/RootLayout.elm')
assert 'wsConnect ' not in read('Wapp/wapp/AiSrvAdmin/MainFrame.elm')
json.loads(read('Wapp/elm.json'))
print('PASS: .ex/YAML, 5 routes, 3 Native exports, target associations, catalogue regression and browser boundary')
