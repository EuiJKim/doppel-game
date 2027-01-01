"""보스 결투장 모의. 사람 모형(반응, 실수, 배움)으로 한 판을 1/50초씩 돌린다.
모든 길이는 스터드, 시간은 초. 체력은 "내가 쉬지 않고 맞힐 때 걸리는 초"로 센다."""
import numpy as np, numba as nb
TR,BO,BAR,ST,HALF=0,1,2,3,4
# 규칙 번호
K=dict(W=0,D=1,circle=2,hp=3,lives=4,iv=5,roll_d=6,roll_t=7,roll_i=8,roll_c=9,
 w_tr=10,w_bo=11,w_bar=12,w_st=13, gap1=14,gap2=15,gap3=16, tr1=17,tr2=18,tr3=19, bo1=20,bo2=21,bo3=22,
 st1=23,st2=24,st3=25, r_bo=26,r_st=27,lane=28,hw=29,v_tr=30,len_tr=31, v_bar=32,bar_hw=33,reach=34,
 hp_bo=35,hp_arm=36,hp_ch=37,stag=38,intro=39,ph2=40,ph3=41,charge_s=42,ch_bo=43,ch_slip=44,storm=45,finale=46,
 plates=47,regrow=48,pair2=49,pair3=50,stag_mul=51,sep=52,half_r=53,slip_w=54,maxw=55,st_gap=56,adj=57,aim=58,ownlast=59,solo=60,intro_n=61,practice=62,waves=63)
NK=64
# 사람: 반응 중앙값, 반응 흩어짐, 실수 바닥, 첫 실수, 배우는 빠르기, 위치 오차, 구르기 때 오차, 맞힘, 구르기 지연, 가림, 결정력
H=dict(rt=0,rs=1,m=2,m0=3,mk=4,pos=5,jit=6,acc=7,rdelay=8,occ=9,rollstop=10,walk=11)
NH=16
@nb.njit(cache=True)
def hit(h,t,x,z,R,pad):
    ty=int(h[0])
    if h[11]<=0: return False
    if ty==0:
        if t<h[5] or t>h[6]: return False
        if abs(x-h[1])>=R[29]+pad: return False
        if R[2]>0: return t<h[5]+0.5
        head=-12+R[30]*(t-h[5]); return head-R[31]-pad<z<head+pad
    if ty==1: return h[5]<=t<h[5]+0.12 and (x-h[1])**2+(z-h[2])**2<(h[3]+pad)**2
    if ty==3: return h[5]<=t<h[5]+0.3 and (x-h[1])**2+(z-h[2])**2<(h[3]+pad)**2
    if ty==2:
        if t<h[5] or t>h[6]: return False
        bx=-h[1]*(R[0]/2+4)+h[1]*R[32]*(t-h[5]); return abs(x-bx)<R[33]+pad and z<h[3]+pad
    if ty==4:
        return h[5]<=t<h[5]+0.2 and x*x+z*z<(h[3]+pad)**2 and x*h[1]+z*h[2]>-pad
    return False
@nb.njit(cache=True)
def clamp(x,z,R):
    if R[2]>0:
        r=np.sqrt(x*x+z*z); m=R[0]/2-1
        if r>m: x*=m/r; z*=m/r
        elif r<11 and r>1e-6: x*=11/r; z*=11/r
        return x,z
    w=R[0]/2-1
    return min(w,max(-w,x)),min(R[1]-1,max(1.0,z))
