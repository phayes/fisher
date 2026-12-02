# Transcription of stegu/webgl-noise noise2D.glsl, noise3D.glsl, noise3Dgrad.glsl
# (https://github.com/stegu/webgl-noise at commit
# 22434e04d7753f7e949e8d724ab3da2864c17a0f), kept to show upstream's behaviour.
# T selects the float type: np.float32 emulates f32 per operation, float is f64.
#
# webgl-noise licence notice:
#
#   Copyright (C) 2011 by Ashima Arts (Simplex noise)
#   Copyright (C) 2011-2016 by Stefan Gustavson (Classic noise and others)
#
#   Permission is hereby granted, free of charge, to any person obtaining a copy
#   of this software and associated documentation files (the "Software"), to deal
#   in the Software without restriction, including without limitation the rights
#   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
#   copies of the Software, and to permit persons to whom the Software is
#   furnished to do so, subject to the following conditions:
#
#   The above copyright notice and this permission notice shall be included in
#   all copies or substantial portions of the Software.
#
#   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
#   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
#   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
#   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
#   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
#   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
#   THE SOFTWARE.
import numpy as np, math
def make(T):
    F=lambda x:T(x)
    floor=lambda x:T(math.floor(x))
    def mod289(x): return x - floor(x*(F(1.0)/F(289.0)))*F(289.0)
    def permute(x): return mod289(((x*F(34.0))+F(10.0))*x)
    def taylor(r): return F(1.79284291400159) - F(0.85373472095314)*r
    def fract(x): return x-floor(x)
    def n2(vx,vy):
        vx,vy=F(vx),F(vy)
        C=[F(0.211324865405187),F(0.366025403784439),F(-0.577350269189626),F(0.024390243902439)]
        s=vx*C[1]+vy*C[1]
        ix,iy=floor(vx+s),floor(vy+s)
        t=ix*C[0]+iy*C[0]
        x0=[vx-ix+t, vy-iy+t]
        i1=(F(1),F(0)) if x0[0]>x0[1] else (F(0),F(1))
        x12=[x0[0]+C[0],x0[1]+C[0],x0[0]+C[2],x0[1]+C[2]]
        x12[0]-=i1[0]; x12[1]-=i1[1]
        ix,iy=mod289(ix),mod289(iy)
        p=[permute(permute(iy+o)+ix+q) for o,q in ((F(0),F(0)),(i1[1],i1[0]),(F(1),F(1)))]
        d=[x0[0]*x0[0]+x0[1]*x0[1], x12[0]*x12[0]+x12[1]*x12[1], x12[2]*x12[2]+x12[3]*x12[3]]
        m=[max(F(0.5)-di,F(0)) for di in d]
        m=[mi*mi for mi in m]; m=[mi*mi for mi in m]
        x=[F(2.0)*fract(pi*C[3])-F(1.0) for pi in p]
        h=[abs(xi)-F(0.5) for xi in x]
        ox=[floor(xi+F(0.5)) for xi in x]
        a0=[xi-oi for xi,oi in zip(x,ox)]
        m=[mi*taylor(ai*ai+hi*hi) for mi,ai,hi in zip(m,a0,h)]
        g=[a0[0]*x0[0]+h[0]*x0[1], a0[1]*x12[0]+h[1]*x12[1], a0[2]*x12[2]+h[2]*x12[3]]
        return F(130.0)*(m[0]*g[0]+m[1]*g[1]+m[2]*g[2])
    def n3(v, want_grad=False):
        v=[F(c) for c in v]
        Cx,Cy=F(1.0)/F(6.0),F(1.0)/F(3.0)
        s=(v[0]*Cy+v[1]*Cy)+v[2]*Cy
        i=[floor(c+s) for c in v]
        t=(i[0]*Cx+i[1]*Cx)+i[2]*Cx
        x0=[v[k]-i[k]+t for k in range(3)]
        g=[F(1.0) if x0[k]>=x0[(k+1)%3] else F(0.0) for k in range(3)]  # step(x0.yzx, x0.xyz)
        l=[F(1)-gk for gk in g]
        lzx=[l[2],l[0],l[1]]
        i1=[min(g[k],lzx[k]) for k in range(3)]
        i2=[max(g[k],lzx[k]) for k in range(3)]
        x1=[x0[k]-i1[k]+Cx for k in range(3)]
        x2=[x0[k]-i2[k]+Cy for k in range(3)]
        x3=[x0[k]-F(0.5) for k in range(3)]
        i=[mod289(c) for c in i]
        off=lambda k:[F(0),i1[k],i2[k],F(1)]
        p=[permute(i[2]+o) for o in off(2)]
        p=[permute(pp+i[1]+o) for pp,o in zip(p,off(1))]
        p=[permute(pp+i[0]+o) for pp,o in zip(p,off(0))]
        n_=F(0.142857142857)
        ns=[n_*F(2.0)-F(0.0), n_*F(0.5)-F(1.0), n_*F(1.0)-F(0.0)]
        j=[pp-F(49.0)*floor(pp*ns[2]*ns[2]) for pp in p]
        x_=[floor(jj*ns[2]) for jj in j]
        y_=[floor(jj-F(7.0)*xx) for jj,xx in zip(j,x_)]
        x=[xx*ns[0]+ns[1] for xx in x_]
        y=[yy*ns[0]+ns[1] for yy in y_]
        h=[F(1.0)-abs(a)-abs(b) for a,b in zip(x,y)]
        b0=[x[0],x[1],y[0],y[1]]; b1=[x[2],x[3],y[2],y[3]]
        s0=[floor(c)*F(2.0)+F(1.0) for c in b0]; s1=[floor(c)*F(2.0)+F(1.0) for c in b1]
        sh=[-(F(1.0) if F(0.0)>=hh else F(0.0)) for hh in h]  # -step(h, 0)
        a0=[b0[0]+s0[0]*sh[0], b0[2]+s0[2]*sh[0], b0[1]+s0[1]*sh[1], b0[3]+s0[3]*sh[1]]
        a1=[b1[0]+s1[0]*sh[2], b1[2]+s1[2]*sh[2], b1[1]+s1[1]*sh[3], b1[3]+s1[3]*sh[3]]
        P=[[a0[0],a0[1],h[0]],[a0[2],a0[3],h[1]],[a1[0],a1[1],h[2]],[a1[2],a1[3],h[3]]]
        dot=lambda a,b:a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
        nrm=[taylor(dot(q,q)) for q in P]
        P=[[c*nn for c in q] for q,nn in zip(P,nrm)]
        X=[x0,x1,x2,x3]
        m=[max(F(0.5)-dot(xx,xx),F(0.0)) for xx in X]
        m2=[a*a for a in m]; m4=[a*a for a in m2]
        pdx=[dot(q,xx) for q,xx in zip(P,X)]
        val=F(105.0)*sum(a*b for a,b in zip(m4,pdx))
        if not want_grad: return val
        temp=[a*b*c for a,b,c in zip(m2,m,pdx)]
        gr=[F(-8.0)*sum(temp[k]*X[k][c] for k in range(4)) for c in range(3)]
        gr=[gr[c]+sum(m4[k]*P[k][c] for k in range(4)) for c in range(3)]
        return val,[F(105.0)*c for c in gr]
    return n2,n3
n2_32,n3_32=make(np.float32)
n2_64,n3_64=make(float)
