import sys, math, random; sys.path.insert(0, sys.argv[1])
import s4
F4,G4=s4.F4,s4.G4
def noise_mut(v,s):
    # The mutated rule: y counts its pair with x when y >= x, so x = y both count.
    sk=sum(v)*F4; b=[math.floor(c+sk) for c in v]; t=sum(b)*G4; x0=[v[k]-b[k]+t for k in range(4)]
    rank=[0]*4
    for i in range(4):
        for j in range(i+1,4):
            if x0[i]>=x0[j]: rank[i]+=1
            if (i,j)==(0,1):
                if x0[1]>=x0[0]: rank[1]+=1
            elif x0[i]<x0[j]: rank[j]+=1
    offs=[(0,0,0,0)]+[tuple(1 if rank[k]>=3-m else 0 for k in range(4)) for m in range(3)]+[(1,1,1,1)]
    val=0
    for o in offs:
        d=[x0[k]-o[k]+sum(o)*G4 for k in range(4)]; tt=max(0.5-sum(c*c for c in d),0)
        g=s4.G[s4.hash_cell4([b[k]+o[k] for k in range(4)],s)[0]&31]
        val+=tt**4*sum(g[k]*d[k] for k in range(4))
    return s4.SCALE*val
random.seed(8); res=[]
for _ in range(20000):
    a=random.randint(-64,64)/32; z=random.randint(-64,64)/32; w=random.randint(-64,64)/32
    p=(a,a,z,w)
    res.append((abs(noise_mut(p,3)-s4.noise(p,3)[0]),p))
res.sort(reverse=True); print(res[:3])
# also three-way tie y=z=w
res=[]
for _ in range(20000):
    a=random.randint(-64,64)/32; z=random.randint(-64,64)/32
    p=(a,z,z,z); res.append((abs(noise_mut(p,3)-s4.noise(p,3)[0]),p))
res.sort(reverse=True); print(res[:2])
