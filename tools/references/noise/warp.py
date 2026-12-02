import sys, random; sys.path.insert(0, sys.argv[1])
from fbm import fbm_split, norm
def translate(cell,frac,off):
    return norm(cell,[frac[0]+off[0],frac[1]+off[1]])
def warp(cell,frac,seed,n,gain,strength,ox,oy):
    ax,gx=fbm_split(*translate(cell,frac,ox),seed,n,gain)
    ay,gy=fbm_split(*translate(cell,frac,oy),seed,n,gain)
    w=[strength*ax,strength*ay]
    v,g=fbm_split(*translate(cell,frac,w),seed,n,gain)
    grad=[g[k]+strength*(g[0]*gx[k]+g[1]*gy[k]) for k in range(2)]
    return v,grad
if __name__=='__main__':
    G=lambda x:'%.9g'%x
    for c,f,s,n,gn,st in [((3,5),(0.3125,0.6875),7,3,0.5,1.5),((-4,-1),(0.75,0.125),1234,4,0.5,4.0),((1000,-77),(0.5,0.25),99,2,0.6,0.75)]:
        v,g=warp(c,f,s,n,gn,st,(5.2,1.3),(-17.7,9.2)); print(c,f,s,n,gn,st,G(v),*map(G,g))
    random.seed(4); h=1e-6; err=0; m=0; e=2e-4
    for _ in range(600):
        c=(random.randint(-9,9),random.randint(-9,9)); f=[random.uniform(.05,.95) for _ in range(2)]
        args=(3,3,0.5,1.5,(5.2,1.3),(-17.7,9.2))
        g=warp(c,f,*args)[1]
        for k in range(2):
            fp=list(f); fm=list(f); fp[k]+=h; fm[k]-=h
            err=max(err,abs((warp(c,fp,*args)[0]-warp(c,fm,*args)[0])/(2*h)-g[k]))
            vals=[]
            for j in (-2,-1,1,2):
                ff=list(f); ff[k]+=j*e; vals.append(warp(c,ff,*args)[0])
            m=max(m,abs((vals[3]-2*vals[2]+2*vals[1]-vals[0])/(2*e**3)))
    print('ref fd err',err,'3rd',m)
