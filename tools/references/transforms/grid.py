import numpy as np
x8,w8=np.polynomial.legendre.leggauss(8); x8=0.5*(x8+1); w8=0.5*w8
xr,wr=np.polynomial.legendre.leggauss(16)
def ref_len(D, panels=400):
    # D: function t-> speed array over batch; composite GL16
    tot=0
    for k in range(panels):
        a=k/panels; b=(k+1)/panels
        ts=a+(b-a)*0.5*(xr+1)
        tot=tot+sum(0.5*(b-a)*wi*D(ti) for ti,wi in zip(ts,wr))
    return tot
# quadratic p0=(0,0), p2=(1,0), p1 grid
g=np.linspace(-4,5,500); h=np.linspace(-4,4,500)
X,Y=np.meshgrid(g,h); X=X.ravel(); Y=Y.ravel()
# add points near endpoints (short legs)
r=np.concatenate([np.geomspace(1e-3,0.3,60)]); th=np.linspace(0,2*np.pi,240,endpoint=False)
R,T=np.meshgrid(r,th); R=R.ravel(); T=T.ravel()
X=np.concatenate([X,R*np.cos(T),1+R*np.cos(T)]); Y=np.concatenate([Y,R*np.sin(T),R*np.sin(T)])
def spd(t):
    dx=2*((1-t)*X+t*(1-X)); dy=2*((1-t)*Y+t*(-Y)); return np.hypot(dx,dy)
L=ref_len(spd,200)
gl=sum(wi*spd(xi) for xi,wi in zip(x8,w8))
est=(2*1+np.hypot(X,Y)+np.hypot(1-X,Y))/3
a=np.stack([X,Y]); b=np.stack([1-X,-Y]); na=np.hypot(*a); nb=np.hypot(*b)
ang=np.degrees(np.arccos(np.clip((a*b).sum(0)/(na*nb),-1,1)))
for lim in [30,45,60,90,120,150,180]:
    m=ang<=lim
    print(lim, "est %.3e"%np.max(np.abs(est[m]-L[m])/L[m]), "gl8 %.3e"%np.max(np.abs(gl[m]-L[m])/L[m]))
