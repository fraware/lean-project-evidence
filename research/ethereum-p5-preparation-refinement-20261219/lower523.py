"""Lower a pinned rustc MIR slice into acyclic Lean transfer expressions.

Split at the futex loop header. Only _4 and the forced-poison policy
are imported there. Missing scalar definitions fail the translation.
"""
from pathlib import Path
import re
import sys
import json

ROOT = Path("evidence")
ORDER = {"Relaxed":"0", "Acquire":"1", "Release":"2"}


def require(ok, label):
    if not ok:
        raise ValueError(label)


def instrument():
    path = Path("src/futex.rs")
    s = path.read_text()
    pos = s.index("pub fn call(")
    needle = "let state = state_and_queued & STATE_MASK;"
    require(s[pos:].count(needle) == 1, "loop header")
    path.write_text(s[:pos] + s[pos:].replace(needle,
        "crate::emit([20,state_and_queued,0,0,0,0]);\n            " + needle))

    # Log the actual closure outcome before the final use. The loop
    # marker observes a scalar and never changes the scripted responses.
    path = Path("src/replay.rs")
    s = path.read_text()
    for old,new in [
        ("Ok(Ok(_))=>lock.once.inner.word().note(5),",
         "Ok(Ok(_))=>{emit([21,0,0,0,0,0]);lock.once.inner.word().note(5)},"),
        ("Ok(Err(_))=>assert_eq!(mode,1),",
         "Ok(Err(_))=>{assert_eq!(mode,1);emit([21,1,0,0,0,0])},"),
        ("if e.is::<Interrupted>()=>assert_eq!(mode,2),",
         "if e.is::<Interrupted>()=>{assert_eq!(mode,2);emit([21,2,0,0,0,0])},"),
        # The stress harness avoids rescanning the entire log on every
        # reload. This flag summarizes exactly the original done predicate.
        ("fn emit(row:[u32;6]) { ENV.with(|e| e.borrow_mut().rows.push(row)); }",
         """thread_local! { static DONE: std::cell::Cell<bool> = const { std::cell::Cell::new(false) }; }
fn emit(row:[u32;6]) {
    if matches!(row[0],0|1) && row[1]==0 || row[0]==3 && row[3]==0 {
        DONE.with(|v|v.set(true));
    }
    ENV.with(|e| e.borrow_mut().rows.push(row));
}"""),
        ("let done=ENV.with(|e|e.borrow().rows.iter().any(|r|matches!(r[0],0|1) && r[1]==0 || r[0]==3 && r[3]==0));",
         "let done=DONE.with(|v|v.get());"),
        ("let mut lock=OnceLock", "DONE.with(|v|v.set(false)); let mut lock=OnceLock"),
        ("digits:[u32;5]", "digits:Vec<u32>"),
        ("observe([a,b,c,d,e]", "observe(vec![a,b,c,d,e]"),
        ("fn main() {", """fn main() {
    if std::env::args().nth(1).as_deref()==Some("stress") {
        let n=100_000;
        for v in [3,5] {
            let mut digits=vec![3,3,v];
            digits.extend(std::iter::repeat_n(v,n));
            digits.push(0);
            let rows=observe(digits,0,false);
            let op=if v==3 {1} else {8};
            assert_eq!(rows.iter().filter(|r|r[0]==op).count(),n+1);
            assert_eq!(rows.last().unwrap()[0],5);
            println!("PASS 523 stress {} {}",op,n+1);
        }
        return;
    }""")]:
        require(s.count(old)==1,old)
        s=s.replace(old,new)
    path.write_text(s)


def blocks(text, method, prefix="pinned::"):
    functions = re.findall(r"^fn .*?^\}", text, re.S | re.M)
    body, = [f for f in functions if f.startswith("fn "+prefix)
             and "::"+method+"(" in f.splitlines()[0]]
    return {int(i): [l.strip().rstrip(";") for l in b.strip().splitlines()]
            for i,b in re.findall(r"    bb(\d+)(?: \(cleanup\))?: \{\n(.*?)\n    \}",body,re.S)}


def targets(s):
    return [int(x) for x in re.findall(r"bb(\d+)",s)]


def emit_row(op, seen="0", expected="0", dst="0", order="0", fail="0"):
    return "row " + " ".join(map(str,(op,seen,expected,dst,order,fail)))


def result(tag, rows):
    return "(some ⟨"+str(tag)+", ["+", ".join(rows)+"]⟩)"


def branch(expr, yes, no):
    return f"(if {expr} then {yes} else {no})"


