"""GPT-6. Local, manual AIHOT daily edition. No scheduled tasks."""
import datetime as dt
import json, re, uuid, subprocess
from pathlib import Path
HERE=Path.home()/'Library'/'Application Support'/'GL340-InkDesk'
CHINA=dt.timezone(dt.timedelta(hours=8))
API='https://aihot.news/api/v1/dailies/latest'
def today():
    return dt.datetime.now(CHINA).date()
def read_feed():
    HERE.mkdir(parents=True,exist_ok=True)
    actor=HERE/'.reader-id'
    if not actor.exists():
        actor.write_text(str(uuid.uuid4()))
    uid=str(uuid.UUID(actor.read_text().strip()))
    raw=subprocess.check_output(['/usr/bin/curl','--proto','=https','--compressed','-fsS',
          '--max-time','20','--retry','1','--max-filesize','4000000','-A',
          'aihot-api/2.0.0 aihot-actor/'+uid,API],timeout=48)
    return json.loads(raw)
def clean(v):
    return ' '.join(v.split())[:400] if isinstance(v,str) else ''
def edition(data,day):
    r=data['report']
    date=day.isoformat()
    url='https://aihot.news/daily/'+date
    if r.get('date')!=date or r.get('links',{}).get('aihot')!=url:
        raise ValueError('还没取到北京时间今天的 AIHOT 日报，保留原画面')
    pool={}
    for section in r.get('sections',[]):
        tag=clean(section.get('label','')).split('/')[0][:2] or '动态'
        for item in section.get('items',[]):
            if clean(item.get('title')) and re.fullmatch('[A-Za-z0-9_-]+',item.get('id','')):
                pool[item['id']]=(tag,item)
    lead=clean((r.get('lead') or {}).get('title'))
    first=[k for k,(_,v) in pool.items() if clean(v['title'])==lead]
    priority=[i.get('id') for i in r.get('highlights',[])]
    result=[]; titles=set()
    for key in dict.fromkeys(first+priority+list(pool)):
        if key not in pool: continue
        tag,item=pool[key]
        title=clean(item['title'])
        if title in titles:continue
        titles.add(title)
        result.append(dict(title=title))
        if len(result)==3:break
    if len(result)<3: raise ValueError('日报不足三条，保留原画面')
    return dict(date=date.replace('-','.'),day='星期'+'一二三四五六日'[day.weekday()],
                link=url,stories=result)

if __name__=="__main__":
    print(json.dumps(edition(read_feed(),today()),ensure_ascii=False))
