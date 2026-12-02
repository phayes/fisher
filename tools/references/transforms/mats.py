from fractions import Fraction as F
import random, itertools
def minor(m,i,j): return [[m[r][c] for c in range(len(m)) if c!=j] for r in range(len(m)) if r!=i]
def det(m):
    if len(m)==1: return m[0][0]
    return sum((-1)**j*m[0][j]*det(minor(m,0,j)) for j in range(len(m)))
def cof(m): n=len(m); return [[(-1)**(i+j)*det(minor(m,i,j)) for j in range(n)] for i in range(n)]
def T(m): return [list(r) for r in zip(*m)]
random.seed(7)
def find(n, dets):
    while True:
        m=[[random.randint(-3,3) for _ in range(n)] for _ in range(n)]
        if m==T(m): continue
        if 0 in [m[i][i] for i in range(n)]: continue
        d=det(m)
        if d in dets: return m
def cols(m): # rows-> columns list
    return T(m)
for n,dets in [(2,[4]),(3,[-2,4]),(4,[2,-4])]:
    m=find(n,dets); d=det(m); c=cof(m); inv=[[F(x,d) for x in r] for r in T(c)]
    print("n",n,"det",d)
    print(" M cols", cols(m))
    print(" cof cols", cols(c))
    print(" inv cols", [[float(x) for x in col] for col in cols(inv)])
# singular 3x3 cofactor
m=[[1,2,3],[2,4,6],[1,0,-1]]; print("sing det",det(m),"cols",cols(m),"cof cols",cols(cof(m)))
m=[[1,2],[2,4]]; print("sing2 cols",cols(m),"cof cols",cols(cof(m)))
m=[[1,2,0,1],[2,4,0,2],[0,1,3,1],[1,0,1,2]]; print("sing4 det",det(m),"cols",cols(m),"cof cols",cols(cof(m)))
