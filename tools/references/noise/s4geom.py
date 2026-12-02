import math, random, itertools
F4=(math.sqrt(5)-1)/4; G4=(5-math.sqrt(5))/20
def corners(v):
    s=sum(v)*F4; b=[math.floor(c+s) for c in v]
    t=sum(b)*G4; x0=[v[k]-b[k]+t for k in range(4)]
    rank=[0]*4
    for i in range(4):
        for j in range(i+1,4):
            if x0[i]>=x0[j]: rank[i]+=1
            else: rank[j]+=1
    offs=[(0,0,0,0)]+[tuple(1 if rank[k]>=3-m else 0 for k in range(4)) for m in range(3)]+[(1,1,1,1)]
    return b,offs,x0
def unskew_dist2(x0,o):
    d=[x0[k]-o[k]+sum(o)*G4 for k in range(4)]; return sum(c*c for c in d)
random.seed(1); worst=9
for _ in range(100000):
    v=[random.uniform(-3,3) for _ in range(4)]
    b,offs,x0=corners(v)
    for o in itertools.product(range(-1,3),repeat=4):
        if o in offs: continue
        worst=min(worst,unskew_dist2(x0,o))
print('min squared distance to a non-corner lattice point',worst)
# Exact check: for the reference simplex (rank order x>y>z>w), each excluded
# lattice point's squared distance to the simplex's closest point, by
# minimising over barycentric weights on a fine search.
import itertools
V=[(0,0,0,0),(1,0,0,0),(1,1,0,0),(1,1,1,0),(1,1,1,1)]
P=lambda o:[o[k]-sum(o)*G4 for k in range(4)]
verts=[P(o) for o in V]
best=9
for o in itertools.product(range(-1,3),repeat=4):
    if o in V: continue
    q=P(o)
    # minimise |sum w_i v_i - q|^2 over the simplex by projected-gradient descent
    w=[0.2]*5
    for _ in range(4000):
        x=[sum(w[i]*verts[i][k] for i in range(5)) for k in range(4)]
        g=[2*sum((x[k]-q[k])*verts[i][k] for k in range(4)) for i in range(5)]
        w=[max(w[i]-0.05*g[i],0) for i in range(5)]; s=sum(w); w=[c/s for c in w]
    x=[sum(w[i]*verts[i][k] for i in range(5)) for k in range(4)]
    best=min(best,sum((x[k]-q[k])**2 for k in range(4)))
print('min over the reference simplex',best)
