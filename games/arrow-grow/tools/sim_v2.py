#!/usr/bin/env python3
"""화살 키우기 1판 / 2판 초안 / 2판 확정 제안을 한 발 단위로 돌려 본다.
실행: python3 sim_v2.py [판 수]   (표준 라이브러리만 쓴다)
규칙 1판 부분은 tests/harness/Balance.luau 와 같은 순서로 산다(강화 먼저, 그다음 싼 골드 강화).
사람 모형(맞히는 비율, 급소를 따라가는 늦음)은 모두 가정이다."""
import random, sys, statistics as st
from multiprocessing import Pool

ARROWS=["나무","강철","금","다이아","거대 통나무","기차","고래","성","화산","달"]
# ---------- 1판 ----------
V1=dict(name="1판",T=5,dmg=[10,40,160,640,2560],fork=[1]*5,
 gate=[250,2500,15000,90000,550000],boss=[300,2000,13000,85000,550000],gold=[10,50,250,1250,6000],
 ch=[.25,.10,.06,.04,.025],pity=[8,25,40,60,100],speedMax=16,plates=[0]*5,gatePieces=[9,10,12,14,16],
 parts=[16,16,17,17,22],storm=None,weak=None,ult=None,golden=None,wall=False,travel=[8]*5)
# ---------- 2판 초안: 글에 없는 값은 (추정) ----------
DR=dict(name="초안",T=9,dmg=[10*4**i for i in range(10)],fork=[1]*10,
 gate=V1['gate']+[int(550000*6**k) for k in (1,2,3,4,5)],boss=V1['boss']+[int(550000*6**k) for k in (1,2,3,4,5)],
 gold=V1['gold']+[6000*5**k for k in (1,2,3,4,5)],ch=[.25,.10,.06,.04,.025,.015,.01,.008,.006],pity=[8,25,40,60,100,150,220,280,350],
 speedMax=16,plates=[5]*10,gatePieces=[9,10,12,14,16]+[16]*5,parts=[16,16,17,17,22]+[22]*5,storm=None,
 weak=dict(dwell=3.0,mult=2.0,area=.07),ult=dict(hits=None,sec=20,dmg=12),golden=dict(p=.05,hp=1.0,limit=20,mul=10),wall=False,travel=[8]*10)
# ---------- 2판 확정 제안 ----------
V2=dict(name="제안",T=10,dmg=[10*4**i for i in range(10)],fork=[1,2,2,3,3,4,4,5,5,6],
 gate=[300,6500,40000,360000,1.8e6,1.2e7,6.0e7,3.5e8,1.6e9,8.0e9],
 boss=[360,5200,36000,300000,1.7e6,1.2e7,6.0e7,3.5e8,1.6e9,8.0e9],
 gold=[10,50,250,1250,6000,24000,100000,400000,1600000,6400000],
 ch=[.25,.12,.08,.06,.045,.027,.018,.012,.009,.01],pity=[8,20,30,40,55,90,130,180,240,200],speedMax=24,
 plates=[8,8,10,10,10,12,12,12,12,12],gatePieces=[18,20,24,26,28,30,30,30,30,30],parts=[16,16,17,17,22,22,22,22,22,22],
 storm=dict(fill=20,base=5.0,per=.5,max=10,cost=2000,grow=3.0,mult=2,finish=3.0,start=.5),weak=None,ult=None,
 golden=dict(p=.05,hp=.6,limit=20,mul=10,pity=30,first=6),wall=True,travel=[8]*10)
CAP_PC,CAP_PHONE=60,30
WALL_SHARE=.25      # 갈래 화살 가운데 보스 옆 성벽에 꽂히는 비율(설계값)
WALL_GAP=1.2        # 성벽 조각이 떨어지는 가장 짧은 간격
WALL_BLOCKS=40; WALL_BACK=25.0

LIFE=4.0
def conc(ev):
    best=cur=0;i=0
    for t,n in ev:
        cur+=n
        while ev[i][0]<t-LIFE: cur-=ev[i][1];i+=1
        best=max(best,cur)
    return best
