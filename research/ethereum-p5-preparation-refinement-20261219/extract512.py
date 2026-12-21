"""Pin public source and quote a narrow projection of successful operations."""
from pathlib import Path
import re
import sys

def compact(p):
    return " ".join(re.sub(r"//[^\n]*", "", p.read_text()).split())

def ordered(text, *pieces):
    for piece in pieces:
        if piece not in text:
            raise ValueError(f"source shape changed at {piece}")
        text = text.split(piece, 1)[1]

def extract(root):
    alloc = root / "alloc/src"
    tree = compact(alloc / "collections/btree/map.rs")
    entry = compact(alloc / "collections/btree/map/entry.rs")
    vec = compact(alloc / "vec/mod.rs")
    ordered(tree, "pub fn entry(", "None => Vacant(", "search_tree(&key)",
            "Found(handle) => Occupied(", "GoDown(handle) => Vacant(")
    ordered(entry, "pub fn or_default(self)", "Occupied(entry) => entry.into_mut(),",
            "Vacant(entry) => entry.insert(Default::default()),")
    ordered(vec, "pub fn push(", "self.push_mut(value);", "pub fn push_mut(",
            "let len = self.len;", "if len == self.buf.capacity() { self.buf.grow_one(); }",
            "let end = self.as_mut_ptr().add(len);", "ptr::write(end, value);")
    inc, = re.findall(r"self\.len = len \+ (\d+);", vec.split("pub fn push_mut(",1)[1].split("&mut *end",1)[0])
    once = compact(root / "std/src/sync/once_lock.rs")
    ordered(once, "self.initialize(f)?;", "self.once.is_completed()", "self.once.call_once_force(",
            "match f()", "(&mut *slot.get()).write(value)", "p.poison();")
    f = compact(root / "std/src/sys/sync/once/futex.rs")
    call = f.split("pub fn call(",1)[1]
    ordered(call, "load(Acquire)", "state_and_queued & STATE_MASK", "state_and_queued & QUEUED != 0",
            "COMPLETE => return", "INCOMPLETE | POISONED", "RUNNING + if queued { QUEUED } else { 0 }",
            "compare_exchange_weak( state_and_queued, next,", "set_state_on_drop_to: POISONED",
            "set_state_to: Cell::new(COMPLETE)", "f(&f_state);", "set_state_on_drop_to = f_state.inner.set_state_to.get()",
            "state_and_queued += QUEUED", "compare_exchange_weak( state, state_and_queued,",
            "futex_wait(", "load(Acquire)")
    constants = {k:int(v,0) for k,v in re.findall(r"const (\w+): Primitive = (\w+);", f)}
    tags = ["INCOMPLETE","POISONED","RUNNING","COMPLETE","QUEUED","STATE_MASK"]
    orders = {"Relaxed":0,"Acquire":1,"Release":2,"AcqRel":3,"SeqCst":4}
    pairs = re.findall(r"compare_exchange_weak\( \w+, \w+, (\w+), (\w+), \)",call)
    release, = re.findall(r"swap\(self.set_state_on_drop_to, (\w+)\)",f)
    load, = re.findall(r"load\((\w+)\) == COMPLETE",f)
    return [int(inc)] + [constants[k] for k in tags] + [orders[o] for pair in pairs for o in pair] + [orders[release],orders[load]]

if __name__ == "__main__":
    data = extract(Path(sys.argv[1]))
    print("def quoted512 : List Nat :=", data)
