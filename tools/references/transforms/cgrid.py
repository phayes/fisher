import numpy as np
rng=np.random.default_rng(5)
x8,w8=np.polynomial.legendre.leggauss(8); x8=0.5*(x8+1); w8=0.5*w8
xr,wr=np.polynomial.legendre.leggauss(16)
N=300000
# legs with log-uniform lengths and random directions, 2D and 3D
def legs(n,dim):
    L=10**rng.uniform(-2.5,0.5,(3,n)); d=rng.normal(size=(3,dim,n)); d/=np.linalg.norm(d,axis=1,keepdims=True)
    return d*L[:,None,:]
res={}
for dim in [2,3]:
    D=legs(N,dim)  # D[i] = p_{i+1}-p_i
    def spd(t):
        u=1-t; v=3*(u*u*D[0]+2*u*t*D[1]+t*t*D[2]); return np.linalg.norm(v,axis=0)
    ref=0
    P=200
    for k in range(P):
        a=k/P;b=(k+1)/P
        for xi,wi in zip(0.5*(xr+1),wr): ref=ref+0.5*(b-a)*wi*spd(a+(b-a)*xi)
    gl=sum(wi*spd(xi) for xi,wi in zip(x8,w8))
    def ang(a,b): return np.degrees(np.arccos(np.clip((a*b).sum(0)/(np.linalg.norm(a,axis=0)*np.linalg.norm(b,axis=0)),-1,1)))
    A=np.maximum(ang(D[0],D[1]),ang(D[1],D[2]))
    e=np.abs(gl-ref)/ref
    for lim in [30,45,60,90,120,180]:
        m=A<=lim; res[lim]=max(res.get(lim,0),e[m].max())
print({k:"%.3e"%v for k,v in res.items()})
