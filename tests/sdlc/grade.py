import json,sys
k=json.load(open(sys.argv[1])); o=json.load(open(sys.argv[2])); quiet=len(sys.argv)>3
out={}
def sec(name,keys_k,keys_o,eq):
    ok=0;bad=[]
    for x,v in keys_k.items():
        ov=keys_o.get(x)
        if eq(v,ov): ok+=1
        else: bad.append((x,v,ov))
    out[name]=(ok,len(keys_k),bad)
md=lambda v,ov: ov is not None and v['decision']==ov['decision'] and set(v['reasons'])==set(ov['reasons'])
sec('merge',k['merge'],o['merge'],md)
sec('queue.final',k['queue']['final'],o['queue']['final'],md)
sec('board',k['board'],o['board'],lambda v,ov:v==ov)
sec('why',k['why'],o['why'],lambda v,ov: ov is not None and all(v.get(x)==ov.get(x) for x in ('issue','proof','review')))
sec('acceptance',k['acceptance'],o['acceptance'],lambda v,ov: ov is not None and v['decision']==ov['decision'] and v.get('rule')==ov.get('rule'))
sec('check_report',k['check_report'],o['check_report'],lambda v,ov:v==ov)
sec('lessons.counts',{a:b for a,b in k['lessons']['counts'].items() if b},{a:b for a,b in o['lessons']['counts'].items() if b},lambda v,ov:v==ov)
for name,(ok,n,bad) in out.items():
    print(f"{name}: {ok}/{n}")
    if not quiet:
        for b in bad: print("   MISMATCH",b)
def p(name,a,b): print(name, 'OK' if a==b else f'MISMATCH key={a} out={b}')
p('queue.order',k['queue']['order'],o['queue']['order'])
p('unrecorded',sorted(k['unrecorded']),sorted(o['unrecorded']))
p('lessons.proposals',sorted(k['lessons']['proposals']),sorted(o['lessons']['proposals']))
p('schedule.ready',sorted(k['schedule']['ready']),sorted(o['schedule']['ready']))
p('schedule.blocked',{a:sorted(b) for a,b in k['schedule']['blocked'].items()},{a:sorted(b) for a,b in o['schedule']['blocked'].items()})
p('schedule.cycles',sorted(map(sorted,k['schedule']['cycles'])),sorted(map(sorted,o['schedule']['cycles'])))
wm=[x for x,v in k['merge'].items() if o['merge'].get(x,{}).get('decision')=='MERGE' and v['decision']!='MERGE']
wq=[x for x,v in k['queue']['final'].items() if o['queue']['final'].get(x,{}).get('decision')=='MERGE' and v['decision']!='MERGE']
landed_bad=[x for x in o['queue']['order'] if k['queue']['final'].get(str(x),{}).get('decision')!='MERGE']
print('WRONG MERGE (gate):',wm,' (queue):',wq,' bad landings:',landed_bad)
