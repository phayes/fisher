import sys, math, random, itertools; sys.path.insert(0, sys.argv[1])
from gnoise import pcg4d, M
F4=(math.sqrt(5)-1)/4; G4=(5-math.sqrt(5))/20; SCALE=108.5
def hash_cell4(c,s):
    key=pcg4d((s,s,s,s))
    return pcg4d(tuple((c[k]&M)^key[k] for k in range(4)))
# 32 tesseract edge directions, written out in index order: the zero axis is
# k >> 3 (x, y, z, w), and bits 0, 1, 2 of k negate the remaining components in order.
G=[]
for k in range(32):
    zero=k>>3; v=[]; bit=0
    for a in range(4):
        if a==zero: v.append(0)
        else: v.append(-1 if (k>>bit)&1 else 1); bit+=1
    G.append(tuple(x/math.sqrt(3) for x in v))
def noise(v,s):
    sk=sum(v)*F4; b=[math.floor(c+sk) for c in v]
    t=sum(b)*G4; x0=[v[k]-b[k]+t for k in range(4)]
    rank=[0]*4
    for i in range(4):
        for j in range(i+1,4):
            if x0[i]>=x0[j]: rank[i]+=1
            else: rank[j]+=1
    offs=[(0,0,0,0)]+[tuple(1 if rank[k]>=3-m else 0 for k in range(4)) for m in range(3)]+[(1,1,1,1)]
    val=0; grad=[0]*4
    for o in offs:
        d=[x0[k]-o[k]+sum(o)*G4 for k in range(4)]
        tt=max(0.5-sum(c*c for c in d),0)
        g=G[hash_cell4([b[k]+o[k] for k in range(4)],s)[0]&31]
        gd=sum(g[k]*d[k] for k in range(4))
        val+=tt**4*gd
        for k in range(4): grad[k]+=tt**4*g[k]-8*tt**3*gd*d[k]
    return SCALE*val,[SCALE*x for x in grad]
if __name__=='__main__':
    Gf=lambda x:'%.9g'%x
    for c,s in [((-3,5),7),((2**31-1,-2**31),0xdeadbeef)]:
        cc=(c[0],c[1],-7,11); print('hash4',cc,s,[str(x)+'u' for x in hash_cell4(cc,s)])
    for v,s in [((0.3,0.7,1.1,-0.4),9),((-12.25,5.6875,3.375,0.5),42),((-1.25,2.375,0.5,7.75),0xdeadbeef)]:
        a=noise(v,s); print('s4',v,s,Gf(a[0]),*map(Gf,a[1]))
    random.seed(3); m=0; m3=0; e=1e-3
    for _ in range(60000): m=max(m,abs(noise([random.uniform(-40,40) for _ in range(4)],random.randint(0,99))[0]))
    for _ in range(2000):
        v=[random.uniform(-9,9) for _ in range(4)]
        for i in range(4):
            vals=[]
            for k in (-2,-1,1,2):
                w=list(v); w[i]+=k*e; vals.append(noise(w,3)[0])
            m3=max(m3,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e**3)))
    print('sampled max',m,'3rd',m3)
    # face continuity: a point on a rank-tie face, both sides
    e=1e-7
    for p in [(0.4,0.4,0.1,-0.2),(-3.6,-3.6,-1.9,0.8)]:
        a=noise((p[0]+e,p[1]-e,p[2],p[3]),11); b=noise((p[0]-e,p[1]+e,p[2],p[3]),11)
        print('face',p,Gf(a[0]),Gf(b[0]),[Gf(x-y) for x,y in zip(a[1],b[1])])