class Lower:
    def __init__(self, path, debug):
        text = path.read_text()
        self.const = dict(re.findall(r"^const (\w+): u32 = const (\d+)_u32;",text,re.M))
        self.call = blocks(text,"call")
        self.drop = blocks(text,"drop")
        self.debug = debug
        self.visited = set()
        self.success = ([emit_row(0,order="1")] if debug else []) + [emit_row(5)]
        require(self.const["COMPLETE"]=="0" and self.const["POISONED"]=="2","encoding")
        require("Recorded::load" in self.call[0][-1] and targets(self.call[0][-1])==[1],"entry")
        require("_4 = Recorded::load" in self.call[0][-1],"live word")
        # Validate outer summaries against the actual wrapper branches.
        wrapper = blocks(text,"call_once_force","<impl")
        get = blocks(text,"get","<impl")
        unchecked = blocks(text,"get_unchecked","<impl")
        init = blocks(text,"initialize::{closure#0}","<impl")
        cond = blocks(text,"is_completed")
        require("::Acquire" in cond[0][-2] and "const pinned::COMPLETE" in cond[1][0],"test")
        require("::Acquire" in self.call[0][-2],"first load")
        require(targets(get[1][-1])==[4,2] and "get_unchecked" in get[2][-1],"get")
        require(targets(wrapper[1][-1])==[3,2] and "const true" in wrapper[3][-1],"force")
        require(("::initialized" in unchecked[0][-1]) == debug,"debug assert")
        require(targets(init[1][-1])==[4,3,2] and any("::write(" in b[-1] for b in init.values())
                and "::poison(" in init[9][-1],"callback")
        self.count = len(self.call)

    def transfer(self, bb=1, env=None, rows=(), depth=0, dropping=False, ret=None):
        require(depth < 45, "unexpected loop")
        if env is None:
            env={"_2":"1","_4":"word"}
        if depth and bb==1 and not dropping:
            return result(env["_4"],rows)
        code = (self.drop if dropping else self.call)[bb]
        self.visited.add((dropping,bb))
        def go(j, extra=(), **kw):
            return self.transfer(j,{**env,**kw},rows+tuple(extra),depth+1,dropping,ret)

        def val(arg):
            a = re.sub(r"^(move|copy) ","",arg.strip())
            if a.startswith("const pinned::"):
                return self.const[a.split("::")[-1]]
            if a.startswith("const ") and a.endswith("_u32"):
                return a[6:-4]
            return env[a]

        for s in code:
            dest = targets(s)
            if s.startswith("switchInt"):
                v = val(s.split("(",1)[1].split(")")[0])
                opts = re.findall(r"(\d+|otherwise): bb(\d+)",s)
                if v.isdigit():
                    return go(int(next(b for a,b in opts if a in (v,"otherwise"))))
                out = go(int(opts[-1][1]))
                for n,b in reversed(opts[:-1]):
                    out = branch(v+" = "+n,go(int(b)),out)
                return out
            if s.startswith("goto"):
                return go(dest[0])
            if s.startswith("assert(!move"):
                reg = re.search(r"\((_\d+)\.1",s)[1]
                return branch(env[reg]+" < 4294967296",go(dest[0]),"none")
            if s.startswith("drop("):
                return self.transfer(0,{"guard":env["guard"],"exit":env["exit"]},
                                     rows,depth+1,True,dest[0])
            if s=="return" and dropping:
                return self.transfer(ret,env.copy(),rows,depth+1)
            if s=="resume":
                require(env["exit"]=="12","resume without unwind")
                return result(12,rows)
            if s=="return":
                tag = env.get("exit","9")
                require(tag!="12","unwind returned")
                return result(tag,rows if tag=="11" else rows+tuple(self.success))
            if s=="unreachable" or "panicking::panic(" in s:
                return "none"
            key,rhs = s.split(" = ",1)
            if rhs.startswith("std::sync::atomic::Ordering::"):
                env[key]=ORDER[rhs.split("::")[-1]]
            elif rhs.startswith(("BitAnd(","Eq(","Ne(","Add(","AddWithOverflow(")):
                op,args = rhs[:-1].split("(")
                x,y = map(val,args.split(", "))
                symbol = {"BitAnd":"&&&","Eq":"==","Ne":"!=","Add":"+","AddWithOverflow":"+"}[op]
                expr = f"({x} {symbol} {y})"
                env[key] = f"(if {expr} then 1 else 0)" if op in ("Eq","Ne") else expr
            elif "Recorded::" in rhs:
                method,args = rhs.split("::",1)[1].split(") ->")[0].split("(")
                args = list(map(val,args.split(", ")[1:]))
                if method=="load":
                    return go(dest[0],[emit_row(0,"reply",order=args[0])],**{key:"reply"})
                if method=="swap":
                    new,o=args
                    op=7 if env["exit"]=="12" else 3
                    return go(dest[0],[emit_row(op,"prior","0",new,o)],**{key:"prior"})
                require(method=="compare_exchange_weak",method)
                old,new,o,f=args
                return branch("won",go(dest[0],[emit_row(2,old,old,new,o,f)],**{key:"0"}),
                              go(dest[0],[emit_row(1,"reply",old,new,o,f)],**{key:"1"}))
            elif "discriminant(" in rhs:
                env[key]=val(rhs[13:-1])
            elif "as Err)" in rhs:
                env[key]="reply"
            elif rhs.startswith("CompletionGuard::"):
                env["guard"]=val(rhs.split("set_state_on_drop_to: ")[1].split(" }")[0])
            elif "Cell::<u32>::new(" in rhs:
                env["default"]=val(rhs.split("new(")[1].split(")")[0])
                return go(dest[0])
            elif ">>::call_mut(" in rhs:
                good=go(dest[0],[emit_row(4)],cell=env["default"],exit="10")
                err=go(dest[0],cell=self.const["POISONED"],exit="11")
                panic=go(dest[1],exit="12")
                return branch("mode = 0",good,branch("mode = 1",err,panic))
            elif "Cell::<u32>::get(" in rhs:
                return go(dest[0],**{key:env["cell"]})
            elif key.startswith("(_") and ".1: u32)" in key:
                env["guard"]=val(rhs)
            elif "futex_wait(" in rhs:
                arg=val(rhs.split(", ")[1])
                return branch(arg+" = 5",go(dest[0],[emit_row(8),emit_row(9)]),"none")
            elif "futex_wake_all(" in rhs:
                return go(dest[0],[emit_row(10)])
            elif rhs=="copy ((*_1).1: u32)" and dropping:
                env[key]=env["guard"]
            elif re.fullmatch(r"move \(_\d+\.0: u32\)",rhs):
                env[key]=env[rhs.split("(")[1].split(".")[0]]
            elif rhs.startswith(("&","no_retag ","Option::<Duration>","pinned::OnceState {",
                                 "sync::OnceState {","(copy _")):
                continue
            else:
                env[key]=val(rhs)
        raise ValueError(code)


