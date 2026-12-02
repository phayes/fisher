M=0xFFFFFFFF
def w(v,n): v%=1<<(32*n); return [(v>>(32*i))&M for i in range(n)]
def fmt(v,n): return ", ".join("0x%08Xu"%x for x in w(v,n))
def show(name,a,b):
    p=a*b; ws=w(p,6)
    print(name, "a=vec4u(%s) b=vec2u(%s)"%(fmt(a,4),fmt(b,2)), "low=vec4u(%s) high=vec2u(%s)"%(", ".join("0x%08Xu"%x for x in ws[:4]), ", ".join("0x%08Xu"%x for x in ws[4:])), "bits", p.bit_length())
mn128=-(1<<127); mx128=(1<<127)-1; mn64=-(1<<63); mx64=(1<<63)-1
show("min*min",mn128,mn64)
show("min*-1",mn128,-1)
show("min*max",mn128,mx64)
show("max*min",mx128,mn64)
show("max*max",mx128,mx64)
show("-1*-1",-1,-1)
show("-1*1",-1,1)
A=0x0123456789ABCDEF_FEDCBA9876543210; B=0x0FEDCBA987654321
for sa in (1,-1):
  for sb in (1,-1): show(f"{sa},{sb}",sa*A,sb*B)
show("maxu-ish", (1<<128)-1 - (1<<127), (1<<63)-1)
