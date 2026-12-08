#!/usr/bin/env python3
"""Execute the exact embedded overview SQL via psql, in session-local temp tables.
No persistent data is created or modified. Use a development DB connection.
Usage: python tests/check_overview_db.py "$TEST_DB"
       python tests/check_overview_db.py --emit > /tmp/overview-test.sql
       python tests/check_overview_db.py --live "$TEST_DB"  # actual catalogue smoke
"""
import json, re, subprocess, sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
source=(root/'Native/src/Wapp/Apps/AiSrvAdmin/Overview/Statements.hs').read_text()
query=source.split('[TH.singletonStatement|',1)[1].split('|]',1)[0].strip()
assert len(re.findall(r'\$1\b',query))==1

def statement(hours):
    assert hours in (1,24,168,720)
    return re.sub(r'\$1\b',str(hours),query)

# Exact column names/types used by the inspected source schema, minimal temporary
# projection. Actual database smoke below independently checks real table layout.
setup=r'''
BEGIN;
SET LOCAL TIME ZONE 'UTC';
SET LOCAL search_path TO pg_temp, pg_catalog;
CREATE TEMP TABLE aiservice(uid int, name text, status int);
CREATE TEMP TABLE servfunction(uid int, eid uuid, aiservice_fk int);
CREATE TEMP TABLE crequest(uid int, created_at timestamp, function_eid uuid, resource_snapshot jsonb);
CREATE TEMP TABLE cresponse(uid int, crequest_fk int, created_at timestamp);
CREATE TEMP TABLE reqexec(uid int, crequest_fk int, created_at timestamp, kind int);
CREATE TEMP TABLE sc_structured_request(created_at timestamptz, state text, deadline timestamptz, resource_snapshot jsonb);
CREATE TEMP TABLE aimodel(uid bigint, status int);
CREATE TEMP TABLE modeldeployment(uid bigint, status int);
CREATE TEMP TABLE account(uid int, status int);
CREATE TEMP TABLE resourcegrant(uid bigint, status int);
CREATE TEMP TABLE ais_resource_description(grant_uid bigint);
CREATE TEMP TABLE servaccount(uid int, status int, authmethod int);
CREATE TEMP TABLE servauth(servaccount_fk int, status int, secret text);
CREATE TEMP TABLE overview_test_results(case_name text, payload jsonb);
'''
seed=r'''
INSERT INTO aiservice VALUES (1,'Current Provider',1),(2,'Disabled',2);
INSERT INTO servfunction VALUES (1,'00000000-0000-0000-0000-000000000001',1);
INSERT INTO aimodel VALUES (1,1),(2,2);
INSERT INTO modeldeployment VALUES (1,1),(2,1),(3,2);
INSERT INTO account VALUES (1,1),(2,2);
INSERT INTO resourcegrant VALUES (1,1),(2,1),(3,2);
INSERT INTO ais_resource_description VALUES (1);
INSERT INTO servaccount VALUES (1,1,1),(2,1,1),(3,1,1),(4,1,2),(5,2,1),(6,1,1);
INSERT INTO servauth VALUES (1,1,'synthetic'),(3,1,'one'),(3,1,'two'),(4,1,'synthetic'),(6,1,'   ');
-- Seven recent logical requests; two outside the first hour (one unresolved).
-- The response with earlier error and multiple response rows still counts once.
INSERT INTO crequest VALUES
 (1,now()-interval '15 minutes','00000000-0000-0000-0000-000000000001','{"provider":"Snapshot Provider"}'),
 (2,now()-interval '14 minutes','00000000-0000-0000-0000-000000000001',null),
 (3,now()-interval '13 minutes','00000000-0000-0000-0000-000000000002',null),
 (4,now()-interval '12 minutes','00000000-0000-0000-0000-000000000001',null),
 (5,now()-interval '11 minutes','00000000-0000-0000-0000-000000000001',null),
 (6,now()-interval '10 minutes','00000000-0000-0000-0000-000000000001',null),
 (7,now()-interval '9 minutes','00000000-0000-0000-0000-000000000001',null),
 (8,now()-interval '3 hours','00000000-0000-0000-0000-000000000001',null),
 (9,now()-interval '35 days','00000000-0000-0000-0000-000000000001',null),
 (10,now()+interval '2 days','00000000-0000-0000-0000-000000000001',null);
INSERT INTO cresponse VALUES (1,1,now()-interval '8 minutes'),(2,1,now()-interval '7 minutes'),(3,8,now()-interval '2 hours'),(4,7,now()+interval '2 days');
INSERT INTO reqexec VALUES
 (1,1,now()-interval '14 minutes',5),
 (2,2,now()-interval '10 minutes',5),
 (3,3,now()-interval '11 minutes',5),(4,3,now()-interval '10 minutes',4),
 (5,4,now()-interval '11 minutes',1),(6,4,now()-interval '10 minutes',1),
 (7,5,now()-interval '10 minutes',2),
 (8,6,now()-interval '9 minutes',3),
 (9,7,now()+interval '2 days',5);
INSERT INTO sc_structured_request VALUES
 (now()-interval '10 minutes','completed',now()-interval '9 minutes','{"provider":"Snapshot Provider"}'),
 (now()-interval '10 minutes','failed',now()-interval '9 minutes','{"provider":"Snapshot Provider"}'),
 (now()-interval '10 minutes','unknown',now()-interval '9 minutes',null),
 (now()-interval '10 minutes','running',now()+interval '2 hours',null),
 (now()-interval '10 minutes','running',now()-interval '9 minutes','{"provider":"Snapshot Provider"}'),
 (now()-interval '3 hours','completed',now()-interval '2 hours',null),
 (now()-interval '35 days','running',now()-interval '34 days',null),
 (now()+interval '2 days','running',now()+interval '3 days',null);
'''