@nb.njit(cache=True)
def fight(seed,R,P,seen,cheat,LOG,POS):
    """seen: 공격마다 본 횟수(다음 판으로 이어진다). cheat=1: 목숨 무한, 2: 아무 데나 걷는 사람(목숨 무한)
    LOG: 나온 공격 기록, POS: 0.1초마다 자리. 돌려주는 것: 결과 배열"""
    np.random.seed(seed)
    dt=0.02; HZ=np.zeros((400,14)); n=0
    x,z=(0.0,R[1]*0.6) if R[2]==0 else (0.0,28.0)
    hp=R[3]; lives=R[4]; inv=0.0; t=0.0; roll=-1.0; rdx=rdz=0.0; cd=0.0
    vx=vz=0.0; plan_roll=-1.0; prx=prz=0.0; nextd=0.0; phase=1; nxt=2.0; idx=0
    arm=2.0 ; armhp=R[36]; chim=1.0; chhp=R[37]; stag=-1.0; charge=0.5; stormt=-1.0
    bag=np.array([0,1,2,3]); bi=4; last=-1; stun=0.0
    out=np.zeros(32); lastb=0.0; maxb=0.0; nb_=0; lastall=0.0; maxall=0.0; platehp=R[3]/max(1,R[47]); nextpl=R[3]-platehp
    wandt=0.0; wx=wz=0.0; slipcount=0; firstA=0; sweepn=0; free_from=0
    pq=np.zeros((60,3)); pn=0  # 예약된 공격 (시각, 종류, 번호)
    fresh=seen.sum()==0
    while t<R[55]:
        broke=0; crash=0
        # ---- 공격 꺼내기
        if stag>0:
            stag-=dt
            if stag<=0: nxt=max(nxt,t+0.6)
        elif t>=nxt:
            if idx<4 and R[39]>1: k=np.array([0,1,3,2])[idx]; slow=R[39] if seen[k]<R[61] else 1.0
            else:
                slow=1.0
                while True:
                    if bi>=4:
                        bag=np.random.permutation(4); bi=0
                        if bag[0]==last: bag=bag[::-1].copy()
                    k=int(bag[bi]); bi+=1
                    if k==2 and arm<=0: continue
                    if k==3 and chim<=0: continue
                    break
            if k==2 and R[60]>0:
                end=t
                for q in range(free_from,n):
                    if HZ[q,11]>0 or HZ[q,12]>0: end=max(end,HZ[q,6])
                for q in range(pn): end=max(end,pq[q,0]+1.6)
                if end>t: nxt=end+0.05; bi-=1 if idx>=4 or R[39]<=1 else 0; t+=dt; out[31]+=1; continue
            last=k; idx+=1; pq[pn]=(t,float(k),slow); pn+=1
            g=R[14] if phase==1 else (R[15] if phase==2 else R[16])
            pr=0.0 if phase==1 else (R[49] if phase==2 else R[50])
            if k==2 and R[60]>0: g=max(g,R[12]*slow+(R[0]+8)/R[32]-0.4)
            elif idx>4 and np.random.random()<pr:
                # 겹침: 열차/바위/증기 가운데 둘. 닿는 때는 R[52] 이상 벌린다. 휘두르기는 바위하고만.
                k2=k
                for _ in range(20):
                    k2=np.random.randint(0,4)
                    if k2==k or (k2==2 and (arm<=0 or R[60]>0)) or (k2==3 and chim<=0): continue
                    if (k==2 and k2!=1) or (k2==2 and k!=1): continue
                    break
                if k2!=k:
                    w=(R[10],R[11],R[12],R[13]); a=w[k]; b=w[k2]
                    off=max(0.0,a+R[52]-b); pq[pn]=(t+off,float(k2),1.0); pn+=1; g+=off*0.6
            nxt=t+g*(1.25 if slow>1 else 1.0)
        # ---- 예약된 것 펼치기
        i=0
        while i<pn:
            if pq[i,0]<=t and n<380:
                # 아직 닿지 않은 물결(알린 때가 같은 것끼리 하나)이 너무 많으면 0.1초 미룬다
                wv=0; lt=-1.0
                for q in range(free_from,n):
                    if HZ[q,13]==0 and HZ[q,6]>t and HZ[q,4]!=lt: wv+=1; lt=HZ[q,4]
                if wv>=R[63]: pq[i,0]=t+0.1; i+=1; continue
                k=int(pq[i,1]); slow=pq[i,2]; pn-=1; pq[i]=pq[pn]
                n0=n
                if k==0:
                    c=int(R[17] if phase==1 else (R[18] if phase==2 else R[19])); L=R[28]
                    if R[60]>0 and n>free_from: c=min(c,2)
                    me=int(min(4,max(0,np.floor(x/L+2.5)))); hot=np.zeros(5); hot[me]=1; got=1
                    for _ in range(40):
                        if got>=c: break
                        j=np.random.randint(0,5)
                        if hot[j]>0: continue
                        hot[j]=1; run=0; bad=False
                        for q in range(5):
                            run=run+1 if hot[q]>0 else 0
                            if run>R[57]: bad=True
                        if bad: hot[j]=0
                        else: got+=1
                    if R[57]>=2:
                        pass
                    for j in range(5):
                        if hot[j]>0:
                            HZ[n,0]=0;HZ[n,1]=(j-2)*L;HZ[n,4]=t;HZ[n,5]=t+R[10]*slow;HZ[n,6]=HZ[n,5]+(0.5 if R[2]>0 else (R[1]+12+R[31])/R[30]);n+=1
                elif k==1:
                    c=int(R[20] if phase==1 else (R[21] if phase==2 else R[22]))
                    if R[60]>0 and n>free_from: c=min(c,3)
                    for j in range(c):
                        bx,bz=x,z
                        if j>0:
                            for _ in range(20):
                                bx,bz=x+np.random.uniform(-26,26),z+np.random.uniform(-26,26)
                                bx,bz=clamp(bx,bz,R); ok=True
                                for q in range(n0,n):
                                    if (HZ[q,1]-bx)**2+(HZ[q,2]-bz)**2<(2*R[26]+4)**2: ok=False
                                if ok: break
                        HZ[n,0]=1;HZ[n,1]=bx;HZ[n,2]=bz;HZ[n,3]=R[26];HZ[n,4]=t;HZ[n,5]=t+R[11]*slow+0.12*(j if R[59]==0 else (c-1 if j==0 else j-1));HZ[n,6]=HZ[n,5]+0.12;HZ[n,10]=R[35];n+=1
                elif k==2:
                    if R[2]>0:
                        r=np.sqrt(x*x+z*z)+1e-9
                        HZ[n,0]=4;HZ[n,1]=x/r;HZ[n,2]=z/r;HZ[n,3]=R[53];HZ[n,4]=t;HZ[n,5]=t+R[12]*slow;HZ[n,6]=HZ[n,5]+0.2;n+=1
                    else:
                        HZ[n,0]=2;HZ[n,1]=1.0 if np.random.random()<0.5 else -1.0;HZ[n,3]=R[34];HZ[n,4]=t;HZ[n,5]=t+R[12]*slow;HZ[n,6]=HZ[n,5]+(R[0]+8)/R[32];n+=1
                else:
                    c=int(R[23] if phase==1 else (R[24] if phase==2 else R[25]))
                    HZ[n,0]=3;HZ[n,1]=x;HZ[n,2]=z;HZ[n,3]=R[27];HZ[n,4]=t;HZ[n,5]=t+R[13]*slow;HZ[n,6]=HZ[n,5]+0.3;n+=1
                    left=c-1 if k==3 else k-14
                    if left>0: pq[pn]=(t+R[56],13.0+left,1.0); pn+=1
                follow=k>=13
                if follow: k=3
                # 알아채는 때
                sev=seen[k]
                lost=np.random.random()<P[2]+P[3]*np.exp(-sev/P[4])+P[9]
                if follow: lost=False
                for q in range(n0,n):
                    HZ[q,11]=1.0
                    rt=P[0]*(1+0.5*np.exp(-sev/P[4]))*np.exp(P[1]*np.random.normal())
                    for o in range(free_from,n0):
                        if HZ[o,5]>t and HZ[o,4]<t and t-HZ[o,4]<0.6: rt+=0.12; break
                    HZ[q,7]=(HZ[q,5]+(np.random.random()-0.5)*0.7) if lost else t+rt*(0.5 if follow else 1.0)
                    if q>n0: HZ[q,7]=max(HZ[q,7],HZ[n0,7])
                    sk=0.6+0.9*np.exp(-sev/P[4]); HZ[q,8]=np.random.normal()*P[5]*sk; HZ[q,9]=np.random.normal()*P[5]*sk
                if not follow: seen[k]+=1
                continue
            i+=1
        # ---- 사람이 정한다
        if cheat==2:
            wandt-=dt
            if wandt<=0:
                a=np.random.random()*6.2832; s=16.0 if np.random.random()<0.75 else 0.0
                wx,wz=np.cos(a)*s,np.sin(a)*s; wandt=np.random.uniform(0.3,1.6)
            vx,vz=wx,wz
        elif cheat==3: pass
        elif t>=nextd and roll<0 and stun<=0:
            nextd=t+0.1
            best=1e9; bvx=bvz=0.0; broll=-1.0; bm=0.0
            act=[q for q in range(free_from,n) if HZ[q,7]<=t and HZ[q,6]>=t and HZ[q,11]>0]
            hx,hz=(0.0,R[1]*0.62) if R[2]==0 else (x,z)
            if R[2]>0:
                r=np.sqrt(x*x+z*z)+1e-9; hx,hz=x/r*26,z/r*26
            for a in range(-1,16):
                for mi in range(4):
                    if a<0 and mi>0: break
                    mt=(0.25,0.5,0.8,1.2)[mi]
                    if a<0: dx=dz=0.0
                    else: dx,dz=np.cos(a*np.pi/8),np.sin(a*np.pi/8)
                    c=0.0; px,pz=x,z
                    if len(act)>0:
                        for s in range(1,46):
                            tt=t+s*0.04
                            if tt-t<=mt+0.02 and a>=0: px,pz=clamp(px+dx*0.64,pz+dz*0.64,R)
                            for q in act:
                                if hit(HZ[q],tt,px-HZ[q,8],pz-HZ[q,9],R,2.4): c+=(100.0 if s>0 else 0)/(1+0*s); break
                    elif a<0: pass
                    else: px,pz=clamp(x+dx*16*mt,z+dz*16*mt,R)
                    c=min(c,400.0)
                    c+=0.05*np.sqrt((px-hx)**2+(pz-hz)**2)+ (0.0 if a<0 else 0.35+0.25*mt)
                    if c<best: best=c; bvx,bvz=dx*16,dz*16
            if best>=90 and cd<=0.35 and plan_roll<0:
                # 걸어서는 안 된다: 구르기(언제, 어디로)
                rb=1e9
                for a in range(16):
                    dx,dz=np.cos(a*np.pi/8),np.sin(a*np.pi/8)
                    cw=np.full(12,400.0)
                    for w in range(0,12):
                        wait=max(cd,0.0)+w*0.08; c=0.0; px,pz=x,z; inv_used=0
                        for s in range(1,46):
                            tt=s*0.04
                            if wait<tt<=wait+R[7]: px,pz=clamp(px+dx*R[6]/R[7]*0.04,pz+dz*R[6]/R[7]*0.04,R)
                            if wait<=tt<=wait+R[8]: continue
                            for q in act:
                                if hit(HZ[q],t+tt,px-HZ[q,8],pz-HZ[q,9],R,1.3): c+=100.0; break
                        cw[w]=min(c,400.0)+0.03*np.sqrt((px-hx)**2+(pz-hz)**2)+0.02*w+1.0
                    # 사람은 때의 한가운데를 노린다: 앞뒤 0.08초 어긋나도 되는 때를 고른다
                    for w in range(0,11):
                        c=cw[w]+0.3*(cw[w-1] if w>0 else cw[w])+0.3*cw[w+1]
                        if cw[w]<100 and c<rb: rb=c; broll=max(cd,0.0)+w*0.08; prx,prz=dx,dz
                if broll>=0:
                    plan_roll=t+max(0.0,broll+0.03+P[8]+np.random.normal()*P[6]*(0.7+0.9*np.exp(-seen[2]/P[4])))
            vx,vz=bvx,bvz
            if plan_roll>=0: vx=vz=0.0
        # ---- 구르기 시작
        cd-=dt; 
        if plan_roll>=0 and t>=plan_roll and cd<=0 and stun<=0:
            plan_roll=-1.0; roll=0.0; rdx,rdz=prx,prz; cd=R[9]; out[10]+=1
            slip=False
            for q in range(free_from,n):
                if HZ[q,11]<=0 : continue
                for s in range(0,int(R[54]/0.02)+1):
                    if hit(HZ[q],t+s*0.02,x,z,R,1.0): slip=True; break
            if slip: out[11]+=1; charge+=R[44] if stormt<0 else 0.0
        if roll>=0:
            x,z=clamp(x+rdx*R[6]/R[7]*dt,z+rdz*R[6]/R[7]*dt,R); roll+=dt
            if roll>=R[7]: roll=-1.0
        elif stun>0: stun-=dt
        else: x,z=clamp(x+vx*dt,z+vz*dt,R)
        # ---- 맞음
        inv-=dt
        safe=inv>0 or (roll>=0 and roll<=R[8])
        if not safe:
            for q in range(free_from,n):
                if hit(HZ[q],t,x,z,R,1.0):
                    ty=int(HZ[q,0]); ty=2 if ty==4 else ty
                    out[12+ty]+=1; lives-=0 if (R[62]>0 and fresh and idx<=4) else 1; inv=R[5]; stun=0.3; plan_roll=-1.0
                    if HZ[q,7]>HZ[q,5]-0.36 : out[16]+=1   # 못 봤다
                    if out[17]==0: out[17]=t
                    break
        # ---- 쏘기
        fire=dt*P[7]
        if roll>=0 and P[10]>0: fire=0.0
        if stormt>0:
            fire*=2; stormt-=dt
            if stormt<=0: hp-=R[46]*P[7]; charge=0.0; broke+=1; out[18]+=1
        else:
            charge+=dt*P[7]/R[42]
            if charge>=1: stormt=R[45]
        tgt=-1; bestt=1e9
        for q in range(free_from,n):
            if int(HZ[q,0])==1 and HZ[q,11]>0 and HZ[q,4]+0.3<t<HZ[q,5]:
                d=(HZ[q,1]-x)**2+(HZ[q,2]-z)**2 if R[58]==0 else HZ[q,5]
                if d<bestt: bestt=d; tgt=q
        if tgt>=0:
            HZ[tgt,10]-=fire
            if HZ[tgt,10]<=0: HZ[tgt,11]=0; broke+=1; out[19]+=1; charge+=R[43] if stormt<0 else 0.0
        else:
            w=-1
            for q in range(free_from,n):
                if int(HZ[q,0]) in (2,4) and HZ[q,4]<t<HZ[q,6]: w=2
                if int(HZ[q,0])==3 and HZ[q,4]<t<HZ[q,6] and w<0: w=3
            if w==2 and arm>0 and stag<=0:
                o_=int(armhp/R[36]*3-1e-9); armhp-=fire; hp-=fire*0.5
                if int(max(0.0,armhp)/R[36]*3-1e-9)<o_ and R[47]>0: broke+=1
                if armhp<=0:
                    arm-=1; armhp=R[36]; stag=R[38]; broke+=1; out[20]+=1; lastw=t
                    for q in range(free_from,n):
                        if int(HZ[q,0]) in (2,4) and HZ[q,11]>0: HZ[q,11]=0; HZ[q,13]=t
            elif w==3 and chim>0 and stag<=0:
                o_=int(chhp/R[37]*3-1e-9); chhp-=fire; hp-=fire*0.5
                if int(max(0.0,chhp)/R[37]*3-1e-9)<o_ and R[47]>0: broke+=1
                if chhp<=0: chim-=1; chhp=R[37]; stag=R[38]; broke+=1; out[20]+=1
            else: hp-=fire*(R[51] if stag>0 else 1.0)
        if stag>0 and broke>0:
            # 주저앉는 순간: 예약된 것과 아직 닿지 않은 공격을 모두 지운다(떠 있던 바위도 깨진다)
            if stag>=R[38]-1e-9:
                pn=0
                for q in range(free_from,n):
                    if HZ[q,5]>t and HZ[q,11]>0: HZ[q,11]=0; HZ[q,13]=t
        for q in range(free_from,n):
            if int(HZ[q,0])==0 and HZ[q,11]>0 and t>HZ[q,6]: HZ[q,11]=0; crash+=1
        while hp<=nextpl and R[47]>0: nextpl-=platehp; broke+=1; out[21]+=1
        f=hp/R[3]
        if phase==1 and f<R[40] or phase==2 and f<R[41]:
            phase+=1; broke+=1; nxt=max(nxt,t+1.8); pn=0
            for q in range(free_from,n): 
                if HZ[q,5]>t and HZ[q,11]>0: HZ[q,11]=0; HZ[q,13]=t
            if R[48]>0: arm=max(arm,1.0) if R[48]==1 else 2.0; chim=1.0
            out[21+phase]=t
        if broke>0:
            maxb=max(maxb,t-lastb); out[25]+=t-lastb; lastb=t; nb_+=1
        if broke>0 or crash>0:
            maxall=max(maxall,t-lastall); lastall=t; out[26]+=1
        while free_from<n and HZ[free_from,6]+0.05<t: free_from+=1
        if n>=370:
            # 기록으로 옮기고 당긴다
            m=n-free_from; HZ[:m]=HZ[free_from:n].copy(); HZ[m:]=0; n=m; free_from=0
        ti=int(round(t/dt))
        if ti%5==0 and ti//5<len(POS): POS[ti//5]=(x,z,max(0.0,cd))
        t+=dt
        if hp<=0 or (lives<=0 and cheat in (0,3)): break
    L=min(len(LOG),n); LOG[:L]=HZ[:L]; 
    out[0]=1.0 if hp<=0 else 0.0; out[1]=t; out[2]=max(0.0,hp/R[3]); out[3]=R[4]-lives; out[4]=nb_; out[5]=maxb; out[6]=maxall; out[7]=idx; out[8]=n; out[9]=phase
    return out
