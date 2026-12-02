import sys, math, itertools; sys.path.insert(0, sys.argv[1])
fade=lambda t:t*t*t*(t*(t*6-15)+10); dfade=lambda t:30*t*t*(t*(t-2)+1)
dirs=[(math.cos(k*math.pi/8),math.sin(k*math.pi/8)) for k in range(16)]
m=0; N=24
for ga,gb,gc,gd in itertools.product(dirs,repeat=4):
    for i in range(N+1):
        for j in range(N+1):
            fx,fy=i/N,j/N
            dot=lambda g,x,y:g[0]*x+g[1]*y
            va=dot(ga,fx,fy); vb=dot(gb,fx-1,fy); vc=dot(gc,fx,fy-1); vd=dot(gd,fx-1,fy-1)
            ux,uy=fade(fx),fade(fy); dux,duy=dfade(fx),dfade(fy); k=va-vb-vc+vd
            gx=ga[0]+ux*(gb[0]-ga[0])+uy*(gc[0]-ga[0])+ux*uy*(ga[0]-gb[0]-gc[0]+gd[0])+dux*(uy*k+vb-va)
            gy=ga[1]+ux*(gb[1]-ga[1])+uy*(gc[1]-ga[1])+ux*uy*(ga[1]-gb[1]-gc[1]+gd[1])+duy*(ux*k+vc-va)
            m=max(m,math.hypot(gx,gy))
print('max |g| 2D',m)
