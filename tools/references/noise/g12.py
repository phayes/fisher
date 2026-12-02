import sys, math; sys.path.insert(0, sys.argv[1])
import gnoise
from gnoise import pcg4d, M
# 12 cube edges, written out as a table in index order.
EDGES=[(1,1,0),(-1,1,0),(1,-1,0),(-1,-1,0),(1,0,1),(-1,0,1),(1,0,-1),(-1,0,-1),(0,1,1),(0,-1,1),(0,1,-1),(0,-1,-1)]
def g3(cx,cy,cz,seed):
    k=pcg4d((cx&M,cy&M,cz&M,seed))[0]%12
    return tuple(c/math.sqrt(2) for c in EDGES[k])
gnoise.g3=g3
f=lambda x:'%.9g'%x
for c,fr,s in [((2,-3,5),(0.25,0.625,0.875),9),((-7,0,2000000000),(0.5,0.125,0.375),42)]:
    v,g=gnoise.n3(c,fr,s); print('3d',c,fr,s,'val',f(v),'grad',*map(f,g))
