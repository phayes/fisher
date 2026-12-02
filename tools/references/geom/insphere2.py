import random
def sgn(v): return (v>0)-(v<0)
def sub(p,q): return tuple(p[i]-q[i] for i in range(3))
def det3(r1,r2,r3):
    return r1[0]*(r2[1]*r3[2]-r2[2]*r3[1]) - r1[1]*(r2[0]*r3[2]-r2[2]*r3[0]) + r1[2]*(r2[0]*r3[1]-r2[1]*r3[0])
def o3(a,b,c,d): return sgn(det3(sub(b,a),sub(c,a),sub(d,a)))
def D(a,b,c,d,e):
    r=[sub(p,e) for p in (a,b,c,d)]
    l=[x*x+y*y+z*z for x,y,z in r]
    return -l[0]*det3(r[1],r[2],r[3]) + l[1]*det3(r[0],r[2],r[3]) - l[2]*det3(r[0],r[1],r[3]) + l[3]*det3(r[0],r[1],r[2])
L=2**31-1; low=-1073741824; S=L-2
def P(x,y,z): return (low+1+x, low+1+y, low+1+z)
a=P(0,0,0); b=P(S,0,0); c=P(0,S,0); d=P(0,0,S)
for e in [P(S,S,S), P(S-1,S,S), P(S+1,S,S)]:
    v=D(a,b,c,d,e); print("cube", -sgn(v), v.bit_length(), "o3", o3(a,b,c,d))
for e in [P(S,S,S), P(S-1,S,S), P(S+1,S,S)]:
    print("cube swapped", -sgn(D(a,c,b,d,e)))
vals=[0,L//2,L]
pts=[(low+x,low+y,low+z) for x in vals for y in vals for z in vals]
best=0
random.seed(2)
for _ in range(200000):
    q=random.sample(pts,5)
    v=abs(D(*q))
    if v>best: best=v; arg=q
print("max bits", best.bit_length(), "ratio to L^5", best/L**5, [tuple(x-low for x in p) for p in arg], -sgn(D(*arg)))
I=lambda *q: -sgn(D(*q))
print("small", [I((0,0,0),(4,0,0),(0,4,0),(0,0,4),e) for e in [(1,1,1),(4,4,0),(9,9,9)]], [I((0,0,0),(0,4,0),(4,0,0),(0,0,4),e) for e in [(1,1,1),(4,4,0),(9,9,9)]])
m=(low+L//2,)*3; q2=(low,low+L,low); q3=(low,low,low+L); q4=(low+L,)*3; q5=(low+L,low,low)
print("max", I(m,q2,q3,q4,q5), I(q2,m,q3,q4,q5))
print("coplanar", I((0,0,0),(4,0,0),(0,4,0),(4,4,0),(1,3,0)), I((0,0,0),(4,0,0),(0,4,0),(1,1,0),(1,1,5)), "coincident", I((0,0,0),(0,0,0),(0,4,0),(0,0,4),(1,2,3)))
