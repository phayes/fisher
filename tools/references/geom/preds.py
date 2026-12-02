def sgn(v): return (v>0)-(v<0)
def o2(a,b,c): return sgn((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))
def ic(a,b,c,d):
    ax,ay=a[0]-d[0],a[1]-d[1]; bx,by=b[0]-d[0],b[1]-d[1]; cx,cy=c[0]-d[0],c[1]-d[1]
    v=(ax*ax+ay*ay)*(bx*cy-cx*by)+(bx*bx+by*by)*(cx*ay-ax*cy)+(cx*cx+cy*cy)*(ax*by-bx*ay)
    return sgn(v), v.bit_length()
def o3(a,b,c,d):
    u=[b[i]-a[i] for i in range(3)];v=[c[i]-a[i] for i in range(3)];w=[d[i]-a[i] for i in range(3)]
    n=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
    return sgn(sum(n[i]*w[i] for i in range(3)))
x0=-1073741824; L=2**31-1
def add(p,q): return tuple(p[i]+q[i] for i in range(len(p)))
a=(x0,x0)
print("o2 big", o2(a,add(a,(L,L-1)),add(a,(L-1,L-2))), o2(a,add(a,(L-1,L-2)),add(a,(L,L-1))), o2(a,add(a,(L,L)),add(a,(L-1,L-1))))
for p in [(x0,x0),add(a,(L,0)),add(a,(L,L)),add(a,(0,L))]: assert max(p)<=2**31-1
r=[(x0+1,x0+1),(x0+L-1,x0+1),(x0+L-1,x0+L-1)]
print("ic rect", ic(*r,(x0+1,x0+L-1)), ic(*r,(x0,x0+L-1)), ic(*r,(x0+2,x0+L-1)))
print("ic max", ic((x0,x0),(x0,x0+L),(x0+L//2,x0+L//2),(x0+L,x0)), ic((x0,x0),(x0+L//2,x0+L//2),(x0,x0+L),(x0+L,x0)))
print("ic diamond", [ic((1,0),(0,1),(-1,0),d)[0] for d in [(0,0),(0,-1),(2,0)]])
print("ic collinear", ic((0,0),(1,1),(3,3),(7,7)), ic((0,0),(0,0),(3,1),(7,2)), ic((0,0),(1,0),(2,0),(0,1)))
A=(x0,x0,x0)
u=(L,L-1,L-2);v=(L-1,L-2,L-3)
for w in [(L,L-1,L-3),(L,L-1,L-2),(L,L-1,L-1)]: print("o3 big",w,o3(A,add(A,u),add(A,v),add(A,w)))
print("o3 max",o3(A,add(A,(L,0,0)),add(A,(0,L,0)),add(A,(0,0,L))),o3(A,add(A,(0,L,0)),add(A,(L,0,0)),add(A,(0,0,L))))
print("o3 unit",o3((0,0,0),(1,0,0),(0,1,0),(0,0,1)),o3((0,0,0),(1,0,0),(0,1,0),(0,0,-1)),o3((0,0,0),(1,0,0),(0,1,0),(1,1,0)))