def rules(**kw):
    R=np.zeros(NK)
    base=dict(W=60,D=40,circle=0,hp=60,lives=3,iv=1.5,roll_d=14,roll_t=.45,roll_i=.35,roll_c=1.2,
      w_tr=1.2,w_bo=1.4,w_bar=1.0,w_st=.9,gap1=2.8,gap2=2.3,gap3=1.9,tr1=1,tr2=2,tr3=3,bo1=3,bo2=4,bo3=5,st1=2,st2=3,st3=3,
      r_bo=6,r_st=7,lane=12,hw=4.5,v_tr=120,len_tr=24,v_bar=50,bar_hw=2,reach=26,hp_bo=.35,hp_arm=2.0,hp_ch=2.0,stag=3,intro=1.35,
      ph2=.65,ph3=.3,charge_s=20,ch_bo=.1,ch_slip=.25,storm=5,finale=3,plates=30,regrow=2,pair2=.25,pair3=.4,stag_mul=2,sep=.6,half_r=30,slip_w=.25,maxw=300,st_gap=.6,adj=2,aim=1,ownlast=1,solo=1,intro_n=1,practice=0,waves=9)
    base.update(kw)
    for k,v in base.items(): R[K[k]]=v
    return R
DRAFT=dict(circle=1,W=90,hp=75,lane=18,hw=8,w_tr=1.0,w_bo=1.2,w_bar=.9,w_st=1.0,gap1=2.5,gap2=2.2,gap3=1.9,tr1=1,tr2=2,tr3=2,bo1=3,bo2=4,bo3=5,st1=1,st2=1,st3=1,
   hp_bo=.5,hp_arm=3,hp_ch=3,intro=1,ph2=.6,ph3=.25,plates=0,regrow=0,aim=0,ownlast=0,solo=0,pair2=.2,pair3=.3)
