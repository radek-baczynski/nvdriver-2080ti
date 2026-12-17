"""Reproduce the four constraints from historical CUDA failures and validate against MATS labels."""
from pathlib import Path
from collections import Counter

def features(p):
    a=p>>10
    x=a>>9
    y=(a&15)^((a>>1)&16)^26
    for j,m in enumerate([0x9f34,0xf4ac,0xd41f,0x77a5,0xcc44]):
        y^=((x&m).bit_count()%2)<<j
    v=4+sum(k for b,k in enumerate([4,9,1,3,6]) if y>>b&1)
    return (v-(a>>6))%11, (1<<y) | (((a>>6)//11)<<32)

def fit(training):
    # Binary elimination on one-hot key and 15 bits of the group index.
    basis={}
    for p in sorted(training):
        part,x=features(p)
        assert part==5
        while x and x.bit_length() in basis:
            x ^= basis[x.bit_length()]
        if x: basis[x.bit_length()]=x
    constraints=[]
    for i in range(47):
        if i+1 in basis: continue
        v=1<<i
        for j in sorted(basis):
            if (basis[j]&v).bit_count()%2: v|=1<<(j-1)
        constraints.append(v)
    return constraints

def blocked(p):
    part,x=features(p)
    return part==5 and all((x&m).bit_count()%2==0 for m in masks)

def read(name):
    return {int(a,16) for a in Path(name+'.txt').read_text().splitlines()}

train=read("training")
validation=read("holdout")
assert not train&validation
masks=fit(train)
assert len(masks)==4
for m in masks: print(f"y mask 0x{m&0xffffffff:08x}, q mask 0x{m>>32:04x}")
for label,s in [('training',train),('holdout',validation)]:
    assert all(map(blocked,s))
    print(label,len(s),"of",len(s),"excluded")
counts=Counter()
for line in Path('mats.tsv').read_text().splitlines():
    a,sub,bank=line.split()
    counts[(sub=="C1" and int(bank)==9,blocked(int(a,16)))]+=1
print('MATS (label, prediction)',counts)
assert counts=={(True,True):1189,(False,False):19860}
for k in range(16):
    pairs=[]
    for y in range(32):
        if sum(((m>>y)&1)<<i for i,m in enumerate(masks))!=k:continue
        row=(4+sum(w for b,w in enumerate([4,9,1,3,6]) if y>>b&1)-5)%11
        pairs.append((row,y))
    assert len(pairs)==2
    print(k,sorted(pairs))
additional=read("additional")
assert not additional & (train|validation)
assert all(map(blocked,additional))
print('Additional unique addresses outside both sets:',len(additional))
print('Historical pages in training and holdout:',len({p>>12 for p in (train|validation)}))
