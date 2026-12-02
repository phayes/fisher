import sys, random, itertools
sys.path.insert(0, sys.argv[1])
from gnoise import pcg3d, pcg4d, fade, dfade, M
def su(h):  # hash_to_signed_unit: top 24 bits as signed, times 2^-23
    k=h>>8
    if k>=1<<23: k-=1<<24
    return k/2**23
def c2(x,y,s): return su(pcg3d((x&M,y&M,s))[0])
def c3(x,y,z,s): return su(pcg4d((x&M,y&M,z&M,s))[0])
def v(cell,f,s):
    n=len(cell); val=0; grad=[0]*n
    for d in itertools.product((0,1),repeat=n):
        cv=(c2 if n==2 else c3)(*[cell[i]+d[i] for i in range(n)],s)
        w=[fade(f[i]) if d[i] else 1-fade(f[i]) for i in range(n)]
        dw=[dfade(f[i]) if d[i] else -dfade(f[i]) for i in range(n)]
        W=1
        for x in w: W*=x
        val+=W*cv
        for i in range(n):
            dW=dw[i]
            for j in range(n):
                if j!=i: dW*=w[j]
            grad[i]+=dW*cv
    return val,grad
if __name__=='__main__':
    g=lambda x:'%.9g'%x
    for cell,f,s in [((3,5),(0.3125,0.6875),7),((-4,-1),(0.75,0.125),1234),((2000000000,-2000000000),(0.5,0.25),0xdeadbeef),
                     ((2,-3,5),(0.25,0.625,0.875),9),((-7,0,2000000000),(0.5,0.125,0.375),42)]:
        val,gr=v(cell,f,s); print(cell,f,s,g(val),*map(g,gr))
    print('lattice', g(c2(3,5,7)), g(c3(2,-3,5,9)))
    # third derivative bound by sampling
    random.seed(5); e=1e-3; m=0
    for _ in range(3000):
        for n in (2,3):
            cell=tuple(random.randint(-9,9) for _ in range(n)); f=[random.uniform(.02,.98) for _ in range(n)]
            for i in range(n):
                vals=[]
                for k in (-2,-1,1,2):
                    ff=list(f); ff[i]+=k*e; vals.append(v(cell,ff,3)[0])
                m=max(m,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e**3)))
    print('max 3rd',m)
