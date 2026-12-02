import sys, math, random; sys.path.insert(0, sys.argv[1])
from gnoise import pcg3d, M, n2
SEED_SALT=0x7e44a1d5; OFFSET_SALT=0x0ff5e7
unit=lambda h:(h>>8)/2**24
def oseed(seed,i): return pcg3d((seed,i,SEED_SALT))[0]
def ooff(seed,i):
    h=pcg3d((seed,i,OFFSET_SALT)); return (unit(h[0]),unit(h[1]))
def norm(cell,frac):
    c=list(cell); f=list(frac)
    for k in range(2):
        w=math.floor(f[k]); c[k]+=w; f[k]-=w
    return c,f
def fbm_split(cell,frac,seed,octaves,gain):
    c,f=list(cell),list(frac); s=0; g=[0,0]; a=1; tot=0
    for i in range(min(octaves,24)):
        if i>0: c=[2*x for x in c]; f=[2*x for x in f]; c,f=norm(c,f)
        o=ooff(seed,i); qc,qf=norm(c,[f[0]+o[0],f[1]+o[1]])
        v,gr,_=n2(qc,qf,oseed(seed,i))
        s+=a*v; g=[g[k]+a*2**i*gr[k] for k in range(2)]; tot+=a; a*=gain
    return s/tot,[x/tot for x in g]
def fbm_f32(p,seed,octaves,lac,gain,R):  # R columns: R=((c00,c01),(c10,c11)) as columns
    Mx=[[1,0],[0,1]]  # row-major math matrix
    Rm=[[R[0][0],R[1][0]],[R[0][1],R[1][1]]]  # convert column list to row-major
    s=0; g=[0,0]; a=1; tot=0
    for i in range(min(octaves,24)):
        q=[Mx[r][0]*p[0]+Mx[r][1]*p[1] for r in range(2)]
        o=ooff(seed,i); q=[q[0]+o[0],q[1]+o[1]]
        cell=[math.floor(x) for x in q]; frac=[q[k]-cell[k] for k in range(2)]
        v,gr,_=n2(cell,frac,oseed(seed,i))
        s+=a*v
        # gradient: M^T gr
        g=[g[k]+a*(Mx[0][k]*gr[0]+Mx[1][k]*gr[1]) for k in range(2)]
        tot+=a; a*=gain
        Mx=[[lac*sum(Rm[r][t]*Mx[t][cc] for t in range(2)) for cc in range(2)] for r in range(2)]
    return s/tot,[x/tot for x in g]
if __name__=='__main__':
    G=lambda x:'%.9g'%x
    print('seed',oseed(7,0),oseed(7,3),oseed(0xdeadbeef,11),'off',[G(x) for x in ooff(7,0)],[G(x) for x in ooff(7,3)])
    for cell,fr,s,n,gn in [((3,5),(0.3125,0.6875),7,4,0.5),((-4,-1),(0.75,0.125),1234,6,0.6),((2**23-1,-2**23),(0.5,0.25),99,8,0.5)]:
        v,g=fbm_split(cell,fr,s,n,gn); print('split',cell,fr,s,n,gn,G(v),G(g[0]),G(g[1]))
    R=((0.8,0.6),(-0.6,0.8))  # columns: rotate by atan2(0.6,0.8)
    for p,s,n,lac,gn in [((3.3125,5.6875),7,4,2.03,0.5),((-3.25,-0.875),1234,5,1.87,0.55)]:
        v,g=fbm_f32(p,s,n,lac,gn,R); print('f32',p,s,n,lac,gn,G(v),G(g[0]),G(g[1]))
    # transposed rotation, to confirm the test can tell
    v,g=fbm_f32((3.3125,5.6875),7,4,2.03,0.5,((0.8,-0.6),(0.6,0.8))); print('f32 transposed',G(v),G(g[0]),G(g[1]))
    # third-derivative bound for 4- and 6-octave split fbm, sampled
    random.seed(2); e=2e-4
    for n,gn in ((4,0.5),(6,0.6)):
        m=0
        for _ in range(1500):
            c=(random.randint(-9,9),random.randint(-9,9)); f=[random.uniform(.05,.95) for _ in range(2)]
            for k in range(2):
                vals=[]
                for j in (-2,-1,1,2):
                    ff=list(f); ff[k]+=j*e; vals.append(fbm_split(c,ff,3,n,gn)[0])
                m=max(m,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e**3)))
        print('fbm 3rd',n,gn,m)
