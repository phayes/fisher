# Fisher simplex reference: webgl-noise geometry, hash_cell gradients, r^2 = 0.5.
import sys, math, random; sys.path.insert(0, sys.argv[1])
from gnoise import pcg3d, pcg4d, M
EDGES=[(1,1,0),(-1,1,0),(1,-1,0),(-1,-1,0),(1,0,1),(-1,0,1),(1,0,-1),(-1,0,-1),(0,1,1),(0,-1,1),(0,1,-1),(0,-1,-1)]
def g2(c,s):
    k=pcg3d((c[0]&M,c[1]&M,s))[0]>>28; a=k*math.pi/8; return (math.cos(a),math.sin(a))
def g3(c,s):
    k=pcg4d((c[0]&M,c[1]&M,c[2]&M,s))[0]%12; return tuple(x/math.sqrt(2) for x in EDGES[k])
F2=(math.sqrt(3)-1)/2; G2=(3-math.sqrt(3))/6
R2=0.5
def corners2(v):
    s=(v[0]+v[1])*F2; b=[math.floor(v[0]+s),math.floor(v[1]+s)]
    t=(b[0]+b[1])*G2; x0=[v[0]-b[0]+t,v[1]-b[1]+t]
    i1=(1,0) if x0[0]>x0[1] else (0,1)
    offs=[(0,0),i1,(1,1)]
    ds=[[x0[k]-o[k]+(o[0]+o[1])*G2 for k in range(2)] for o in offs]
    return b,offs,ds
def corners3(v):
    s=(v[0]+v[1]+v[2])/3; b=[math.floor(c+s) for c in v]
    t=(b[0]+b[1]+b[2])/6; x0=[v[k]-b[k]+t for k in range(3)]
    g=[1 if x0[0]>=x0[1] else 0, 1 if x0[1]>=x0[2] else 0, 1 if x0[2]>x0[0] else 0]
    l=[1-x for x in g]; lzx=[l[2],l[0],l[1]]
    i1=[min(g[k],lzx[k]) for k in range(3)]; i2=[max(g[k],lzx[k]) for k in range(3)]
    offs=[(0,0,0),tuple(i1),tuple(i2),(1,1,1)]
    ds=[[x0[k]-o[k]+sum(o)/6 for k in range(3)] for o in offs]
    return b,offs,ds
def raw(v,seed,r2=R2):
    n=len(v); b,offs,ds=(corners2 if n==2 else corners3)(v)
    val=0; grad=[0]*n
    for o,d in zip(offs,ds):
        t=max(r2-sum(x*x for x in d),0)
        g=(g2 if n==2 else g3)([b[k]+o[k] for k in range(n)],seed)
        gd=sum(g[k]*d[k] for k in range(n))
        val+=t**4*gd
        for k in range(n): grad[k]+=t**4*g[k]-8*t**3*gd*d[k]
    return val,grad
def bound(v):
    n=len(v); _,_,ds=(corners2 if n==2 else corners3)(v)
    return sum(max(R2-sum(x*x for x in d),0)**4*math.sqrt(sum(x*x for x in d)) for d in ds)
if __name__=='__main__':
    random.seed(1)
    for n in (2,3):
        best=0; arg=None
        for _ in range(200000):
            v=[random.uniform(0,1) for _ in range(n)]
            b=bound(v)
            if b>best: best,arg=b,v
        # refine by local search
        step=0.01
        while step>1e-9:
            improved=False
            for k in range(n):
                for sgn in (1,-1):
                    w=list(arg); w[k]+=sgn*step; b=bound(w)
                    if b>best: best,arg,improved=b,w,True
            if not improved: step/=2
        print(n,'S_max',repr(best),'scale',1/best,'at',arg)
        actual=max(abs(raw([random.uniform(-40,40) for _ in range(n)],random.randint(0,99))[0]) for _ in range(100000))
        print(n,'sampled max |raw|*scale',actual/best)
