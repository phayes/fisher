exec(open('insphere2.py').read().split("L=2**31-1")[0])
L=2**31-1; low=-1073741824
def P(x,y,z): return (low+x,low+y,low+z)
a,b,c,d=P(L,L,L),P(L,L,0),P(L,0,L),P(0,L,L)
for e in (P(0,0,0),P(1,1,1)):
    v=D(a,b,c,d,e); print(-sgn(v), v.bit_length(), "o3", o3(a,b,c,d))
r=[sub(p,P(0,0,0)) for p in (a,b,c,d)]
l=[x*x+y*y+z*z for x,y,z in r]
print("a_term/L^5", l[0]*det3(r[1],r[2],r[3])/L**5)
print("concyclic", -sgn(D((0,0,0),(4,0,0),(0,4,0),(4,4,0),(1,1,5))))
