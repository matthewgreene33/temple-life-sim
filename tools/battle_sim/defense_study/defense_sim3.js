// Mixed policy: deflect a sword, dodge when the odds are at least X%, else block. Usage: node defense_sim3.js <repo> <fights>
const path=require("path");const REPO=process.argv[2]||path.join(__dirname,"../../.."),N=+(process.argv[3]||1500);
const E=require(path.join(REPO,"tools/battle_sim/engine.js"));global.window={};require(path.join(REPO,"tools/battle_sim/data.js"));const D=window.SIM_DATA;
const T=E.defaultTuning();const ST=["breathing","body","fighting","striking","footwork","stance"];
const opt=(a,t)=>a.options.find(o=>o.type===t&&o.ok);
const mk=X=>a=>{if(opt(a,"deflect"))return{type:"deflect"};const d=opt(a,"dodge");if(d&&d.chance>=X)return{type:"dodge"};return opt(a,"block")?{type:"block"}:{type:"take"};};
const POL={block_all:mk(999),dodge_at_55:mk(55),dodge_at_65:mk(65),dodge_at_75:mk(75),dodge_at_85:mk(85)};
function mulberry(s){return()=>{s|=0;s=s+0x6D2B79F5|0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296;};}
const flat=(v,o)=>{const s={};for(const k of ST)s[k]=v;return Object.assign(s,o||{});};
const varied=r=>{const s={};for(const k of ST)s[k]=0.3+0.4*r();return s;};
const dis=(n,side,st,realm)=>E.makeDisciple({name:n,side,stats:st,realm,weapon:"sword",affection:0},T);
function run(make,p,mode){let w=0,d=0;for(let i=0;i<N;i++){const r=mulberry(99+i);const fs=make(i,r);const b=new E.Battle({fighters:fs,mode,terms:"any",seed:5000+i});const base=b.aiReaction.bind(b);b.aiReaction=a=>a.def.side==="ally"?POL[p](a):base(a);const res=b.step(400000);if(res.need!=="done")continue;d++;if(res.result.winner==="ally")w++;}return (100*w/d).toFixed(0);}
function sweep(title,vals,make,mode){console.log(`\n## ${title}`);console.log("| policy | "+vals.join(" | ")+" |\n|---|"+vals.map(()=>"---").join("|")+"|");for(const p in POL)console.log(`| ${p} | `+vals.map(v=>run((i,r)=>make(v,i,r),p,mode)).join(" | ")+" |");}
for(const realm of [0,1])sweep(`Sword duel, realm ${realm}: A's footwork swept (others 0.5), opponent varied`,[0.3,0.5,0.6,0.7,0.8,0.9,1],(v,i,r)=>[dis("A","ally",flat(0.5,{footwork:v}),realm),dis("B","enemy",varied(r),realm)],"duel");
sweep(`Hunt, realm 3 vs a Great Beast: footwork swept (others 0.6)`,[0,0.3,0.5,0.7,0.9,1],(v,i)=>[dis("A","ally",flat(0.6,{footwork:v}),3),E.makeBeast(D.beasts[i%D.beasts.length],T,"enemy")],"hunt");
