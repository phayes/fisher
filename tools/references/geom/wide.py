M=0xFFFFFFFF
def words(v,n): v%= (1<<(32*n)); return ", ".join("0x%08Xu"%((v>>(32*i))&M) for i in range(n))
def i64(lo,hi): v=lo|(hi<<32); return v-(1<<64) if v>>63 else v
def u64(lo,hi): return lo|(hi<<32)
def p(name,v,n): print(name, f"vec{n}u({words(v,n)})")
p("neg 5,3", -u64(5,3),2)
for a,b in [((0x12345678,0x9ABCDEF0),(0x0FEDCBA9,0x87654321)),((M,M),(M,M)),((0xDEADBEEF,0),(0xCAFEBABE,0)),((0xDEADBEEF,0),(0,0xCAFEBABE)),((0,0xDEADBEEF),(0xCAFEBABE,0)),((0,0xDEADBEEF),(0,0xCAFEBABE))]:
    p(f"mulu {a}x{b}",u64(*a)*u64(*b),4)
mn=-(1<<63); mx=(1<<63)-1
for a,b in [(mn,mn),(mn,-1),(mn,mx),(mx,mx),(-1,-1),(-1,1),(0x123456789ABCDEF,0x0FEDCBA987654321-(1<<64)+(1<<64)), ]:
    p(f"muli {a}x{b}",a*b,4)
A=0x123456789ABCDEF0; B=0x0FEDCBA987654321
for sa in (1,-1):
  for sb in (1,-1):
    print(sa,sb,"a",words(sa*A,2),"b",words(sb*B,2)); p(" prod",sa*A*sb*B,4)
p("neg 5,0,7,0",-(5|(7<<64)),4)
X=0x0123456789ABCDEF_FEDCBA9876543210; Y=0x7FFFFFFF00000001_80000000FFFFFFFF
p("add128 X+Y",X+Y,4); p("sub128 X-Y",X-Y,4); p("X",X,4); p("Y",Y,4)