def run(C,seed,eff=.85,who=None,buy=True,maxT=40*3600):
    R=random.Random(seed).random
    T=C['T'];own=1;sp=cr=stL=0;gold=0;t=0.;out=[]
    gauge=(C['storm']['start']*C['storm']['fill'] if C['storm'] else 0.);ug=0.;storm=0.;nextUlt=False
    gk=0;gseen=0
    first_break=None
    for s in range(T):
        d0=C['dmg'][s];enh=0;mats=0;hp=C['gate'][s];maxhp=hp;gate=True;np=C['gatePieces'][s]
        t0=t;t+=C['travel'][s];kills=0;streak=0
        brk=[];rew=[];pcs=0;pev=[];arrows=0;tshoot=0.;killT=[];born=t;goldB=False;dead=None
        ng=nf=0;storms=[];wallc=0.;lastW=-9;blk=[];peak=0;wh=0
        spot_from=t;
        def dur(): return C['storm']['base']+C['storm']['per']*stL
        done=False
        while not done:
            rate=2+.25*sp;dt=1/rate;t+=dt;tshoot+=dt
            if t>maxT: return None
            instorm=C['storm'] and t<storm
            vis=C['fork'][s]*(C['storm']['mult'] if instorm else 1)
            arrows+=min(vis,CAP_PC/rate)
            hit=R()<eff
            dmg=0
            if hit:
                dmg=d0*(1+.2*enh)*C['fork'][s]
                if R()<.05+.03*cr: dmg*=2
                if instorm: dmg*=C['storm']['mult']
                W=C['weak']
                if W and not gate:
                    if who=='none': p=W['area']
                    else:
                        lag,acc=who;ph=(t-born)%W['dwell'];p=acc if ph>lag else W['area']
                    if R()<p: dmg*=W['mult'];wh+=1
                if C['ult']:
                    ug+=dt
                    if ug>=C['ult']['sec']:
                        ug=0;dmg=d0*(1+.2*enh)*C['ult']['dmg'];t+=.35;storms.append(t)
            # 폭풍: 시간만큼 차고 저절로 시작, 끝에 큰 한 방이 저절로 나간다
            if C['storm']:
                if storm and t>=storm:
                    storm=0.;dmg+=d0*(1+.2*enh)*C['fork'][s]*rate*C['storm']['finish'];brk.append(t);pcs+=5;pev.append((t,5))
                elif not storm and hit:
                    gauge+=dt
                    if gauge>=C['storm']['fill']: gauge=0;storm=t+dur();storms.append(t)
            # 성벽: 옆으로 샌 갈래 화살이 쌓이면 조각이 떨어진다(내 화면에서만)
            if C['wall']:
                blk=[b for b in blk if t-b<WALL_BACK]
                wallc+=WALL_SHARE*max(0,vis-1)+(0.6 if not hit else 0)
                if wallc>=2 and t-lastW>=WALL_GAP and len(blk)<WALL_BLOCKS:
                    wallc=0;lastW=t;blk.append(t);brk.append(t);pcs+=2;pev.append((t,2))
            if goldB and t>dead:
                nf+=1;goldB=False;hp=maxhp=C['boss'][s];born=t;continue
            if dmg<=0: continue
            p0=pcs;old=hp;hp-=dmg
            a=int((1-old/maxhp)*np+1e-9);b=min(np,int((1-max(0,hp)/maxhp)*np+1e-9))
            n=b-a
            if n>0 and np:
                brk.append(t);pcs+=n*(2 if C['wall'] else 1)
                if not gate or C['wall']:
                    rew.append(t)
                    if C['wall']:
                        g=C['gold'][s]*(10 if goldB else 1);gold+=g*n/np*(1.0 if gate else .5)
            if pcs>p0: pev.append((t,pcs-p0))
            if first_break is None and brk: first_break=t
            if hp<=0:
                brk.append(t);rew.append(t);pcs+=C['parts'][s];pev.append((t,C['parts'][s]))
                if gate:
                    gate=False;gt=t-t0;np=C['plates'][s]
                else:
                    kills+=1;gk+=1;gseen+=1;killT.append(t-born);mats+=1+int(R()*3)
                    g=C['gold'][s]*(10 if goldB else 1);gold+=g*(.5 if C['wall'] else 1)
                    if goldB: ng+=1;mats+=5;goldB=False
                    streak+=1
                    if streak>=C['pity'][s] or R()<C['ch'][s]: done=True
                    while buy:
                        ag=False
                        if enh<10 and mats>=2+2*enh: mats-=2+2*enh;enh+=1;ag=True
                        o=[]
                        if sp<C['speedMax']: o.append((int(30*1.7**sp+.5),0))
                        if cr<15: o.append((int(40*1.7**cr+.5),1))
                        if C['storm'] and stL<C['storm']['max'] and s>=2: o.append((C['storm']['cost']*C['storm']['grow']**stL,2))
                        if o:
                            c,k=min(o)
                            if gold>=c:
                                gold-=c;ag=True
                                if k==0: sp+=1
                                elif k==1: cr+=1
                                else: stL+=1
                        if not ag: break
                hp=maxhp=C['boss'][s];born=t
                G=C['golden']
                if G and not done and (R()<G['p'] or gk==G.get('first',-1) or gseen>=G.get('pity',1e9)):
                    goldB=True;gseen=0;hp=maxhp=C['boss'][s]*G['hp'];dead=t+G['limit']
        def gaps(x):
            x=[t0+C['travel'][s]]+x+[t];g=[b-a for a,b in zip(x,x[1:])];return max(g)
        tt=t-t0
        out.append(dict(time=tt,at=t,kills=kills,gate=gt,kill=st.mean(killT),kill0=killT[0],rew=tshoot/len(rew) if rew else 0,
          rewgap=gaps(rew),brk=len(brk)/tshoot*60,brkgap=gaps(brk),conc=conc(pev),pcs=pcs/tshoot*60,vis=arrows/tshoot,
          enh=enh,sp=sp,cr=cr,stL=stL,ng=ng,nf=nf,storm=(tshoot/len(storms) if storms else 0),gold=gold,wh=wh))
    return dict(first=first_break,st=out)

