import numpy as np
exec(open('grid.py').read().split('# quadratic')[0])
r=np.geomspace(1e-6,1e-3,40); th=np.linspace(0,2*np.pi,360,endpoint=False)
R,T=np.meshgrid(r,th); R=R.ravel(); T=T.ravel()
for X,Y in [(R*np.cos(T),R*np.sin(T)),(1+R*np.cos(T),R*np.sin(T))]:
    def spd(t):
        dx=2*((1-t)*X+t*(1-X)); dy=2*((1-t)*Y+t*(-Y)); return np.hypot(dx,dy)
    L=ref_len(spd,400); gl=sum(wi*spd(xi) for xi,wi in zip(x8,w8)); est=(2+np.hypot(X,Y)+np.hypot(1-X,Y))/3
    print("short legs est %.3e gl %.3e"%(np.max(np.abs(est-L)/L), np.max(np.abs(gl-L)/L)))
