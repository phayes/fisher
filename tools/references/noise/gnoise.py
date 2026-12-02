import math, random
M=0xffffffff
def pcg3d(v):
    x,y,z=[(c*1664525+1013904223)&M for c in v]
    x=(x+y*z)&M; y=(y+z*x)&M; z=(z+x*y)&M
    x^=x>>16; y^=y>>16; z^=z>>16
    x=(x+y*z)&M; y=(y+z*x)&M; z=(z+x*y)&M
    return x,y,z
def pcg4d(v):
    x,y,z,w=[(c*1664525+1013904223)&M for c in v]
    x=(x+y*w)&M; y=(y+z*x)&M; z=(z+x*y)&M; w=(w+y*z)&M
    x^=x>>16; y^=y>>16; z^=z>>16; w^=w>>16
    x=(x+y*w)&M; y=(y+z*x)&M; z=(z+x*y)&M; w=(w+y*z)&M
    return x,y,z,w
def g2(cx,cy,seed):
    k=pcg3d((cx&M,cy&M,seed))[0]>>28
    a=k*math.pi/8
    return (math.cos(a),math.sin(a))
def g3(cx,cy,cz,seed):
    h=pcg4d((cx&M,cy&M,cz&M,seed))[0]>>28
    # Perlin improved-noise gradients
    E={0:(1,1,0),1:(-1,1,0),2:(1,-1,0),3:(-1,-1,0),4:(1,0,1),5:(-1,0,1),6:(1,0,-1),7:(-1,0,-1),
       8:(0,1,1),9:(0,-1,1),10:(0,1,-1),11:(0,-1,-1),12:(1,1,0),13:(0,-1,1),14:(-1,1,0),15:(0,-1,-1)}
    s=1/math.sqrt(2)
    return tuple(c*s for c in E[h])
fade=lambda t:t*t*t*(t*(t*6-15)+10)
dfade=lambda t:30*t*t*(t*(t-2)+1)
ddfade=lambda t:60*t*(t*(2*t-3)+1)
def n2(cell,f,seed):
    cx,cy=cell; fx,fy=f
    ga,gb,gc,gd=g2(cx,cy,seed),g2(cx+1,cy,seed),g2(cx,cy+1,seed),g2(cx+1,cy+1,seed)
    dot=lambda g,x,y:g[0]*x+g[1]*y
    va=dot(ga,fx,fy); vb=dot(gb,fx-1,fy); vc=dot(gc,fx,fy-1); vd=dot(gd,fx-1,fy-1)
    ux,uy=fade(fx),fade(fy); dux,duy=dfade(fx),dfade(fy); ddx,ddy=ddfade(fx),ddfade(fy)
    k=va-vb-vc+vd; gk=[ga[i]-gb[i]-gc[i]+gd[i] for i in range(2)]
    val=va+ux*(vb-va)+uy*(vc-va)+ux*uy*k
    gx=ga[0]+ux*(gb[0]-ga[0])+uy*(gc[0]-ga[0])+ux*uy*gk[0]+dux*(uy*k+vb-va)
    gy=ga[1]+ux*(gb[1]-ga[1])+uy*(gc[1]-ga[1])+ux*uy*gk[1]+duy*(ux*k+vc-va)
    xx=2*dux*(gb[0]-ga[0]+uy*gk[0])+ddx*(vb-va+uy*k)
    yy=2*duy*(gc[1]-ga[1]+ux*gk[1])+ddy*(vc-va+ux*k)
    xy=duy*(gc[0]-ga[0]+ux*gk[0])+dux*(gb[1]-ga[1]+uy*gk[1]+duy*k)
    return val,(gx,gy),(xx,xy,yy)
def n3(cell,f,seed):
    # direct trilinear sum, independent of the k-coefficient form
    val=0; grad=[0,0,0]
    for dz in (0,1):
      for dy in (0,1):
        for dx in (0,1):
          d=(dx,dy,dz); g=g3(cell[0]+dx,cell[1]+dy,cell[2]+dz,seed)
          r=[f[i]-d[i] for i in range(3)]
          ramp=sum(g[i]*r[i] for i in range(3))
          w=[fade(f[i]) if d[i] else 1-fade(f[i]) for i in range(3)]
          dw=[dfade(f[i]) if d[i] else -dfade(f[i]) for i in range(3)]
          W=w[0]*w[1]*w[2]; val+=W*ramp
          for i in range(3):
            dW=dw[i]*w[(i+1)%3]*w[(i+2)%3]
            grad[i]+=W*g[i]+dW*ramp
    return val,grad
if __name__=='__main__':
    # 1D claim: (1-u)t^2+u(1-t)^2 <= 1/4
    print('1D max',max((1-fade(t))*t*t+fade(t)*(1-t)**2 for t in [i/100000 for i in range(100001)]))
    # observed ranges and 3rd-derivative magnitude via fd of hessian
    random.seed(1); mx2=mx3=0; mh=0
    for _ in range(20000):
        c=(random.randint(-50,50),random.randint(-50,50)); f=(random.random(),random.random())
        v,g,h=n2(c,f,5); mx2=max(mx2,abs(v)); mh=max(mh,max(map(abs,h)))
        c3=c+(random.randint(-50,50),); f3=f+(random.random(),)
        mx3=max(mx3,abs(n3(c3,f3,5)[0]))
    print('max|n2|',mx2,'max|n3|',mx3,'max|hess|',mh)
