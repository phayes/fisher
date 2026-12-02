import itertools, random
L=2**31-1
def det(a,b,c,d):
    ax,ay=a[0]-d[0],a[1]-d[1]; bx,by=b[0]-d[0],b[1]-d[1]; cx,cy=c[0]-d[0],c[1]-d[1]
    al=ax*ax+ay*ay; bl=bx*bx+by*by; cl=cx*cx+cy*cy
    return al*(bx*cy-cx*by)+bl*(cx*ay-ax*cy)+cl*(ax*by-bx*ay)
vals=[0,L//2,L]
pts=list(itertools.product(vals,vals))
best=0;arg=None
for q in itertools.product(pts,repeat=4):
    v=abs(det(*q))
    if v>best: best,arg=v,q
print(best.bit_length(), best/2**127, arg)
