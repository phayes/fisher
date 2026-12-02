import math, itertools
fade=lambda t:t*t*t*(t*(t*6-15)+10); dfade=lambda t:30*t*t*(t*(t-2)+1); ddfade=lambda t:60*t*(t*(2*t-3)+1)
dirs=[(math.cos(k*math.pi/8),math.sin(k*math.pi/8)) for k in range(16)]
m=0; N=24
for ga,gb,gc,gd in itertools.product(dirs,repeat=4):
    gk=[ga[i]-gb[i]-gc[i]+gd[i] for i in range(2)]
    for i in range(N+1):
        for j in range(N+1):
            fx,fy=i/N,j/N
            va=ga[0]*fx+ga[1]*fy; vb=gb[0]*(fx-1)+gb[1]*fy; vc=gc[0]*fx+gc[1]*(fy-1); vd=gd[0]*(fx-1)+gd[1]*(fy-1)
            ux,uy=fade(fx),fade(fy); dux,duy=dfade(fx),dfade(fy); ddx,ddy=ddfade(fx),ddfade(fy); k=va-vb-vc+vd
            xx=2*dux*(gb[0]-ga[0]+uy*gk[0])+ddx*(vb-va+uy*k)
            yy=2*duy*(gc[1]-ga[1]+ux*gk[1])+ddy*(vc-va+ux*k)
            xy=duy*(gc[0]-ga[0]+ux*gk[0])+dux*(gb[1]-ga[1]+uy*gk[1]+duy*k)
            # spectral norm of symmetric [[xx,xy],[xy,yy]]
            m=max(m,abs((xx+yy)/2)+math.hypot((xx-yy)/2,xy))
print('max |H| 2D',m)
