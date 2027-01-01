#!/usr/bin/env python3
"""화살 키우기 3판 경제 모의 (보스 한 마리, 마차 한 대, 수정 한 덩이 단위).
실행: python3 sim_v3.py <명령> [사람 수]   명령: calib first days choice rebirth speed wow stage1 all
한 발 단위의 빈틈은 shots_v3.py 가 따로 잰다. 사람 모형(맞힘 85%, 사는 차례, 가는 때)은 모두 가정이다."""
import random,sys,math,statistics as st,copy
from multiprocessing import Pool

P=dict(
 dmg=[10*4**i for i in range(10)], fork=[1,2,2,3,3,4,4,5,5,6], armG=4.0,
 gate=[300,6500,4e4,3.6e5,1.8e6,1.2e7,1.2e8,1.2e9,1.2e10,1.2e11],
 boss=[360,5200,3.6e4,3e5,1.7e6,1.2e7,1.2e8,1.2e9,1.2e10,1.2e11], H=10.0,
 gold=[20,50,250,1250,6e3,2.4e4,1e5,4e5,1.6e6,6.4e6], G=4.0,
 ch=[.25,.12,.08,.06,.045,.05,.05,.05,.05,.05], pity=[8,20,30,40,55,40,40,40,40,40], chE=.08, pityE=25,
 # 강화: 식
 sp=(30,1.7,24), cr=(40,1.7,15), st=(2000,3.0,10),
 cd=(6000,1.8,None), gm=(400,1.8,None), cdStep=.15, gmStep=.10,
 bl=(10,1.03,None), me=(15,1.25,None), fi=(15,1.25,20), blStep=.10, meStep=.10, fiStep=.5,
 # 장소: 보스 체력 1만큼을 깎을 때 받는 양(보스 골드 배수 / 재료 개수 / 수정 개수)
 wagonHp=.12, wagonGold=.12*7, trainEvery=12, trainHp=1.0, trainGold=11, wagonGap=.5,
 rockHp=3.0, rockMats=12, rockCry=12, rockGap=1.5,
 seed=0, # 환생 직후 가진 골드 = 시작 성 보스 골드의 몇 배
 frag=.15, # 황금 기차 하나 = 별 조각 max(1, 화살 번호*frag)
 # 쌓인 짐: 그곳을 비운 동안 찬다. 다 부수면 빈 마차/잔 수정(몫이 empty 배)이 온다
 loadW=4, maxW=30, loadR=.25, maxR=2, empty=.15,
 hop=3.0, walk=8.0,
 # 환생
 tap=0, hor=900, fut=(1,1.0), thr=.5, # 사람 모형: 얼마나 앞을 보나
 openTier=6, wear=(8,.25,20), # 활시위가 닳는 시간(분): 처음, 환생마다 더, 상한
 base=1.0, rec=10, # 별 = base*닿은 화살 + rec*기록을 넘은 화살 수
 sP=(3,1), sPm=1.25, sG=(3,2), sM=(3,2), sA=(2,1), sS=5, back=15, waitReb=180,
)
LIGHT=[0,5e2,3e4,1e6,1e8,1e11,1e14,1e17,1e20,1e25,1e32,1e39]
class Me:
    def __init__(s,seed,c,eff=.85,mode='smart',reb='rate',stopkey=None):
        s.R=random.Random(seed).random;s.c=c;s.eff=eff;s.mode=mode;s.reb=reb
        s.recReb=5;s.P=s.Gs=s.Ms=s.A=s.S=0;s.stars=0;s.nreb=0;s.best=1;s.maxpow=0;s.total=0.
        s.sp=s.bl=s.me=s.fi=0;s.cry=0.;s.ev=[];s.log=[];s.rows=[];s.hist=[];s.t=0.;s.visits=0;s.fieldT={'castle':0.,'wagon':0.,'rock':0.};s.limit=1e18;s.last={};s.frag=0;s.hop_t=0.;s.tok=0.;s.tt=0.;s.lw=30.;s.lr=2.;s.lt=0.;s.visitlog=[]
        s.reset()
    def reset(s):
        c_=s.c['back']
        s.tier=min(1+s.A,max(1,s.best-c_));s.start=s.tier;s.enh=0
        for k in('cr','cd','gm','st'): setattr(s,k,0)
        s.gold=(s.c['seed']*s.BG(s.tier) if s.nreb else 0.);s.mats=0.;s.run0=s.t;s.streak=0;s.gk=0;s.gate=True;s.passed=s.tier-1;s.newstage=True;s.tierT={s.tier:s.t}
    # ---- 수치
    def arr(s,a,i): return a[i-1] if i<=10 else None
    def D(s,t): return s.c['dmg'][min(t,10)-1]*s.c['armG']**max(0,t-10)
    def BH(s,t): return s.c['boss'][min(t,10)-1]*s.c['H']**max(0,t-10)
    def GH(s,t): return s.c['gate'][min(t,10)-1]*s.c['H']**max(0,t-10)
    def BG(s,t): return s.c['gold'][min(t,10)-1]*s.c['G']**max(0,t-10)
    def rate(s): return 2+.25*s.sp
    def per(s): # 맞은 한 번의 평균 피해(폭풍 평균 포함)
        c=s.c;cr=.05+.03*s.cr;cm=2
        b=s.D(s.tier)*(1+.2*s.enh)*max(c['fork'][min(s.tier,10)-1],min(6,2+s.nreb) if s.nreb else 1)*(1+c['blStep']*s.bl)*c['sPm']**s.P*(1+c['cdStep'])**s.cd
        dur=5+.5*s.st;fill=20/s.eff;cyc=fill+dur
        return b*((1+cr*(cm-1))*(fill+2*dur)+(3+c['fiStep']*s.fi)/s.eff)/cyc
    def dps(s): return s.per()*s.rate()*s.eff
    def gx(s): return (1+s.c['gmStep']*s.gm)*(1+.25*s.Gs)
    def mx(s): return (1+s.c['meStep']*s.me)*(1+.25*s.Ms)
    def kt(s,hp): return max(1.,hp/s.per()+.5)/(s.rate()*s.eff)
    def cost(s,k):
        b,g,m=s.c[k];l=getattr(s,k)
        if m is not None and l>=m: return None
        return round(b*g**l) if g>1.1 else round(b+(g-1)*100*l)
    # ---- 사기: 싼 것부터
    def buy(s,log=True):
        n=0;tap=s.c['tap']
        if tap and log: s.tok=min(30,s.tok+(s.t-s.tt)*tap);s.tt=s.t
        while 1:
            ag=False
            if tap and log:
                if s.tok<1: break
                s.tok-=1
            if s.enh<10 and s.mats>=2+2*s.enh: s.mats-=2+2*s.enh;s.enh+=1;ag=True
            o=[(s.cost(k),k) for k in('sp','cr','cd','gm') if s.cost(k)]
            if s.tier>3 or s.passed>=3:
                if s.cost('st'): o.append((s.cost('st'),'st'))
            x,k=min(o)
            if s.gold>=x: s.gold-=x;setattr(s,k,getattr(s,k)+1);ag=True
            o=[(s.cost(k),k) for k in('bl','me','fi') if s.cost(k)]
            x,k=min(o)
            if s.cry>=x: s.cry-=x;setattr(s,k,getattr(s,k)+1);ag=True
            if not ag: break
            n+=1
        if n and log: s.ev.append((s.t,'buy'))
        if log: s.light()
        return n
    def light(s):
        p=s.dps()
        if p>s.maxpow: s.maxpow=p;s.pow.append((s.t,p)) if hasattr(s,'pow') else setattr(s,'pow',[(s.t,p)])
    # ---- 장소
    def fill(s):
        m=(s.t-s.lt)/60;s.lt=s.t
        s.lw=min(max(s.lw,s.c['maxW']),s.lw+m*s.c['loadW']);s.lr=min(s.c['maxR'],s.lr+m*s.c['loadR'])
    def income(s,where,sec): # 평균 수입으로 미리 셈
        t=s.tier;c=s.c;s.fill()
        if where=='wagon':
            ht=(11*max(c['wagonGap'],s.kt(c['wagonHp']*s.BH(t)))+max(1,s.kt(c['trainHp']*s.BH(t))))/12
            n=sec/ht;full=min(n,s.lw);return (full+c['empty']*(n-full))*(11*c['wagonGold']+c['trainGold'])/12*s.BG(t)*s.gx(),0,0
        r=sec/(s.kt(c['rockHp']*s.BH(t))+c['rockGap']);full=min(r,s.lr);r=full+c['empty']*(r-full)
        return 0,r*c['rockMats']*s.mx(),r*c['rockCry']*s.mx()
    def after(s,g,m,y):
        keep=(s.gold,s.mats,s.cry,s.enh,s.sp,s.cr,s.cd,s.gm,s.bl,s.me,s.st,s.fi)
        s.gold+=g;s.mats+=m;s.cry+=y;s.buy(False);a=s.dps()
        s.gold,s.mats,s.cry,s.enh,s.sp,s.cr,s.cd,s.gm,s.bl,s.me,s.st,s.fi=keep
        return a
    def chp(s,t): return (s.c['ch'][t-1],s.c['pity'][t-1]) if t<=10 else (s.c['chE'],s.c['pityE'])
    def remain(s):
        p,pi=s.chp(s.tier);n=(1-(1-p)**max(1,pi-s.streak))/p
        return n*s.kt(s.BH(s.tier))+(s.kt(s.GH(s.tier)) if s.gate else 0)
    def choose(s):
        """똑똑한 사람: 다녀오는 시간보다 아끼는 시간이 길면 간다."""
        if s.mode=='castle' or s.passed<3: return None
        d=s.dps();rem=min(s.c['hor'],s.remain())
        if rem<20: return None
        best=None
        if s.mode!='wagon' and s.passed>=4 and s.kt(s.c['rockHp']*s.BH(s.tier))<60:
            s.fill()
            if s.lr>=1.99 and s.remain()>20: return 1,'rock',2*(s.kt(s.c['rockHp']*s.BH(s.tier))+s.c['rockGap'])-.01
        if s.mode!='rock' and s.c['frag'] and s.kt(s.c['trainHp']*s.BH(s.tier))<30:
            s.fill()
            if s.lw>=s.c['maxW']-.5:
                n=24;return 1,'wagon',(n-2)*max(s.c['wagonGap'],s.kt(s.c['wagonHp']*s.BH(s.tier)))+2*max(.5,s.kt(s.c['trainHp']*s.BH(s.tier)))-.01
        for w in('wagon',):
            if s.mode=='rock': continue
            if w=='rock' and s.passed<3: continue
            secs=(45,90,150) if w=='wagon' else tuple((s.kt(s.c['rockHp']*s.BH(s.tier))+1.5)*k for k in(1,2,3))
            for sec in secs:
                a=s.after(*s.income(w,sec))
                # 이번 성에서 아끼는 시간 + 남는 강화가 다음 성에서 아끼는 몫(이번 성의 절반으로 본다)
                save=(rem*s.c['fut'][w=='wagon'])*(1-d/a)-sec-2*s.c['hop']
                if save>s.c['thr']*sec and(best is None or save/sec>best[0]): best=(save/sec,w,sec)
        return best
    def visit(s,w,sec):
        c=s.c;t0=s.t;s.visits+=1;s.visitlog.append((s.t,w));s.fill();s.t+=c['hop'];end=s.t+sec;i=0
        while s.t<end-1e-6 and s.t<s.limit:
            if w=='wagon':
                i+=1;tr=i%c['trainEvery']==0
                h=c['trainHp'] if tr else c['wagonHp'];g=c['trainGold'] if tr else c['wagonGold']
                s.t+=max(c['wagonGap'],s.kt(h*s.BH(s.tier)));k=1 if s.lw>=1 else c['empty'];s.lw=max(0,s.lw-1);s.frag+=(tr and k==1)*max(1,round(s.tier*c['frag']));s.gold+=k*g*s.BG(s.tier)*s.gx()
            else:
                s.t+=s.kt(c['rockHp']*s.BH(s.tier))+c['rockGap'];k=1 if s.lr>=1 else c['empty'];s.lr=max(0,s.lr-1);s.mats+=k*c['rockMats']*s.mx();s.cry+=k*c['rockCry']*s.mx()
            s.buy()
        s.t+=c['hop'];s.lt=s.t;s.hop_t+=2*c['hop'];s.fieldT[w]+=s.t-t0
    # ---- 환생
    def starsAt(s,t):
        """늘 받는 몫(닿은 화살 번호) + 지난 환생 기록을 넘은 화살마다."""
        return round(s.c['base']*t)+s.c['rec']*max(0,t-s.recReb)
    def wantReb(s):
        if s.reb=='never' or s.tier<s.c['openTier'] or s.t-s.run0<60*min(s.c['wear'][2],s.c['wear'][0]+s.c['wear'][1]*s.nreb): return False
        if s.reb=='early': return True
        return s.remain()>{'rate':s.c['waitReb'],'late':600}[s.reb]
    def rebirth(s):
        g=s.starsAt(s.tier)+s.frag;s.frag=0;s.rows.append(dict(best=s.best,dps=s.dps(),t0=s.run0,t=s.t,dur=s.t-s.run0,tier=s.tier,stars=g,M=s.c['sPm']**s.P));s.stars+=g;s.nreb+=1;s.hist.append(dict(s.tierT,t0=s.run0));s.recReb=max(s.recReb,s.tier)
        c=s.c
        while 1:
            f=lambda k,l:c[k][0]+c[k][1]*l
            o=[(f('sP',s.P),'P'),(f('sG',s.Gs),'Gs'),(f('sM',s.Ms),'Ms')]
            if 1+s.A<s.best-c['back']: o.append((f('sA',s.A),'A'))
            if not s.S: o.append((c['sS'],'S'))
            x,k=min(o)
            if s.stars<x: break
            s.stars-=x;setattr(s,k,getattr(s,k)+1)
        s.t+=15;s.ev.append((s.t,'rebirth'));s.reset()
    # ---- 성
    def step(s):
        """보스 하나(또는 성문)."""
        t=s.tier;c=s.c
        if s.newstage:
            s.newstage=False;s.t+=s.c['walk'] if s.nreb==0 and t<=10 else s.c['hop']
            if s.wantReb(): s.rebirth();return
        elif s.nreb or s.tier>=6:
            if s.gate and s.wantReb() : s.rebirth();return
            if s.wantReb() and s.remain()>300: s.rebirth();return
        w=s.choose()
        if w: s.visit(w[1],w[2]);s.buy();return
        t0=s.t
        if s.gate:
            s.t+=s.kt(s.GH(t));s.gold+=s.BG(t)*s.gx();s.gate=False;s.passed=max(s.passed,t);s.ev.append((s.t,'gate'));s.buy();s.fieldT['castle']+=s.t-t0;return
        s.gk+=1;gold=s.R()<.05 or s.gk%30==0 or(s.nreb==0 and s.gk==6)
        ti=s.kt(s.BH(t)*(.6 if gold else 1))
        if gold and ti>20: ti=20;s.t+=ti;return
        s.t+=ti;s.gold+=s.BG(t)*(10 if gold else 1)*s.gx();s.mats+=(1+int(s.R()*3)+(5 if gold else 0))*s.mx()
        s.streak+=1;p,pi=s.chp(t);s.fieldT['castle']+=s.t-t0
        if s.streak>=pi or s.R()<p:
            s.tier+=1;s.streak=0;s.enh=0;s.mats=0;s.gate=True;s.newstage=True;s.tierT[s.tier]=s.t
            new=s.tier>s.best;s.best=max(s.best,s.tier);s.ev.append((s.t,'arrow' if new else 'arrow2'))
        s.buy()
    def play(s,until):
        s.limit=until
        while s.t<until: s.step()

