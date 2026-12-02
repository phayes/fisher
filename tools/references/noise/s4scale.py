import sys, math, random; sys.path.insert(0, sys.argv[1])
exec(open(sys.argv[1]+'/s4geom.py').read().split('random.seed(1)')[0])
def bound(v):
    b,offs,x0=corners(v)
    tot=0
    for o in offs:
        r2=unskew_dist2(x0,o); t=max(0.5-r2,0); tot+=t**4*math.sqrt(r2)
    return tot
random.seed(2); best=0; arg=None
for _ in range(300000):
    v=[random.uniform(0,1) for _ in range(4)]; b=bound(v)
    if b>best: best,arg=b,v
step=0.01
while step>1e-10:
    imp=False
    for k in range(4):
        for sg in (1,-1):
            w=list(arg); w[k]+=sg*step; b=bound(w)
            if b>best: best,arg,imp=b,w,True
    if not imp: step/=2
print('S_max',repr(best),'scale',1/best)
