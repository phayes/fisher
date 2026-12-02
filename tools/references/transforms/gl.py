import math, random
import numpy as np
def glrule(n):
    x,w=np.polynomial.legendre.leggauss(n); return [(0.5*(xi+1),0.5*wi) for xi,wi in zip(x,w)]
def speed_q(P,t):
    p0,p1,p2=P; d=2*(1-t)*(p1-p0)+2*t*(p2-p1); return np.linalg.norm(d)
def speed_c(P,t):
    p0,p1,p2,p3=P; u=1-t; d=3*(u*u*(p1-p0)+2*u*t*(p2-p1)+t*t*(p3-p2)); return np.linalg.norm(d)
def exact(f,P,n=4000):
    h=1/n; s=f(P,0)+f(P,1)
    for i in range(1,n): s+=(4 if i%2 else 2)*f(P,i*h)
    return s*h/3
def turn(P):
    # max turning angle between successive control-polygon legs
    m=0
    for i in range(len(P)-2):
        a=P[i+1]-P[i]; b=P[i+2]-P[i+1]
        na,nb=np.linalg.norm(a),np.linalg.norm(b)
        if na==0 or nb==0: return 180
        m=max(m, math.degrees(math.acos(np.clip(a@b/(na*nb),-1,1))))
    return m
random.seed(2)
for name,f,k in [("quad",speed_q,3),("cubic",speed_c,4)]:
  for n in [5,8]:
    rule=glrule(n); res={}
    for _ in range(3000):
        P=[np.array([random.uniform(-2,2),random.uniform(-2,2)]) for _ in range(k)]
        tt=turn(P); e=exact(f,P,400); g=sum(w*f(P,x) for x,w in rule)
        r=abs(g-e)/e
        for lim in [30,60,90,120,180]:
            if tt<=lim: res[lim]=max(res.get(lim,0),r)
    print(name,n,{k:f"{v:.2e}" for k,v in sorted(res.items())})
