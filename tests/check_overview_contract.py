#!/usr/bin/env python3
"""Static cross-layer contract and independent example consistency checks.
Not a PostgreSQL execution or Elm/Haskell compilation test.
"""
import json,re,runpy
from pathlib import Path
r=Path(__file__).resolve().parents[1]
read=lambda p:(r/p).read_text()
fixture=json.loads(read('tests/fixtures/overview.json'))
hs=read('Native/src/Wapp/Apps/AiSrvAdmin/Overview/Types.hs')
elm=read('Wapp/wapp/AiSrvAdmin/Domain/Overview.elm')
sql=read('Native/src/Wapp/Apps/AiSrvAdmin/Overview/Statements.hs')
fields=set(re.findall(r'\b(\w+)\s*::\s*(?:Text|Maybe Text|InvocationSummary|StructuredSummary|Inventory|Outstanding|\[Bucket\]|\[ProviderActivity\])\b',hs))
# Extract actual fixture keys and verify declared result fields in all layers.
data=fixture['data']
records=[data,data['invocations'],data['structured'],data['inventory'],data['outstanding'],data['buckets'][0],data['providers'][0]]
keys={k for obj in records for k in obj}
for k in keys:
    assert re.search(r'\b'+k+r'\s*::',hs),('Haskell field',k)
    assert re.search(r'\b'+k+r'\s*:',elm),('Elm field',k)
    assert '"'+k+'"' in elm,('Elm decoder',k)
    assert "'"+k+"'" in sql,('SQL projection',k)
# Independent fixture invariant checks from the real DB harness, with no DB calls.
module=runpy.run_path(str(r/'tests/check_overview_db.py'),run_name='overview_test_helpers')
module['check']({'case':'live','data':data})
assert data['structured']['scSuccessPct'] is None
assert 'terminal.kind=5' in sql and 'terminal.kind=4' in sql
assert 'exists (select 1 from cresponse' in sql
assert 'count(*) filter(where outcome=' in sql
assert 'statement_timestamp()' in sql and 'sc_structured_request' in sql
assert not re.search(r'\b(insert into|update\s+\w+\s+set|delete from|create index)\b',sql,re.I)
assert 'ais_resource_description' in sql and "'grantsIneligible'" in sql
assert 'providerusage' not in sql and 'assetresponselink' not in sql
assert len(re.findall(r'\$1\b',sql))==2 # one explanatory comment, one embedded parameter
print('PASS: SQL/Haskell/Elm result keys, example invariants, separate ledgers, read-only overview and deferred scope')
