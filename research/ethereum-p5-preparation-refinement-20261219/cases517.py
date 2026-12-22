"""Enumerate the complete finite index domain. All cell contents stay symbolic."""
from itertools import combinations_with_replacement

def array(name):
    return "[" + ",".join(f"MaybeUninit::new({name}[{j}])" for j in range(12)) + "]"

def check(name, slot, rhs):
    print(f"        assert!(unsafe {{ {name}[{slot}].assume_init() }} == {rhs});")

print('include!("moves517.rs");')
shifts = [(n,i) for n in range(12) for i in range(n+1)]
transfers = list(combinations_with_replacement(range(13),2))
assert len(shifts) == 78 and len(transfers) == 91
for name, cases in [('shift517', shifts), ('transfer517', transfers)]:
    for x,y in cases:
        print(f"#[kani::proof]\n#[kani::unwind(15)]\nfn {name}_{x}_{y}() {{")
        print("    let a: [u64;12] = kani::any();")
        if name == 'shift517':
            print("    let v: u64 = kani::any();")
        else:
            print("    let b: [u64;12] = kani::any();")
        print("    {")
        print(f"        let mut src = {array('a')};")
        if name == 'shift517':
            print(f"        unsafe {{ slice_insert(&mut src[..{x+1}],{y},v); }}")
            for j in range(12):
                rhs = "v" if j == y else f"a[{j-1 if y < j <= x else j}]"
                check("src",j,rhs)
        else:
            print(f"        let mut dst = {array('b')};")
            print(f"        move_to_slice(&mut src[{x}..{y}],&mut dst[..{y-x}]);")
            for j in range(12):
                check("dst",j,f"a[{x+j}]" if j < y-x else f"b[{j}]")
                if not x <= j < y:
                    check("src",j,f"a[{j}]")
        print("    }")
        print("}")
