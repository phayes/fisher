import sys; sys.path.insert(0, sys.argv[1])
import gnoise
exec(open(sys.argv[1]+'/g12.py').read().split('f=lambda')[0])  # 12-edge 3D table
def wrapped(fn, period):
    def g(*args):
        *c, s = args
        return fn(*[c[k] % period[k] for k in range(len(c))], s)   # Python % is Euclidean for positive period
    return g
def n2p(cell,f,s,period):
    o=gnoise.g2; gnoise.g2=wrapped(o,period)
    try: return gnoise.n2(cell,f,s)
    finally: gnoise.g2=o
def n3p(cell,f,s,period):
    o=gnoise.g3; gnoise.g3=wrapped(o,period)
    try: return gnoise.n3(cell,f,s)
    finally: gnoise.g3=o
G=lambda x:'%.9g'%x
for c,f,s,per in [((-4,-1),(0.75,0.125),1234,(5,3)),((4,2),(0.3125,0.6875),7,(5,3))]:
    v,g,_=n2p(c,f,s,per); print('2d',c,f,s,per,G(v),*map(G,g))
for c,f,s,per in [((2,-3,5),(0.25,0.625,0.875),9,(3,4,6)),((-7,0,2000000000),(0.5,0.125,0.375),42,(7,1,9))]:
    v,g=n3p(c,f,s,per); print('3d',c,f,s,per,G(v),*map(G,g))