def observations(mode):
    raw = set((ROOT/(mode+".txt")).read_text().splitlines())
    plain,edges=set(),set()
    for line in (ROOT/(mode+".cuts")).read_text().splitlines():
        ns=list(map(int,line.split()))
        require(len(ns)%6==0,"width")
        seq=[tuple(ns[i:i+6]) for i in range(0,len(ns),6)]
        plain.add(" ".join(str(x) for r in seq if r[0]<20 for x in r))
        entry, body, outcome = 6, [], None
        for r in seq:
            if r[0]==20:
                edges.add((entry,r[1],tuple(body)))
                entry,body=r[1],[]
            elif r[0]==21:
                require(outcome is None,"duplicate exit")
                outcome=r[1]
            else:
                body.append(r)
        require(outcome in (0,1,2),"missing outcome")
        if outcome:
            dest=10+outcome
        elif entry==6:
            dest=7 if body[1][1]==0 else 8
        else:
            dest=10 if any(r[0]==4 for r in body) else 9
        edges.add((entry,dest,tuple(body)))
    require(plain==raw and len(raw)==2469,"instrumentation changed traces")
    require(len(edges)==123,("continuations",len(edges)))
    (ROOT/(mode+".edges.json")).write_text(json.dumps(sorted(edges))+"\n")
    return sorted(edges)


def generate():
    print("import Model523\nnamespace P523")
    for mode in ("fast","debug"):
        lower=Lower(ROOT/(mode+".mir"),mode=="debug")
        code=lower.transfer()
        print(f"def {mode}Mir (word reply mode prior : Nat) (won : Bool) : Option Segment :=\n  {code}")
        print(f"def {mode}Observed : List Edge := [")
        values=[]
        for start,end,rows in observations(mode):
            values.append("  ⟨%s,⟨%s,[%s]⟩⟩"%(start,end,",".join(emit_row(*r) for r in rows)))
        print(",\n".join(values)+"\n]")
        print("PASS 523 lowered",mode,len(lower.visited),"visited block sites",file=sys.stderr)
    print("end P523")


if __name__=="__main__":
    if sys.argv[1:] == ["instrument"]:
        instrument()
    elif sys.argv[1:] == ["generate"]:
        generate()
    else:
        raise SystemExit("use instrument or generate")