def days(a):
    seed,c,mins,kw=a
    kw=dict(kw);cart=kw.pop('cart',1);m=Me(seed,c,**kw);out={}
    for d in range(1,31):
        m.play(d*mins*60)
        # 접속하지 않은 동안의 수레: 마차 길 10분어치
        if cart and m.passed>=3 and d<30: m.fill();m.lw=max(m.lw,120)
        if d in(1,3,7,14,30): out[d]=dict(reb=m.nreb,best=m.best,pow=m.maxpow,P=m.P,tier=m.tier,A=m.A,Gs=m.Gs)
    m.out=out;return m.out,m.rows,m.ev,m.pow,m.fieldT,m.visitlog,(m.sp,m.cr,m.cd,m.gm,m.bl,m.me,m.st,m.fi,m.enh),m.hist
def med(x): return st.median(x)
def q(v,p): v=sorted(v);return v[int(p*(len(v)-1)+.5)]
def pool(f,a):
    with Pool(4) as p: return p.map(f,a)
def mm(x): return f"{int(x//60)}:{int(x%60):02d}"
def firstrun(a):
    seed,c,kw,T=a;m=Me(seed,c,reb='never',**kw);r={}
    while m.tier<T and m.t<40*3600: m.step()
    return m.tierT,m.visits,m.fieldT,m.t
