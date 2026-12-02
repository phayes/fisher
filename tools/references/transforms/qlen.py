import math, random
def exact(p0,p1,p2,n=4000):
    # composite Simpson on |B'|
    def sp(t):
        dx=2*(1-t)*(p1[0]-p0[0])+2*t*(p2[0]-p1[0]); dy=2*(1-t)*(p1[1]-p0[1])+2*t*(p2[1]-p1[1]); return math.hypot(dx,dy)
    h=1/n; s=sp(0)+sp(1)
    for i in range(1,n): s+= (4 if i%2 else 2)*sp(i*h)
    return s*h/3
def est(p0,p1,p2):
    c=math.dist(p0,p2); l=math.dist(p0,p1)+math.dist(p1,p2); return (2*c+l)/3
random.seed(1); worst=(0,None); worst_lo=(0,None)
for _ in range(20000):
    p0=(0,0); p2=(1,0); p1=(random.uniform(-3,4),random.uniform(-3,3))
    e=exact(p0,p1,p2,600); r=(est(p0,p1,p2)-e)/e
    if r>worst[0]: worst=(r,p1)
    if r<worst_lo[0]: worst_lo=(r,p1)
print(worst, worst_lo)
# degenerate: p2==p0
print((est((0,0),(1,0),(0,0))-exact((0,0),(1,0),(0,0)))/exact((0,0),(1,0),(0,0)))
print("by turning angle")
for deg in [15,30,45,60,90,120,150,180]:
    w=0
    for _ in range(4000):
        p1=(random.uniform(-3,4),random.uniform(-3,3)); p0=(0,0); p2=(1,0)
        a=(p1[0]-p0[0],p1[1]-p0[1]); b=(p2[0]-p1[0],p2[1]-p1[1])
        la=math.hypot(*a); lb=math.hypot(*b)
        if la==0 or lb==0: continue
        ang=math.degrees(math.acos(max(-1,min(1,(a[0]*b[0]+a[1]*b[1])/(la*lb)))))
        if ang>deg: continue
        e=exact(p0,p1,p2,400); r=abs(est(p0,p1,p2)-e)/e; w=max(w,r)
    print(deg, w)
