import itertools, random
def sgn(v): return (v>0)-(v<0)
def sub(p,q): return tuple(p[i]-q[i] for i in range(3))
def det3(r1,r2,r3):
    return r1[0]*(r2[1]*r3[2]-r2[2]*r3[1]) - r1[1]*(r2[0]*r3[2]-r2[2]*r3[0]) + r1[2]*(r2[0]*r3[1]-r2[1]*r3[0])
def o3(a,b,c,d): # mine: dot(cross(b-a,c-a), d-a)
    return sgn(det3(sub(b,a),sub(c,a),sub(d,a)))
def D(a,b,c,d,e): # shewchuk-style 4x4 rows (p-e, |p-e|^2), expand along lift column
    r=[sub(p,e) for p in (a,b,c,d)]
    l=[x*x+y*y+z*z for x,y,z in r]
    return -l[0]*det3(r[1],r[2],r[3]) + l[1]*det3(r[0],r[2],r[3]) - l[2]*det3(r[0],r[1],r[3]) + l[3]*det3(r[0],r[1],r[2])
a=(0,0,0); b=(4,0,0); c=(0,4,0); d=(0,0,4)
print("orient", o3(a,b,c,d), "inside D", sgn(D(a,b,c,d,(1,1,1))), "outside D", sgn(D(a,b,c,d,(9,9,9))))
# random checks of relation: sign(D)*o3 vs inside
def inside(a,b,c,d,e):
    # circumcentre via solving; use fractions
    from fractions import Fraction as F
    import numpy  # may not exist

from fractions import Fraction as F
def centre(a,b,c,d):
    # solve 2(p_i - a).x = |p_i|^2 - |a|^2 for i=b,c,d by Cramer
    rows=[]; rhs=[]
    for p in (b,c,d):
        rows.append([2*(p[k]-a[k]) for k in range(3)]); rhs.append(sum(p[k]**2-a[k]**2 for k in range(3)))
    det=det3(*rows)
    out=[]
    for k in range(3):
        m=[r[:] for r in rows]
        for i in range(3): m[i][k]=rhs[i]
        out.append(F(det3(*m),det))
    return out
random.seed(1); bad=0
for _ in range(3000):
    pts=[tuple(random.randint(-20,20) for _ in range(3)) for _ in range(5)]
    a,b,c,d,e=pts
    o=o3(a,b,c,d)
    if o==0: continue
    cc=centre(a,b,c,d); r2=sum((cc[k]-a[k])**2 for k in range(3)); e2=sum((cc[k]-e[k])**2 for k in range(3))
    ins=sgn(r2-e2)
    if -sgn(D(a,b,c,d,e))*o != ins: bad+=1
print("mismatches", bad)
