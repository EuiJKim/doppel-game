#!/usr/bin/env python3
"""성·마차 길·채석장을 한 발 단위로 90초씩 쏴서 2판의 통과 기준을 잰다. 실행: python3 shots_v3.py [사람 수]
힘은 sim_v3.py 로 키운 사람이 그곳에 간 순간의 값을 그대로 쓴다."""
import sys,random,statistics as st
from sim_v3 import *
CAP=60
def snap(seed,mins=60,d=14):
    m=Me(seed,dict(P));S=[];ov=m.visit
    def v(w,sec): S.append((w,m.tier,m.t,m.nreb,state(m)));ov(w,sec)
    m.visit=v;os=m.step
    while m.t<d*mins*60:
        if not m.newstage and random.Random(int(m.t*7)+seed).random()<.02: S.append(('castle',m.tier,m.t,m.nreb,state(m)))
        os()
    return S
def state(m):
    c=m.c;f=max(c['fork'][min(m.tier,10)-1],min(6,2+m.nreb) if m.nreb else 1)
    return dict(d=m.D(m.tier)*(1+.2*m.enh)*f*(1+c['blStep']*m.bl)*c['sPm']**m.P*(1+c['cdStep'])**m.cd,cr=.05+.03*m.cr,cm=2,rate=m.rate(),f=f,dur=5+.5*m.st,fin=3+.5*m.fi,bh=m.BH(m.tier))
def shoot(a):
    w,q,seed,T=a;R=random.Random(seed).random;t=0;n=0;br=[0.];rw=[0.];ar=0;g=10.;storm=0;wall=0.;lw=-9
    if w=='wagon': kind=lambda i:(P['trainHp'],20) if i%12==0 else (P['wagonHp'],8)
    elif w=='rock': kind=lambda i:(P['rockHp'],36)
    else: kind=lambda i:(1.,12)
    i=1;h,c=kind(i);mx=hp=h*q['bh'];ready=0.;miss=0
    while t<T:
        t+=1/q['rate'];st_=t<storm;f=q['f']*(2 if st_ else 1);ar+=min(f,CAP/q['rate']);b=False;r=False;dm=0
        hit=R()<.85
        # 옆으로 샌 화살: 성벽 / 길가의 통 / 바위벽
        wall+=.25*(f-1) if hit else .6*f
        if wall>=2 and t-lw>=1.2: wall=0;lw=t;b=True
        if storm and not st_: storm=0;dm+=q['d']*q['rate']*q['fin'];b=True
        if hit:
            dm+=q['d']*(q['cm'] if R()<q['cr'] else 1)*(2 if st_ else 1)
            if not st_:
                g+=1/q['rate']
                if g>=20: g=0;storm=t+q['dur']
        if dm and t>=ready:
            o=int(c*(1-hp/mx)+1e-9);hp-=dm;k=c if hp<=0 else int(c*(1-hp/mx)+1e-9)
            if k>o: b=r=True
            if hp<=0:
                i+=1;h,c=kind(i);mx=hp=h*q['bh'];ready=t+{'wagon':P['wagonGap'],'rock':P['rockGap'],'castle':0}[w];n+=1
        elif dm: miss+=1
        if b: br.append(t)
        if r: rw.append(t)
    gap=lambda x:max(b-a for a,b in zip(x,x[1:]+[t]))
    return dict(w=w,ar=ar/t,br=(len(br)-1)/t*60,bg=gap(br),re=t/max(1,len(rw)-1),rg=gap(rw),n=n/t*60,idle=miss/(t*q['rate']))
if __name__=='__main__':
    n=int(sys.argv[1]) if len(sys.argv)>1 else 4
    with Pool(4) as p:
        S=[x for s in p.map(snap,range(n)) for x in s]
        print("곳 | 때 | 표본 | 초당 화살 | 분당 부서짐(중앙, 10%) | 부서짐 빈틈(중앙, 90%) | 보상 간격(중앙, 90%) | 보상 빈틈(중앙, 90%) | 분당 쓰러뜨린 수 | 빈 곳을 쏜 몫")
        for w in('castle','wagon','rock'):
            for nm,f in(('첫 환생 전',lambda r,t:r==0),('환생 1~10',lambda r,t:0<r<=10),('환생 11~',lambda r,t:r>10)):
                a=[(w,x[4],i,90) for i,x in enumerate(S) if x[0]==w and f(x[3],x[1])][:3000]
                if not a: print(w,nm,'없음');continue
                r=p.map(shoot,a,50);g=lambda k,z=.5:q([x[k] for x in r],z)
                print(f"{w} | {nm} | {len(a)} | {g('ar'):.1f} | {g('br'):.0f}, {g('br',.1):.0f} | {g('bg'):.1f}, {g('bg',.9):.1f} | {g('re'):.2f}, {g('re',.9):.2f} | {g('rg'):.1f}, {g('rg',.9):.1f} | {g('n'):.0f} | {g('idle'):.0%}")