def record(case,hours,frozen=False):
    q=statement(hours)
    if frozen: q=q.replace("statement_timestamp()", "transaction_timestamp()")
    return f"INSERT INTO overview_test_results SELECT '{case}', q.payload::jsonb FROM ({q}) q;\n"

# Also verify the session-local time zone interpretation and fixed-duration
# bucketing across DST (the non-UTC case is checked by conservation/durations).
# Changing the timezone after inserting legacy wall-clock values intentionally
# changes their interpretation; those counts are not compared to UTC expectations.
sql=setup+record('empty',24)+seed+''.join(record(str(h),h) for h in (1,24,168,720))+"SET LOCAL TIME ZONE 'America/New_York';\n"+record('nonutc',720)+r'''
SET LOCAL TIME ZONE 'UTC';
TRUNCATE crequest,cresponse,reqexec,sc_structured_request;
-- A clock-frozen variant checks exact [start,end) and adjacent slot boundaries.
INSERT INTO crequest VALUES
 (1,now()-interval '1 hour','00000000-0000-0000-0000-000000000001',null),
 (2,now()-interval '55 minutes','00000000-0000-0000-0000-000000000001',null),
 (3,now(),'00000000-0000-0000-0000-000000000001',null),
 (4,now()-interval '1 hour 1 microsecond','00000000-0000-0000-0000-000000000001',null);
INSERT INTO sc_structured_request SELECT created_at at time zone 'UTC','running',now()+interval '1 hour',null FROM crequest;
''' + record('boundary',1,True) + r'''
SELECT jsonb_build_object('case',case_name,'data',payload)::text FROM overview_test_results ORDER BY case_name;
ROLLBACK;
'''

