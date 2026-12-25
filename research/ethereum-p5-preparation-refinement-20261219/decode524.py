"""Translate two pinned replay MIR files to P524.Op.

Function index * 100 namespaces both locals and blocks. Keep these indices
stable with Machine524.frames and the drop audit. Only use on the pinned
replay crate. Reference and enum projections are reviewed specializations.
"""
import hashlib
import pathlib
import re

names=['get_or_try_init','call','drop','initialize','call_once_force','get','get_unchecked','initialize::{closure#0}','is_completed','call_once_force::{closure#0}','poison','initialized','is_completed','poison']


def extract(src):
    """Select one MIR definition per entry and retain cleanup blocks."""
    fs=re.findall(r'^fn .*?^}',src,re.M|re.S)
    for n,name in enumerate(names):
        f,=[f for f in fs if '::'+name+'(' in f.splitlines()[0] and f.startswith('fn pinned::')==(n in (1,2,8,10))]
        for i,b in re.findall(r'    bb(\d+)(?: \(cleanup\))?: \{\n(.*?)\n    }',f,re.S):
            yield n*100+int(i), [l.strip().rstrip(';') for l in b.splitlines()]

pins={'fast':'23ad19d64cfc134b8fc9da91cd7065725d42fa214fd7ee4055cf78ff1fed21b8',
      'debug':'e7dd5734f175b8de2faa4c187d011dede2e7ec4a371816de3711c8f93208f7c0'}

# Callee bodies, including the two dynamic calls specialized in replay.
calls={0:500,3:300,7:600,300:400,400:800,403:100,500:1100,
       502:600,709:1300,902:700,1100:1200,1200:800,1300:1000}


