import test from 'node:test';
import assert from 'node:assert/strict';
import {CameraSelector,FRONT,REAR,BFL,FRESH_MS} from './camera-selector.mjs';
const live=(c,s=1,g='9007199254740993',now=0,age=0)=>c.observe({serial:s,generation:g,available:true,ageMs:age},now);
const lost=(c,s=2,now=1)=>c.observe({serial:s,generation:'0',available:false,ageMs:-1},now);
const select=(c,target,now=0)=>{const m=c.press(now);assert.equal(m.kind,'menu');return c.choose(target,m.token,now);};
const finish=(c,p,now=0)=>{assert.equal(p.kind,'switch');assert.equal(c.permitCommit(p.id,now),true);return c.settle(p.id,true,now);};
const selected=({muted=false}={})=>{const c=new CameraSelector({muted});live(c);finish(c,select(c,BFL));return c;};
test('two internals toggle both directions; no BFL',()=>{const c=new CameraSelector({muted:false});let p=c.press(0);assert.equal(p.target,REAR);finish(c,p);p=c.press(1);assert.equal(p.target,FRONT);finish(c,p,1);assert.equal(c.active,FRONT);assert.equal(c.maySendBfl,false);});
test('three explicit choices, appearance never auto selects',()=>{const c=new CameraSelector({muted:false});live(c);const m=c.press(0);assert.deepEqual(m.options,[FRONT,REAR,BFL]);assert.equal(c.active,FRONT);assert.equal(c.maySendBfl,false);c.cancel(m.token);assert.equal(c.choose(BFL,m.token,0).kind,'none');});
test('BFL only after confirmed switch',()=>{const c=new CameraSelector({muted:false});live(c);const p=select(c,BFL);assert.equal(c.maySendBfl,false);finish(c,p);assert.equal(c.active,BFL);assert.equal(c.maySendBfl,true);});
test('loss restores previous internal, reconnection never selects BFL',()=>{const c=new CameraSelector({active:REAR,muted:false});live(c);finish(c,select(c,BFL));const p=lost(c);assert.equal(c.maySendBfl,false);assert.equal(p.target,REAR);live(c,3,'9007199254740994',2);finish(c,p,2);assert.equal(c.active,REAR);assert.equal(c.maySendBfl,false);});
test('muted selection and fallback remain muted',()=>{const c=selected({muted:true});assert.equal(c.maySendBfl,false);const p=lost(c);assert.equal(p.muted,true);finish(c,p,1);assert.equal(c.muted,true);assert.equal(c.active,FRONT);});
test('mute during pending switch is authoritative',()=>{const c=new CameraSelector({muted:false});live(c);const p=select(c,BFL);c.setMuted(true,1);finish(c,p,2);assert.equal(c.muted,true);assert.equal(c.maySendBfl,false);c.setMuted(false,3);assert.equal(c.maySendBfl,true);});
test('loss while BFL switch pending revokes commit; recovery serialized',()=>{const c=new CameraSelector({muted:false});live(c);const p=select(c,BFL);assert.equal(lost(c).kind,'none');assert.equal(c.permitCommit(p.id,1),false);live(c,3,'9007199254740994',2);assert.equal(c.press(2).kind,'none');const f=c.settle(p.id,true,2);assert.equal(f.reason,'fallback');assert.equal(f.target,FRONT);assert.equal(c.maySendBfl,false);finish(c,f,3);});
test('generation replacement while BFL selected requires explicit consent again',()=>{const c=selected();const p=live(c,2,'9007199254740994',1);assert.equal(p.target,FRONT);assert.equal(c.maySendBfl,false);finish(c,p,1);assert.equal(c.press(1).kind,'menu');});
test('staleness at threshold and recovery',()=>{const c=selected();assert.equal(c.tick(FRESH_MS).kind,'none');const p=c.tick(FRESH_MS+1);assert.equal(p.target,FRONT);assert.equal(c.maySendBfl,false);finish(c,p,FRESH_MS+1);});
test('stale menu token rejected after loss and reacquisition same generation',()=>{const c=new CameraSelector();live(c);const m=c.press(0);lost(c);live(c,3,'9007199254740993',2);assert.equal(c.choose(BFL,m.token,2).kind,'none');});
test('old observations and duplicate ACK do not undo current state',()=>{const c=selected();assert.equal(lost(c,0,1).kind,'none');assert.equal(c.maySendBfl,true);assert.equal(c.settle(0,true,1).kind,'none');assert.equal(c.active,BFL);});
test('double tap while busy is rejected',()=>{const c=new CameraSelector();const p=c.press(0);assert.equal(c.press(0).kind,'none');assert.equal(c.pending.id,p.id);finish(c,p);});
test('failed BFL switch fails closed and tries internal once',()=>{const c=new CameraSelector({muted:false});live(c);const p=select(c,BFL);const f=c.settle(p.id,false,1);assert.equal(f.reason,'fallback');assert.equal(c.active,null);assert.equal(c.maySendBfl,false);assert.equal(c.settle(f.id,false,2).kind,'none');assert.equal(c.tick(3).kind,'none');assert.ok(c.fault);});
test('switch away from BFL gates immediately even before ACK',()=>{const c=selected();const p=select(c,REAR);assert.equal(c.maySendBfl,false);finish(c,p);assert.equal(c.active,REAR);});
test('end invalidates pending permission and ignores late result',()=>{const c=new CameraSelector({muted:false});live(c);const p=select(c,BFL);c.end();assert.equal(c.permitCommit(p.id,1),false);c.settle(p.id,true,1);assert.equal(c.active,null);assert.equal(c.maySendBfl,false);assert.equal(c.press(2).kind,'none');});
test('bad metadata unavailable; no internal fallback reports fault',()=>{const c=new CameraSelector({internals:[],active:null,muted:false});live(c,1,'bad');assert.deepEqual(c.available,[]);live(c,2,'1',1,-1);assert.equal(c.live,false);live(c,3,'1',2);finish(c,select(c,BFL,2),2);assert.equal(lost(c,4,3).kind,'none');assert.equal(c.active,null);assert.equal(c.maySendBfl,false);assert.ok(c.fault);});
test('one internal does not toggle to BFL without explicit choice',()=>{const c=new CameraSelector({internals:[FRONT]});assert.equal(c.press(0).kind,'none');live(c);assert.deepEqual(c.press(0).options,[FRONT,BFL]);});
test('large generation strings not rounded, invalid ages and clocks rejected',()=>{const c=new CameraSelector();live(c,1,'9007199254740993');assert.equal(c.latest.generation,'9007199254740993');live(c,2,'9007199254740994',2,Infinity);assert.equal(c.live,false);assert.throws(()=>c.tick(1));});
// Deterministic stress: random-like event interleavings, assert core gate invariants.
test('10000 deterministic interleavings preserve privacy and one operation',()=>{
  let seed=314159; const rnd=n=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return Math.floor(seed/4294967296*n);};
  const c=new CameraSelector({muted:false}); let now=0,s=0,g=100,menu=null;
  for(let i=0;i<10000;i++){
    now+=rnd(700);let out;
    switch(rnd(8)){
      case 0:out=live(c,++s,String(g),now,rnd(2500));break;
      case 1:out=lost(c,++s,now);g++;break;
      case 2:out=c.press(now);if(out.kind==='menu')menu=out;break;
      case 3:out=c.choose([FRONT,REAR,BFL][rnd(3)],menu?.token,now);break;
      case 4:out=c.setMuted(rnd(2)===1,now);break;
      case 5:out=c.tick(now);break;
      case 6:if(c.pending)out=c.settle(c.pending.id,rnd(5)!==0,now);else out=c.tick(now);break;
      case 7:out=c.settle(-1,true,now);break;
    }
    if(out?.kind==='switch')assert.equal(c.pending.id,out.id);
    if(c.maySendBfl){assert.equal(c.active,BFL);assert.equal(c.muted,false);assert.equal(c.pending,null);assert.equal(c.live,true);assert.equal(c.consent,c.latest.generation);assert.ok(now-c.latest.frameAt<=FRESH_MS);}
    if(c.muted||!c.live||c.pending)assert.equal(c.maySendBfl,false);
  }
});
