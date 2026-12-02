import sys, math, itertools, random
sys.path.insert(0, sys.argv[1])
from gnoise import pcg3d, pcg4d, M
unit=lambda h:(h>>8)/2**24
def hc(cell,s):
    return pcg3d((cell[0]&M,cell[1]&M,s)) if len(cell)==2 else pcg4d((cell[0]&M,cell[1]&M,cell[2]&M,s))
def cellular(cell,frac,s,a,r=1):
    n=len(cell); best=[]
    for d in itertools.product(range(-r,r+1),repeat=n):
        c=tuple(cell[i]+d[i] for i in range(n)); h=hc(c,s)
        feat=[d[i]+0.5+a*(unit(h[i])-0.5) for i in range(n)]
        off=[feat[i]-frac[i] for i in range(n)]
        best.append((math.sqrt(sum(o*o for o in off)),off,c,h[n]))
    best.sort(key=lambda b:b[0])
    return best[0],best[1][0]
if __name__=='__main__':
    g=lambda x:'%.9g'%x
    for cell,frac,s,a in [((3,-2),(0.25,0.375),5,0.0),((3,-2),(0.25,0.375),5,1.0),((-1000,2000000000),(0.8125,0.0625),77,0.5),
                          ((2,-3,5),(0.25,0.625,0.875),9,1.0),((-7,0,2000000000),(0.5,0.125,0.375),42,0.4),((3,-2,1),(0.25,0.375,0.5),5,0.0)]:
        (f1,off,c,i),f2=cellular(cell,frac,s,a)
        print(cell,frac,s,a,'f1',g(f1),'f2',g(f2),'off',*map(g,off),'cell',c,'id',str(i)+'u')
    # bound check: random points with search radius 1 vs 3 at the stated jitter bounds
    random.seed(3); bad=0
    for n,a1,a2 in ((2,(3-2**.5)/(1+2**.5),40**.5-6),(3,(3-3**.5)/(1+3**.5),(220**.5-14)/4)):
        for _ in range(3000):
            cell=tuple(random.randint(-50,50) for _ in range(n)); fr=[random.random() for _ in range(n)]
            if abs(cellular(cell,fr,1,a1)[0][0]-cellular(cell,fr,1,a1,2)[0][0])>1e-12: bad+=1
            if abs(cellular(cell,fr,1,a2)[1]-cellular(cell,fr,1,a2,2)[1])>1e-12: bad+=1
    print('bound violations',bad)
    # beyond the bound, misses do happen
    miss=0
    for _ in range(3000):
        cell=(random.randint(-50,50),)*3; fr=[random.random() for _ in range(3)]
        if abs(cellular(cell,fr,1,1.0)[1]-cellular(cell,fr,1,1.0,2)[1])>1e-12: miss+=1
    print('jitter 1 3d f2 misses',miss)
