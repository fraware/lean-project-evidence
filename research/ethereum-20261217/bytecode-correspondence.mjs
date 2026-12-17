// Source-pinned diagnostic: leanEthereum/leanVM@1dc254984ed1ec6e8256bced8fe210871df777e2
// Run: node bytecode-correspondence.mjs
// These are transcriptions, not executions of upstream Rust or Lean.
function run() {
  const max=(1n<<64n)-1n, zero=0n;
  const assert=(ok,why)=>{if(!ok)throw Error(why)};
  const bit=(w,k)=>Number((w>>BigInt(k))&1n);
  const pop=w=>{let n=0;for(;w;w>>=1n)n+=Number(w&1n);return n};
  const rustFlags=w=>(w>>13n)===0n && pop(w>>5n)+bit(w,3)+bit(w,4)===1 && !(bit(w,1)&&!bit(w,3)) && !(bit(w,2)&&bit(w,0));
  const canonicalFlags=new Set();
  for(let odd=0;odd<2;odd++)for(let out=0;out<2;out++)for(let val=0;val<2;val++)for(let state=0;state<2;state++)for(let two=0;two<2;two++)for(let place=-1;place<8;place++){
    if(state+two+Number(place>=0)!==1 || (out&&!state) || (val&&odd))continue;
    canonicalFlags.add(BigInt(odd+2*out+4*val+8*state+16*two)+(place<0?0n:1n<<BigInt(5+place)));
  }
  const ops=[1n,2n,4n,8n,16n,32n];
  function rustRow(row,mutation=""){
    if(mutation!=="ignore_prefix" && row.slice(0,3).some(x=>x!==zero))return false;
    const op=ops.indexOf(row[3]);if(op<0)return false;
    const spare=first=>row.slice(first).every(x=>x===zero);
    switch(op){
      case 3:return ((row[7]===zero&&row[8]===zero)||(row[7]===1n&&row[8]===zero)||(row[7]===zero&&row[8]===1n)||mutation==="allow_deref_11"&&row[7]===1n&&row[8]===1n)&&spare(9);
      case 5:return (mutation==="ignore_flag_high"?rustFlags(row[14]&8191n):rustFlags(row[14]))&&(mutation==="ignore_keccak_spare"||spare(15));
      case 2:return spare(mutation==="drop_set_limb"?7:8);
      default:return spare(7);
    }
  }
  // Independent image-membership construction: recover operands and re-encode the typed instruction.
  function canonicalRow(row){
    const op=row[3], rebuilt=Array(16).fill(zero);rebuilt[3]=op;
    let operands;
    switch(op){
      case 1n:case 2n:case 16n:operands=row.slice(4,7);break;
      case 4n:operands=row.slice(4,8);break;
      case 8n:{
        const mode=[[0n,0n],[1n,0n],[0n,1n]].find(m=>m[0]===row[7]&&m[1]===row[8]);
        if(!mode)return false;operands=[...row.slice(4,7),...mode];break;
      }
      case 32n:if(!canonicalFlags.has(row[14]))return false;operands=[...row.slice(4,14),row[14]];break;
      default:return false;
    }
    operands.forEach((v,i)=>{rebuilt[i+4]=v});
    return row.every((v,i)=>v===rebuilt[i]);
  }
  let checks=0, accepted=0, flagChecks=0, highFlagChecks=0, shapeChecks=0, validPrograms=0;
  const mutations=["ignore_prefix","allow_deref_11","ignore_flag_high","ignore_keccak_spare","drop_set_limb"];
  const killed=new Set();
  function compareRow(row){
    const a=rustRow(row),b=canonicalRow(row);assert(a===b,"row mismatch: "+row.join(","));
    checks++;if(a)accepted++;
    for(const m of mutations)if(rustRow(row,m)!==b)killed.add(m);
  }
  for(let w=0n;w<8192n;w++){assert(rustFlags(w)===canonicalFlags.has(w),"low flags mismatch");flagChecks++}
  for(const w of canonicalFlags)for(let k=13;k<64;k++){let x=w|(1n<<BigInt(k));assert(!rustFlags(x)&&!canonicalFlags.has(x),"high flag mismatch");highFlagChecks++}
  let rng=0x9e3779b97f4a7c15n;
  function next(){rng^=(rng<<13n)&max;rng^=rng>>7n;rng^=(rng<<17n)&max;rng&=max;return rng}
  const seeds=[];
  for(const op of ops){
    const choices=op===32n?[...canonicalFlags]:op===8n?[0n,1n,2n]:[0n];
    for(const choice of choices){
      const row=Array(16).fill(zero);row[3]=op;
      const end=op===32n?14:op===4n?8:7;
      for(let i=4;i<end;i++)row[i]=next();
      if(op===32n)row[14]=choice;
      if(op===8n){row[7]=choice===1n?1n:0n;row[8]=choice===2n?1n:0n}
      assert(canonicalRow(row),"invalid seed");seeds.push(row);compareRow(row);
      for(let i=0;i<16;i++)for(const value of [0n,1n,2n,3n,8192n,max,next()]){
        const v=row.slice();v[i]=value;compareRow(v);
      }
    }
  }
  for(let w=0n;w<8192n;w++){const row=Array(16).fill(zero);row[3]=32n;row[14]=w;compareRow(row)}
  for(const w of canonicalFlags)for(let k=13;k<64;k++){const row=Array(16).fill(zero);row[3]=32n;row[14]=w|(1n<<BigInt(k));compareRow(row)}
  for(let i=0;i<10000;i++){const row=Array.from({length:16},next);row[3]=ops[i%6];compareRow(row)}
  function rustShape(length){const n=length/16n;return n>0n&&(n&(n-1n))===0n&&length===16n*n&&n<=1n<<30n}
  function specShape(length){for(let k=0n;k<=30n;k++)if(length===16n*(2n**k))return true;return false}
  function shape(length){assert(rustShape(length)===specShape(length),"shape mismatch");shapeChecks++}
  for(let n=0n;n<=4096n;n++)shape(n);
  for(let k=0n;k<=32n;k++)for(let d=-1n;d<=1n;d++)shape(16n*(2n**k)+d);
  function stack(rows){return Array.from({length:16*rows.length},(_,i)=>rows[i%rows.length][Math.floor(i/rows.length)])}
  function rustProgram(words){if(!rustShape(BigInt(words.length)))return false;const n=words.length/16;return Array.from({length:n},(_,i)=>Array.from({length:16},(_,s)=>words[s*n+i])).every(r=>rustRow(r))}
  function specProgram(words){if(!specShape(BigInt(words.length)))return false;const n=words.length/16;const rows=Array.from({length:n},(_,i)=>Array.from({length:16},(_,s)=>words[s*n+i]));return rows.every(canonicalRow)&&stack(rows).every((v,i)=>v===words[i])}
  let programChecks=0;
  for(const n of [1,2,4,8,16,32]){
    const rows=Array.from({length:n},(_,i)=>seeds[(i*7+n)%seeds.length]);const words=stack(rows);
    assert(rustProgram(words)&&specProgram(words),"valid program rejected");programChecks++;validPrograms++;
    for(let i=0;i<words.length;i++){const w=words.slice();w[i]=max;assert(rustProgram(w)===specProgram(w),"program mismatch");programChecks++}
    for(const w of [words.slice(1),[...words,zero]]){assert(!rustProgram(w)&&!specProgram(w),"invalid length accepted");programChecks++}
  }
  assert(killed.size===mutations.length,"surviving mutation");
  return {scope:"independent executable transcriptions; not native Rust, Lean or a refinement proof",canonicalFlagCount:canonicalFlags.size,flagChecks,highFlagChecks,rowChecks:checks,rowAcceptances:accepted,rowDisagreements:0,shapeChecks,programChecks,validPrograms,mutationsKilled:[...killed].sort(),mutationTotal:mutations.length};
}
console.log(JSON.stringify(run(), null, 2));