def decode(pc, lines, constants):
    """Lower one block, preserving its branch and continuation targets."""
    base=pc//100*100
    def arg(a):
        if a.startswith('const '):
            val=a[6:].removeprefix('pinned::').removesuffix('_u32')
            return f'(.num {int(constants.get(val,val))})'
        return f'(.reg {base+int(re.fullmatch(r"(?:copy|move) _([0-9]+)",a)[1])})'
    for l in lines:
        if l=='return':
            yield f'.ret (.reg {base})' if base in (0,300,500,800,1100,1200) else '.ret (.num 0)'
            continue
        if l=='resume':
            yield '.resume'
            continue
        if l=='unreachable' or 'panic' in l or 'from_str(' in l:
            yield '.reject'
            continue
        if l.startswith('switchInt'):
            a=re.search(r'switchInt\((.*?)\)',l)[1]
            pairs=re.findall(r'(\w+): bb(\d+)',l)
            assert pairs[-1][0]=='otherwise'
            table=','.join(f'({int(v)},{base+int(t)})' for v,t in pairs[:-1])
            yield f'.branch {arg(a)} [{table}] {base+int(pairs[-1][1])}'
            continue
        if l.startswith('goto') or l.startswith('assert('):
            yield f'.jump {base+int(re.search("bb([0-9]+)",l)[1])}'
            continue
        if pc in (604,606,705,715) and lines[-1].startswith('assert('):
            # Alignment and non-null checks are reference obligations.
            yield '.assumeRef'
            continue
        if l.startswith('(*_'):
            yield '.set 303 (.reg 715)'
            continue
        if l.startswith('(_'):
            yield '.set 150 '+arg(l.split(' = ')[1])
            continue
        dest=re.match(r'_(\d+) = ',l)
        r=base+int(dest[1]) if dest else base
        rhs=l[dest.end():] if dest else l
        if ' -> ' in l:
            t=base+int(re.search(r'return: bb(\d+)',l)[1])
            u=re.search(r'unwind: bb(\d+)',l)
            cleanup=base+int(u[1]) if u else 9999
            callee=calls.get(pc)
            if '::call_mut(' in l: callee=900
            if 'OnceLock::<T>::initialized(' in l: callee=1100
            if l.startswith('drop(') and base==100: callee=200
            if l.startswith('drop('):
                yield f'.dispose {200 if base==100 else pc}'
            if callee:
                if pc==300: yield '.tagExit 8'
                if pc==403:
                    yield '.set 102 (.num 1)'
                    yield '.tagExit 9'
                if pc==600: yield '.debugRead'
                yield f'.invoke {callee} ⟨{r},{t},{cleanup}⟩'
                continue
            if rhs.startswith(('Recorded::','futex_')):
                fn,args=rhs.split('(',1)
                xs=args.split(')')[0].split(', ')[1:]
                if fn=='Recorded::note':
                    assert xs==['const 4_u32']
                    yield '.noteFill'
                elif fn=='futex_wait': yield '.wait '+arg(xs[0])
                elif fn=='futex_wake_all': yield '.wake'
                else:
                    op={'Recorded::load':'load','Recorded::compare_exchange_weak':'cas','Recorded::swap':'swap'}[fn]
                    yield f'.{op} {r} '+' '.join(map(arg,xs))
            elif 'Cell::<u32>::new' in rhs: yield '.set 151 (.num 0)'
            elif 'Cell::<u32>::get' in rhs: yield f'.set {r} (.reg 151)'
            elif 'Cell::<u32>::set' in rhs: yield '.set 151 (.num 2)'
            elif '::branch(' in rhs: yield '.set 6 (.reg 7)'
            elif '::from_residual(' in rhs: yield '.set 0 (.num 1)'
            elif '::take(' in rhs:
                yield '.set 904 (.reg 405)'
                yield '.set 405 (.num 0)'
            elif '::unwrap(' in rhs: yield '.requireEq (.reg 904) 1'
            elif '::call_once(' in rhs: yield f'.user {r}'
            elif '::write(' in rhs: yield '.writeSlot'
            elif '::assume_init_ref(' in rhs: yield '.assumeRef'
            elif not rhs.startswith(('drop(','UnsafeCell::','pinned::Once::word')): raise ValueError(l)
            yield f'.jump {t}'
            continue
        op=re.fullmatch(r'(Eq|Ne|BitAnd|Add|AddWithOverflow)\((.*?), (.*?)\)',rhs)
        if op:
            k={'Eq':'eq','Ne':'ne','BitAnd':'band','Add':'add','AddWithOverflow':'checkedAdd'}[op[1]]
            yield f'.bin {r} .{k} {arg(op[2])} {arg(op[3])}'
        elif 'Ordering::' in rhs:
            v={'Acquire':1,'Release':2,'Relaxed':0}[rhs.split('::')[-1]]
            yield f'.set {r} (.num {v})'
        elif rhs.startswith('discriminant'):
            yield f'.set {r} (.reg {base+int(re.search("[0-9]+",rhs)[0])})'
        elif 'CompletionGuard::' in rhs: yield '.set 150 (.num 2)'
        elif rhs=='copy ((*_1).1: u32)': yield f'.set {r} (.reg 150)'
        elif rhs.endswith('.0: u32)'):
            yield f'.set {r} (.reg {base+int(re.search("[0-9]+",rhs)[0])+(1000 if "as Err" in rhs else 0)})'
        elif rhs.startswith('Result::') or rhs.startswith('Option::'):
            yield f'.set {r} (.num {int("::Err" in rhs or "::Some" in rhs)})'
        elif rhs.startswith('const ') or (base in (100,200,300) and re.fullmatch(r'(copy|move) _\d+',rhs)):
            yield f'.set {r} '+arg(rhs)
        elif not rhs.startswith(('&','no_retag','move ','copy ','{closure','(copy ','pinned::OnceState','sync::OnceState')):
            raise ValueError(l)

print('import Machine524\nnamespace P524')
for name,pin in pins.items():
    data=pathlib.Path('evidence',name+'.mir').read_bytes()
    if hashlib.sha256(data).hexdigest()!=pin: raise ValueError('MIR drift')
    src=data.decode()
    constants=dict(re.findall(r'^const (\w+): u32 = const (\d+)_u32;',src,re.M))
    constants.update(true='1',false='0')
    print(f'def {name}Code : Code')
    for pc,lines in extract(src):
        print(f'  | {pc} => ['+', '.join(decode(pc,lines,constants))+']')
    print('  | _ => [.reject]')
print('def program (d : Bool) : Code := if d then debugCode else fastCode\nend P524')