def gaps(ev,kinds):
    x=[t for t,k in ev if k in kinds];return [b-a for a,b in zip(x,x[1:])]
if __name__=='__main__':
    cmd=sys.argv[1];n=int(sys.argv[2]) if len(sys.argv)>2 else 24
    if cmd in('calib','all'):
        o=dict(P);o.update(ch=[.25,.12,.08,.06,.045,.027,.018,.012,.009,.01],pity=[8,20,30,40,55,90,130,180,240,200],cd=(1e99,2,None),gm=(1e99,2,None),bl=(1e99,2,None),me=(1e99,2,None),fi=(1e99,2,None))
        r=pool(firstrun,[(i,o,dict(mode='castle'),10) for i in range(n*8)])
        print("2판 수치로 맞춤 확인(설계 1:00 3:15 6:48 11:41 17:42 26:14 38:38 55:44 1:18:54):",*[mm(med([x[0][t] for x in r])) for t in range(2,11)])
    if cmd in('first','all'):
        for mode in('castle','smart','wagon','rock'):
            r=pool(firstrun,[(i,P,dict(mode=mode),12) for i in range(n*4)])
            print("첫 판",mode,*[mm(med([x[0][t] for x in r])) for t in range(2,13)],"들른 횟수",med([x[1] for x in r]))
    if cmd in('days','all'):
        for mins in(30,60,120):
            r=pool(days,[(i,P,mins,{}) for i in range(n)])
            print(f"\n하루 {mins}분")
            for d in(1,3,7,14,30):
                g=lambda k:med([x[0][d][k] for x in r]);print(f"  {d:2d}일 환생 {g('reb'):.0f} 최고 화살 {g('best'):.0f} ({q([x[0][d]['best'] for x in r],.1)}~{q([x[0][d]['best'] for x in r],.9)}) 힘 {g('pow'):.1e} 별의힘 {g('P'):.0f} 시작 {1+g('A'):.0f}")
            k=min(len(x[1]) for x in r);idx=[0,1,2,3,4,6,9,14,19,29,39,59,79]
            print("  환생 번째:걸린 분(닿은 화살,별)"," ".join(f"{i+1}:{med([x[1][i]['dur'] for x in r])/60:.0f}({med([x[1][i]['tier'] for x in r]):.0f},{med([x[1][i]['stars'] for x in r]):.0f})" for i in idx if i<k))
            f=lambda w:med([x[4][w]/sum(x[4].values()) for x in r]);print(f"  시간 몫 성 {f('castle'):.0%} 마차 {f('wagon'):.0%} 채석 {f('rock'):.0%}; 옮김 간격 {mins*30/med([len(x[5]) for x in r]):.1f}분")
            for nm,ks in(('강화',('buy',)),('큰 것(새 화살·환생)',('arrow','arrow2','rebirth'))):
                for a,b in((0,1),(1,7),(7,30)):
                    g=[y for x in r for y in gaps([e for e in x[2] if a*mins*60<=e[0]<b*mins*60],ks)]
                    print(f"   {nm} {a}~{b}일 간격 평균 {st.mean(g):.0f}초 90% {q(g,.9):.0f} 99% {q(g,.99):.0f} 최장 {max(g):.0f}")
            print("  마지막 강화",r[0][6])
    if cmd in('choice','all'):
        for mode in('castle','smart','wagon','rock'):
            r=pool(days,[(i,P,60,dict(mode=mode)) for i in range(n)])
            print("장소",mode,[(d,med([x[0][d]['reb'] for x in r]),med([x[0][d]['best'] for x in r]),f"{med([x[0][d]['pow'] for x in r]):.1e}") for d in(1,7,30)])
    if cmd in('rebirth','all'):
        for reb in('early','rate','late','never'):
            r=pool(days,[(i,P,60,dict(reb=reb)) for i in range(n)])
            print("환생",reb,[(d,med([x[0][d]['reb'] for x in r]),med([x[0][d]['best'] for x in r]),f"{med([x[0][d]['pow'] for x in r]):.1e}") for d in(1,3,7,30)])
    if cmd in('speed','all'):
        for nm,c,kw in(('기준',{},{}),('비운 동안 짐 없음',{},dict(cart=0)),('강화를 1초에 하나씩 손으로',dict(tap=1),{}),('강화를 5초에 하나씩 손으로',dict(tap=.2),{}),('옮기는 시간 0초(순간이동을 팔 때)',dict(hop=0.),{}),
          ('수레 짐 2배(칸을 팔 때)',dict(loadW=8,maxW=60),{}),('휴대전화 자동 92%',{},dict(eff=.92)),('서툰 사람 60%',{},dict(eff=.6))):
            k=dict(P);k.update(c);r=pool(days,[(i,k,60,kw) for i in range(n)])
            print(nm,[(d,med([x[0][d]['reb'] for x in r]),st.mean([x[0][d]['best'] for x in r]),f"{med([x[0][d]['pow'] for x in r]):.1e}") for d in(1,7,30)])
    if cmd in('burst','all'):
        r=pool(days,[(i,P,60,{}) for i in range(n)])
        print('환생 뒤: 번째 | 첫 3분에 얻은 화살 | 첫 1분에 산 강화 묶음 | 지난 판의 화살을 다시 얻기까지(분)')
        for i in(1,2,3,5,10,20,40,80):
            A=[];B=[];C=[]
            for x in r:
                if len(x[1])<=i: continue
                t0=x[1][i-1]['t'];e=x[2];A.append(sum(1 for t,k in e if k in('arrow','arrow2') and t0<t<=t0+180));B.append(sum(1 for t,k in e if k=='buy' and t0<t<=t0+60))
                C.append(x[7][i].get(x[1][i-1]['tier'],x[1][i]['t'])-x[7][i].get('t0',t0))
            print(f"  {i}: {med(A):.0f}개 {med(B):.0f}번 {med(C)/60:.1f}분")
    if cmd in('stage1','all'):
        for mins in(30,60,120):
            r=pool(days,[(i,P,mins,dict(mode='castle')) for i in range(n)])
            print("3-1만(성과 환생뿐)",mins,[(d,med([x[0][d]['reb'] for x in r]),med([x[0][d]['best'] for x in r])) for d in(1,3,7,14,30)])
    if cmd in('wow','all'):
        r=pool(days,[(i,P,60,{}) for i in range(n)])
        def at(x,h): return max([p for t,p in x[3] if t<=h*3600],default=0)
        print("힘(1초 피해)이 커지는 때:",*[f"{h}h {med([at(x,h) for x in r]):.1e}" for h in(.05,.1,.2,.3,.5,.75,1,1.5,2,3,5,7,10,14,20,30)])
        L=LIGHT
        for mins in(30,60,120):
            r=pool(days,[(i,P,mins,{}) for i in range(n)])
            def when(x,v): return next((t for t,p in x[3] if p>=v),None)
            o=[]
            for i,v in enumerate(L):
                w=[when(x,v) for x in r];w=[y for y in w if y is not None]
                o.append(f"{i+1}:{med(w)/3600:.2f}h({med(w)/60/mins:.1f}일)" if len(w)>n/2 else f"{i+1}:-")
            print("빛의 단계",mins,*o)
            # 꾸미기가 사고 싶어지는 때: 빛의 단계가 오름, 환생, 처음 얻은 화살. 12명 서버에서 남의 것도 본다.
            for a,b in((0,1),(1,7),(7,30)):
                H=(b-a)*mins/60
                li=st.mean(sum(1 for v in L if (w:=when(x,v)) is not None and a*mins*60<=w<b*mins*60) for x in r)
                cnt=lambda k:st.mean(sum(1 for t,kk in x[2] if kk==k and a*mins*60<=t<b*mins*60) for x in r)
                own=li+cnt('rebirth')+cnt('arrow');print(f"  {a}~{b}일 한 시간에: 빛 {li/H:.2f} 환생 {cnt('rebirth')/H:.1f} 기록 화살 {cnt('arrow')/H:.1f} 모두 {own/H:.1f} | 하루에 {own/(b-a):.1f} | 남 11명의 환생·빛 {11*(li+cnt('rebirth'))/H:.0f}")
