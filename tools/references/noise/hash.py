M=0xffffffff
def pcg3d(v):
    x,y,z=[(c*1664525+1013904223)&M for c in v]
    x=(x+y*z)&M; y=(y+z*x)&M; z=(z+x*y)&M
    x^=x>>16; y^=y>>16; z^=z>>16
    x=(x+y*z)&M; y=(y+z*x)&M; z=(z+x*y)&M
    return x,y,z
def pcg4d(v):
    x,y,z,w=[(c*1664525+1013904223)&M for c in v]
    x=(x+y*w)&M; y=(y+z*x)&M; z=(z+x*y)&M; w=(w+y*z)&M
    x^=x>>16; y^=y>>16; z^=z>>16; w^=w>>16
    x=(x+y*w)&M; y=(y+z*x)&M; z=(z+x*y)&M; w=(w+y*z)&M
    return x,y,z,w
u=lambda i:i&M
for c,s in [((-3,5),7),((5,-3),7),((-3,5),8),((0,0),0),((-2147483648,2147483647),0xdeadbeef)]:
    print('2d',c,s,['%du'%h for h in pcg3d((u(c[0]),u(c[1]),s))])
for c,s in [((-3,5,-7),7),((5,-3,-7),7),((-3,5,-7),8),((0,0,0),0),((-2147483648,2147483647,-1),0xdeadbeef)]:
    print('3d',c,s,['%du'%h for h in pcg4d((u(c[0]),u(c[1]),u(c[2]),s))])