def job(a): return run(*a)
def many(C,n,**k):
    with Pool() as p: r=p.starmap(_run,[(C,i+1,k) for i in range(n)])
    return [x for x in r if x]
def _run(C,i,k): return run(C,i,**k)
def q(v,p): v=sorted(v);return v[int(p*(len(v)-1)+.5)]
def mmss(x): x=int(x);return f"{x//3600}:{x%3600//60:02d}:{x%60:02d}" if x>=3600 else f"{x//60}:{x%60:02d}"
def table(title,res):
    print("\n==",title,"==  첫 부서짐",round(st.median(r['first'] for r in res),1),"초")
    print("성 | 누적 10/50/90% | 성문초 보스수 | 첫보스초 평균보스초 | 보상간격 최장 | 보이는 화살/초 | 부서짐/분 조각/분 최장빈틈 동시조각 | 폭풍간격 | 강화 속도 치명 폭풍 | 황금 잡음/놓침")
    for s in range(len(res[0]['st'])):
        g=lambda k,p=.5:q([r['st'][s][k] for r in res],p)
        m=lambda k:st.mean(r['st'][s][k] for r in res)
        print(f"{s+1:2d} | {mmss(g('at',.1))} / {mmss(g('at'))} / {mmss(g('at',.9))} | {g('gate')-8:4.0f} {g('kills'):4.0f} | {g('kill0'):5.1f} {g('kill'):5.1f} | {g('rew'):5.2f} {g('rewgap'):5.1f} | {g('vis'):5.1f} | {g('brk'):5.0f} {g('pcs'):5.0f} {g('brkgap'):5.1f} {g('conc',.9):4.0f} | {m('storm'):4.0f} | {g('enh')} {g('sp')} {g('cr')} {g('stL')} | {m('ng'):.1f}/{m('nf'):.1f}")
if __name__=="__main__":
    n=int(sys.argv[1]) if len(sys.argv)>1 else 200
    table("1판 보통(85%)",many(V1,n))
    print("\n#### 초안: 급소를 맞히는 사람별 (6번 뒤 수치는 글에 없어 추정)")
    WHO={"잘(0.45초 늦음, 95%)":(.45,.95),"보통(0.8초, 75%)":(.8,.75),"서툼(1.3초, 40%)":(1.3,.4),"안 노림·휴대전화 자동":'none',"휴대전화 톡(1.2초, 60%)":(1.2,.6)}
    for k,w in WHO.items():
        r=many(DR,max(40,n//4),who=w)
        five=[x['st'][3]['at'] for x in r];moon=[x['st'][8]['at'] for x in r]
        d=lambda key,s:st.median(x['st'][s][key] for x in r)
        print(f"{k}: 화살 다섯 {mmss(q(five,.5))}, 달 {mmss(q(moon,.1))}/{mmss(q(moon,.5))}/{mmss(q(moon,.9))}; 보상 간격 성1~9 "+" ".join(f"{d('rew',s):.1f}" for s in range(9))+f"; 황금 놓침 {sum(y['nf'] for x in r for y in x['st'])/max(1,sum(y['nf']+y['ng'] for x in r for y in x['st']))*100:.0f}%")
        if k.startswith("보통"): table("초안 보통",r)
    print("\n#### 제안")
    table("제안 보통(85%)",many(V2,n))
    for k,e in (("휴대전화 자동(92%)",.92),("서툰 사람(60%)",.6)):
        r=many(V2,max(40,n//4),eff=e);moon=[x['st'][8]['at'] for x in r];six=[x['st'][4]['at'] for x in r]
        print(k,"기차",mmss(q(six,.5)),"달",*(mmss(q(moon,p)) for p in (.1,.5,.9)),"| 부서짐 최장 빈틈(성별)",*(round(q([x['st'][s]['brkgap'] for x in r],.5),1) for s in range(9)))
    r=many(V2,40,buy=False,maxT=60*3600);print("강화를 안 사는 사람: 달",mmss(q([x['st'][8]['at'] for x in r],.5)) if r else "60시간 넘음", len(r),"/40")