def human(kind,**kw):
    b={'빠른':dict(rt=.27,rs=.15,m=.02,m0=.30,mk=10,pos=.5,jit=.05,acc=.88),
       '보통':dict(rt=.40,rs=.2,m=.05,m0=.40,mk=16,pos=.8,jit=.08,acc=.85),
       '느린':dict(rt=.55,rs=.25,m=.09,m0=.50,mk=24,pos=1.1,jit=.11,acc=.80),
       '완벽.5':dict(rt=.5,rs=0,m=0,m0=0,mk=.01,pos=0,jit=0,acc=.85),
       '완벽.35':dict(rt=.35,rs=0,m=0,m0=0,mk=.01,pos=0,jit=0,acc=.85)}[kind].copy()
    b.update(kw); P=np.zeros(NH); P[H['mk']]=1
    for k,v in b.items(): P[H[k]]=v
    return P
_L=np.zeros((400,14)); _P=np.zeros((4000,3))
def career(R,P,seed,n=12,assist=0,cheat=0):
    seen=np.zeros(4); o=[]; lost=0
    for a in range(n):
        Q=R.copy(); Q[K['lives']]+=min(3,max(0,lost-assist+1)) if assist else 0
        r=fight(seed*1000+a,Q,P,seen,cheat,_L,_P); o.append(r); lost+=r[0]==0
    return np.array(o)
