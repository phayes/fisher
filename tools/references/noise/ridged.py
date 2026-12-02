import sys, math, random; sys.path.insert(0, sys.argv[1])
from fbm import oseed, ooff, norm
from gnoise import n2
R2=math.sqrt(2)
def octaves(cell,frac,seed,count):
    c,f=list(cell),list(frac); out=[]
    for i in range(min(count,24)):
        if i>0: c=[2*x for x in c]; f=[2*x for x in f]; c,f=norm(c,f)
        o=ooff(seed,i); qc,qf=norm(c,[f[0]+o[0],f[1]+o[1]])
        v,g,_=n2(qc,qf,oseed(seed,i)); out.append((v,[2**i*x for x in g]))
    return out
sgn=lambda x:(x>0)-(x<0)
def ridged(cell,frac,seed,count,gain,fb):
    s=0; G=[0,0]; a=1; tot=0; w=1; dw=[0,0]
    for v,g in octaves(cell,frac,seed,count):
        crest=1-R2*abs(v)
        if crest>0: r=crest*crest; dr=[2*crest*(-R2*sgn(v))*x for x in g]
        else: r=0; dr=[0,0]
        s+=a*r*w; G=[G[k]+a*(dr[k]*w+r*dw[k]) for k in range(2)]; tot+=a
        w=(1-fb)+fb*r; dw=[fb*x for x in dr]; a*=gain
    return s/tot,[x/tot for x in G]
def turb(cell,frac,seed,count,gain):
    s=0; G=[0,0]; a=1; tot=0
    for v,g in octaves(cell,frac,seed,count):
        s+=a*abs(v); G=[G[k]+a*sgn(v)*g[k] for k in range(2)]; tot+=a; a*=gain
    return s/tot,[x/tot for x in G]
if __name__=='__main__':
    G=lambda x:'%.9g'%x
    pts=[((3,5),(0.3125,0.6875),7),((-4,-1),(0.75,0.125),1234),((100,-7),(0.5625,0.4375),21),((-2,9),(0.1875,0.8125),5),((0,0),(0.625,0.375),33)]
    for c,f,s in pts:
        oc=octaves(c,f,s,4); m=min(abs(v) for v,_ in oc)
        r=ridged(c,f,s,4,0.5,0.45); t=turb(c,f,s,4,0.5)
        print(c,f,s,'min|n|',round(m,3),'ridged',G(r[0]),*map(G,r[1]),'turb',G(t[0]),*map(G,t[1]))
    random.seed(3); e=2e-4
    for name,fn in (('ridged',lambda c,f:ridged(c,f,3,4,0.5,0.45)),('turb',lambda c,f:turb(c,f,3,4,0.5))):
        m=0
        for _ in range(1500):
            c=(random.randint(-9,9),random.randint(-9,9)); f=[random.uniform(.05,.95) for _ in range(2)]
            if min(abs(v) for v,_ in octaves(c,f,3,4))<0.1: continue
            for k in range(2):
                vals=[]
                for j in (-2,-1,1,2):
                    ff=list(f); ff[k]+=j*e; vals.append(fn(c,ff)[0])
                m=max(m,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e**3)))
        print(name,'3rd',m)
