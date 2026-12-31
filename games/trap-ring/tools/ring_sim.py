"""고리 길 간이 모의 3판. 재미를 증명하지 않는다. 규칙이 주는 유인의 방향만 본다.
가정(모두 미확인): 한 번에 떨어질 확률, 실력 차이, 한 칸 3초, 떨어지면 2.5초.
규칙: 곧은 길 둘(한쪽에 칸 다섯)을 이은 고리. 사람 8. 문은 곧은 길의 시작(칸 0, 5)에 있고 네 명씩 나눠 쓴다.
저마다 맞은편 줄에 고정된 자기 칸이 있다(문에서 5~8칸 앞, 판마다 섞는다). 그래서 깔 자리가 모자라는 일이 없다.
남이 걸리면 항아리 +hit. 자기 함정 앞에서 [건넌다 / 옆길로 간다]. 옆길로 가면 함정이 한 단계 세지고 한 바퀴 더 찬다.
건너면 항아리를 갖고, 떨어지면 keep 만큼만. 어느 쪽이든 함정은 사라진다. 한 단계 이상 건너뛰기는 두 번까지.
솟을 때 그 칸에 있던 사람에게는 해가 없다(이미 계산이 끝난 칸이므로 저절로 그렇다)."""
import random, statistics as st, sys
SKILL=[0.4,0.7,0.7,1.0,1.0,1.0,1.5,2.0]; NAMES={0:'고수',3:'보통',7:'최약'}
def game(ride,rng,q=(0.22,0.34,0.46),plain=0.02,slots=10,T=150.0,sec=3.0,fall=2.5,seed=2.0,hit=2.0,keep=0.25,step=0.25):
    n=len(SKILL); c=[None]*slots; seat=list(range(n)); rng.shuffle(seat); gate=[5*(k//4) for k in seat]; mine=[(5*(k//4)+5+k%4)%slots for k in seat]; pos=[rng.randrange(slots) for _ in range(n)]; nxt=[i*0.37%3 for i in range(n)]
    score=[0.0]*n; own=[None]*n; falls=[0]*n; hits=[0]*n; picks=[0]*n; pots=[]; got=[0]*n; boom=[0]*n; snap=[]; tick=30.0
    while True:
        i=min(range(n),key=lambda j:nxt[j]); t=nxt[i]
        while tick<=min(t,T): snap.append(score[:]); tick+=1.0
        if t>=T: break
        s=pos[i]
        if s==gate[i] and own[i] is None and T-t>sec*8:
            k=mine[i]; c[k]=dict(o=i,pot=seed,lv=0); own[i]=k; picks[i]+=1
        p=c[s]; f=0
        if p is None: f=rng.random()<min(.9,plain*SKILL[i])
        elif p['o']==i:
            if p['lv']<min(ride(i),2) and T-t>sec*slots*1.25: p['lv']+=1
            else:
                f=rng.random()<min(.9,q[p['lv']]*SKILL[i]); pots.append(p['pot']); score[i]+=p['pot']*(keep if f else 1)
                boom[i]+=f; got[i]+=not f; c[s]=None; own[i]=None
        else:
            f=rng.random()<min(.9,q[p['lv']]*SKILL[i])
            if f: p['pot']+=hit; hits[p['o']]+=1
        falls[i]+=f; score[i]+=step; nxt[i]=t+sec+f*fall; pos[i]=(s+1)%slots
    for p in c:
        if p: score[p['o']]+=p['pot']*0.5
    top=max(score); lead=None; ch=0                            # 2점 넘게 앞선 1위가 바뀐 횟수(30초 뒤)
    for x in snap:
        o=sorted(range(n),key=lambda j:-x[j])
        if x[o[0]]-x[o[1]]>=2:
            if lead is not None and o[0]!=lead: ch+=1
            lead=o[0]
    return dict(score=score,falls=falls,hits=hits,picks=picks,got=got,boom=boom,pots=pots,lead=ch,win=rng.choice([j for j in range(n) if score[j]==top]),
                team=(sum(score[j] for j in (0,7,1,6))-sum(score[j] for j in (2,3,4,5))))
def many(ride,R,**k):
    rng=random.Random(5); return [game(ride,rng,**k) for _ in range(R)]
def report(R,**k):
    for lab,r in (("모두 바로 건넘",0),("모두 한 번 참음",1),("모두 두 번 참음",2)):
        g=many(lambda i:r,R,**k); P=[p for x in g for p in x['pots']]; m=lambda key:"/".join(f"{st.mean(x[key][i] for x in g):.1f}" for i in (0,3,7))
        print(f"{lab}: 항아리 평균 {st.mean(P):.1f} 씨앗만 {sum(p<=2 for p in P)/len(P):.0%} 8점이상 {sum(p>=8 for p in P)/len(P):.0%} | 깖 {m('picks')} 거둠 {m('got')} 자폭 {m('boom')} 걸렸다 {m('hits')} 떨어짐 {m('falls')} | 우승 "+"/".join(f"{sum(x['win']==i for x in g)/R:.2f}" for i in (0,3,7))+f" | 확실한 1위 바뀜 {st.mean(x['lead'] for x in g):.1f} | 섞은 팀 승률 {sum(x['team']>0 for x in g)/R:.2f}")
    for who in (0,3,7):
        out=[]
        for r in (0,1,2):
            g=many(lambda i:r if i==who else 1,R,**k); out.append(f"{st.mean(x['score'][who] for x in g):.1f}")
        print(f"  {NAMES[who]}만 바꿈(남은 한 번 참음): 바로 {out[0]} / 한 번 {out[1]} / 두 번 {out[2]}")
if __name__=='__main__':
    R=int(sys.argv[1]) if len(sys.argv)>1 else 800
    print("세 숫자는 고수/보통/최약 순서. 남은 자리는 모두 '한 번 참음'")
    for lab,k in (("고른 값 q=.22/.42/.62",dict(q=(.22,.42,.62))),("견줌: 모두 조금 덜 떨어짐 q=.16/.32/.50",dict(q=(.16,.32,.50))),("견줌: 모두 더 떨어짐 q=.30/.50/.70",dict(q=(.30,.50,.70)))):
        print("== "+lab); report(R,**k)
