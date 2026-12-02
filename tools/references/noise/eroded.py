import sys, random; sys.path.insert(0, sys.argv[1])
from fbm import oseed, ooff, norm
from gnoise import n2
def eroded(cell,frac,seed,count,gain,e):
    c,f=list(cell),list(frac); s=0; G=[0,0]; a=1; tot=0; S=[0,0]; B=[0,0,0]
    for i in range(min(count,24)):
        if i>0: c=[2*x for x in c]; f=[2*x for x in f]; c,f=norm(c,f)
        o=ooff(seed,i); qc,qf=norm(c,[f[0]+o[0],f[1]+o[1]])
        v,g,h=n2(qc,qf,oseed(seed,i)); fr=2**i
        S=[S[k]+a*g[k] for k in range(2)]
        B=[B[k]+a*fr*h[k] for k in range(3)]
        d=1+e*(S[0]**2+S[1]**2)
        BS=[B[0]*S[0]+B[1]*S[1], B[1]*S[0]+B[2]*S[1]]
        s+=a*v/d
        G=[G[k]+a*(fr*g[k]/d - 2*v*e*BS[k]/d**2) for k in range(2)]
        tot+=a; a*=gain
    return s/tot,[x/tot for x in G]
if __name__=='__main__':
    Gf=lambda x:'%.9g'%x
    for c,f,s,e in [((3,5),(0.3125,0.6875),7,2.0),((-4,-1),(0.75,0.125),1234,0.5),((-5,8),(0.1875,0.5625),17,4.0)]:
        v,g=eroded(c,f,s,4,0.5,e); print(c,f,s,e,Gf(v),*map(Gf,g))
    # FD check of the reference's own gradient, and 3rd-derivative bound
    random.seed(4); h=1e-6; err=0; m=0; e3=2e-4
    for _ in range(1500):
        c=(random.randint(-9,9),random.randint(-9,9)); f=[random.uniform(.05,.95) for _ in range(2)]
        v,g=eroded(c,f,3,4,0.5,4.0)
        for k in range(2):
            fp=list(f); fm=list(f); fp[k]+=h; fm[k]-=h
            err=max(err,abs((eroded(c,fp,3,4,0.5,4.0)[0]-eroded(c,fm,3,4,0.5,4.0)[0])/(2*h)-g[k]))
            vals=[]
            for j in (-2,-1,1,2):
                ff=list(f); ff[k]+=j*e3; vals.append(eroded(c,ff,3,4,0.5,4.0)[0])
            m=max(m,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e3**3)))
    print('ref fd err',err,'3rd',m)
    # how much does the B term matter at the test points
    for c,f,s,e in [((3,5),(0.3125,0.6875),7,2.0),((-5,8),(0.1875,0.5625),17,4.0)]:
        print('no-B grad', eroded.__name__)