def check(payload):
    data=payload['data']; case=payload['case']
    inv=data['invocations']; sc=data['structured']; inventory=data['inventory']; outstanding=data['outstanding']
    i=lambda x:int(x)
    assert i(inv['invTotal'])==sum(i(inv[k]) for k in ['invResponses','invErrors','invTimeouts','invUnresolved']),case
    assert i(sc['scTotal'])==sum(i(sc[k]) for k in ['scCompleted','scFailed','scRunning','scUnknown','scOverdue']),case
    assert sum(i(b['bucketInvocations']) for b in data['buckets'])==i(inv['invTotal']),case
    assert sum(i(b['bucketStructured']) for b in data['buckets'])==i(sc['scTotal']),case
    assert sum(i(p['providerInvocations']) for p in data['providers'])==i(inv['invTotal']),case
    assert sum(i(p['providerStructured']) for p in data['providers'])==i(sc['scTotal']),case
    assert i(inventory['grantsEnabled'])==i(inventory['grantsEligible'])+i(inventory['grantsIneligible']),case
    from datetime import datetime, timedelta
    dt=lambda x:datetime.fromisoformat(x.replace('Z','+00:00'))
    buckets=data['buckets']; count={'1h':12,'24h':24,'7d':7,'30d':30}[data['period']]
    duration={'1h':3600,'24h':86400,'7d':604800,'30d':2592000}[data['period']]
    assert len(buckets)==count and dt(data['asOf'])-dt(data['windowStart'])==timedelta(seconds=duration),case
    assert buckets[0]['bucketStart']==data['windowStart'] and buckets[-1]['bucketEnd']==data['asOf'],case
    assert all(buckets[j]['bucketEnd']==buckets[j+1]['bucketStart'] for j in range(count-1)),case
    assert all(dt(b['bucketEnd'])-dt(b['bucketStart'])==timedelta(seconds=duration//count) for b in buckets),case
    if case=='live': return
    if case=='empty':
        assert inv['invTotal']==sc['scTotal']=='0' and inv['invSuccessPct'] is None and sc['scSuccessPct'] is None
        assert not data['providers'] and all(v=='0' for v in inventory.values()) and all(v=='0' for v in outstanding.values())
    elif case=='boundary':
        assert inv['invTotal']==sc['scTotal']=='2'
        assert inv['invUnresolved']==sc['scRunning']=='2'
        assert inv['invSuccessPct'] is None and sc['scSuccessPct'] is None
        assert [b['bucketInvocations'] for b in buckets]==['1','1']+['0']*10
        assert [b['bucketStructured'] for b in buckets]==['1','1']+['0']*10
    elif case=='nonutc':
        assert data['legacyTimeZone']=='America/New_York'
    else:
        assert inv['invTotal']==('7' if case=='1' else '8')
        assert inv['invResponses']==('1' if case=='1' else '2')
        assert inv['invErrors']=='1' and inv['invTimeouts']=='1' and inv['invUnresolved']=='4'
        assert inv['invSuccessPct']==('33.3' if case=='1' else '50.0')
        assert sc['scTotal']==('5' if case=='1' else '6')
        assert sc['scCompleted']==('1' if case=='1' else '2')
        assert sc['scFailed']==sc['scRunning']==sc['scUnknown']==sc['scOverdue']=='1'
        assert sc['scSuccessPct']==('50.0' if case=='1' else '66.7')
        assert outstanding=={'invOutstanding':'5','scRecordedRunning':'1','scDeadlinePassed':'2'}
        assert inventory=={'providersEnabled':'1','modelsEnabled':'1','deploymentsEnabled':'2','consumersEnabled':'1',
                           'grantsEnabled':'2','grantsEligible':'1','grantsIneligible':'1','accountsCredentialIssues':'4'}
        providers={(p['provider'],p['basis']):(p['providerInvocations'],p['providerStructured']) for p in data['providers']}
        assert providers[('Snapshot Provider','snapshot')]==('1','3')
        assert providers[('Current Provider','current_function')]==(('5' if case=='1' else '6'),'0')
        assert providers[('Unattributed','unknown')]==('1',('2' if case=='1' else '3'))

if __name__=='__main__':
    if sys.argv[1:]==['--emit']:
        print(sql); sys.exit(0)
    live=len(sys.argv)==3 and sys.argv[1]=='--live'
    if (not live and len(sys.argv)!=2) or (len(sys.argv)==2 and sys.argv[1].startswith('--')):
        raise SystemExit(__doc__)
    db=sys.argv[-1]
    if live:
        # Read-only transaction on the real installed AI Server schema; no fixtures.
        sql="BEGIN READ ONLY;\nSELECT jsonb_build_object('case','live','data',q.payload::jsonb)::text FROM ("+statement(24)+") q;\nROLLBACK;\n"
    cp=subprocess.run(['psql','-X','-qAt','-v','ON_ERROR_STOP=1','-d',db],input=sql,text=True,capture_output=True,check=False)
    if cp.returncode: raise SystemExit(cp.stderr)
    results=[json.loads(l) for l in cp.stdout.splitlines() if l.startswith('{')]
    assert {x['case'] for x in results}==({'live'} if live else {'empty','1','24','168','720','nonutc','boundary'})
    for row in results:
        check(row); print('PASS:',row['case'])
