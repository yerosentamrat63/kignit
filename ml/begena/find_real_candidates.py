"""Search YouTube (no sign-in needed) for recordings of each notated hymn; writes candidates for fetch_real.py.

    python find_real_candidates.py [LIMIT]   # outputs to $BEGENA_YT_DIR (default ./yt_search/)
"""
import os
import json, re, subprocess, sys, time, difflib
OUT=os.environ.get('BEGENA_YT_DIR', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'yt_search')) + '/'; os.makedirs(OUT, exist_ok=True)
d=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'data', 'begena_hymns.json'), encoding='utf-8'))
songs=[h for h in d['songs'] if h.get('strings')]
songs.sort(key=lambda h:-len(h['strings']))
LIMIT=int(sys.argv[1]) if len(sys.argv)>1 else 90
def norm(s): return re.sub(r'[\s\W_\u1360-\u1368]+','',s)
def search(q):
    r=subprocess.run(['yt-dlp','--flat-playlist','--sleep-requests','1','--print','%(id)s\t%(title)s\t%(duration)s\t%(channel)s',f'ytsearch8:{q}'],capture_output=True,text=True,timeout=120)
    if '429' in r.stderr: return None
    res=[]
    for l in r.stdout.splitlines():
        p=l.split('\t')
        if len(p)==4: res.append(dict(id=p[0],title=p[1],duration=float(p[2]) if p[2] not in ('NA','None','') else None,channel=p[3]))
    return res
BAD=['ክራር','kirar','krar','choir','መዝሙር ቡድን','orchestra','ኦርኬስትራ','ማሲንቆ','masinko']
def title_match(ht, vt):
    a,b=norm(ht),norm(vt)
    if a and a in b: return 'exact'
    sm=difflib.SequenceMatcher(None,a,b); m=sm.find_longest_match(0,len(a),0,len(b))
    # fuzzy: compare hymn title to best window of same length
    best=0
    for i in range(0,max(1,len(b)-len(a)+1)):
        best=max(best,difflib.SequenceMatcher(None,a,b[i:i+len(a)]).ratio())
    return 'fuzzy%.2f'%best if best>=0.8 else None
cands=[]; n429=0
for h in songs[:LIMIT]:
    zem=h['zemari'].replace('ዘማሪት','').replace('ዘማሪ','').strip()
    zparts=[p for p in zem.split() if len(p)>1 and p not in ('ሊቀ','መዘምራን','መምህር','ቀሲስ','ዲያቆን','መጋቤ','ሊቀ-መዘምራን')]
    found=None; seen=[]
    for q in [f"{h['title']} በገና", f"{h['title']} {zem} በገና"]:
        res=search(q)
        if res is None:
            n429+=1; print('429',flush=True)
            if n429>=3: break
            time.sleep(60); continue
        res=sorted(res,key=lambda v:('ትምህርት' in v['title'] or 'lesson' in v['title'].lower()))
        for v in res:
            seen.append(v)
            tm=title_match(h['title'],v['title'])
            if not tm: continue
            tl=(v['title']+' '+v['channel']).lower()
            if any(b in tl for b in BAD) and 'በገና' not in v['title']: continue
            beg=('በገና' in tl) or ('begena' in tl) or ('begana' in tl)
            zm=any(p in tl for p in zparts)
            if not (beg or zm): continue
            if not v['duration'] or not (60<=v['duration']<=900): continue
            found=dict(song_id=h['id'],title=h['title'],titleEn=h.get('titleEn'),zemari=h['zemari'],kignit=h['kignit'],n_string_lines=len(h['strings']),
                youtube_id=v['id'],youtube_title=v['title'],channel=v['channel'],duration=v['duration'],
                match_reason=f"title:{tm}; lesson_video:{'ትምህርት' in v['title']}; begena_kw:{beg}; zemari_match:{zm}; query:{q}")
            break
        if found or n429>=3: break
        time.sleep(2)
    if n429>=3: print('stopping: repeated 429'); break
    print(h['id'], h['title'], '->', (found['youtube_id']+' | '+found['youtube_title']+' | '+found['match_reason']) if found else 'NONE', flush=True)
    if found: cands.append(found)
    json.dump(cands,open(OUT+'candidates.json','w'),ensure_ascii=False,indent=1)
    time.sleep(2)
print('TOTAL',len(cands))
