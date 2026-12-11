// A5-A6-PREP-01: isolated deterministic policy. No Android, React or WebRTC imports.
// All methods run on ONE serialized coordinator. Native must independently enforce
// the same per-frame gate. A command is not an instruction to unmute.
export const FRONT = 'front', REAR = 'rear', BFL = 'bfl';
export const FRESH_MS = 2000;
const isInternal = s => s === FRONT || s === REAR;
const none = reason => ({ kind: 'none', reason });
export class CameraSelector {
  constructor({internals=[FRONT,REAR], active=FRONT, muted=true, now=0}={}) {
    if (!Array.isArray(internals) || internals.some(x=>!isInternal(x))) throw new Error('invalid internals');
    if (active !== null && !internals.includes(active)) throw new Error('initial source must be internal or null');
    this.internals=[...new Set(internals)]; this.active=active;
    this.lastInternal=active || this.internals[0] || null;
    this.muted=Boolean(muted); this.now=now; this.latest=null; this.live=false;
    this.availabilityEpoch=0; this.observation=-1; this.serial=0; this.menu=null;
    this.consent=null; this.pending=null; this.fallback=false; this.ended=false;
    this.fault=null;
  }
  get available() {return [...this.internals,...(this.live?[BFL]:[])];}
  get maySendBfl() {
    return !this.ended && !this.muted && !this.fault && !this.pending && this.live &&
      this.active===BFL && this.consent!==null && this.consent===this.latest?.generation;
  }
  snapshot() {return {active:this.active,muted:this.muted,available:this.available,
    live:this.live,pending:this.pending&&{...this.pending},maySendBfl:this.maySendBfl,
    ended:this.ended,fault:this.fault};}
  _revoke() {
    this.consent=null; this.menu=null;
    if(this.active===BFL || this.pending?.target===BFL) this.fallback=true;
  }
  _clock(now) {
    if (!Number.isFinite(now) || now<this.now) throw new Error('non-monotonic clock');
    this.now=now;
    if(this.live && (!this.latest || now-this.latest.frameAt>FRESH_MS)) {
      this.live=false; this.availabilityEpoch++; this._revoke();
    }
  }
  // serial is strictly increasing for a single call observer. generation is an opaque
  // decimal STRING from native (not a JS Number). ageMs is native age at observation.
  // A new generation is never consent. Never pass image content through this API.
  observe({serial,generation,available,ageMs},now) {
    this._clock(now);
    if(this.ended) return none('ended');
    if(!Number.isSafeInteger(serial)||serial<0||serial<=this.observation) return this._drain();
    this.observation=serial;
    const genOK=typeof generation==='string' && /^[1-9][0-9]*$/.test(generation);
    const valid=available===true && genOK && Number.isFinite(ageMs) && ageMs>=0 && ageMs<=FRESH_MS;
    const changed=valid && this.latest?.generation!==generation;
    if(changed || valid!==this.live) {this.availabilityEpoch++;this._revoke();}
    this.live=valid;
    this.latest=valid?{generation,frameAt:now-ageMs}:null;
    return this._drain();
  }
  tick(now) {this._clock(now);return this._drain();}
  // Only authoritative host mute events, including moderation/background. No toggle
  // or switch calls this with false. Native also closes the gate synchronously.
  setMuted(muted,now) {this._clock(now);this.muted=Boolean(muted);return this._drain();}
  press(now) {
    this._clock(now);
    const fallback=this._drain(); if(fallback.kind!=='none') return fallback;
    if(this.ended||this.pending) return none('busy/ended');
    if(this.live) {
      const token=++this.serial;
      this.menu={token,epoch:this.availabilityEpoch,generation:this.latest.generation};
      return {kind:'menu',token,options:this.available,selected:this.active};
    }
    this.menu=null;
    if(this.internals.length===0) return none('no internal camera');
    const target=this.internals.find(x=>x!==this.active);
    return target?this._request(target,'explicit-internal'):none('one camera');
  }
  choose(target,token,now) {
    this._clock(now);
    const fallback=this._drain(); if(fallback.kind!=='none') return fallback;
    if(this.ended||this.pending||!this.menu||this.menu.token!==token||
        this.menu.epoch!==this.availabilityEpoch||!this.available.includes(target)) return none('stale/invalid menu');
    this.menu=null;
    if(target===BFL) this.consent=this.latest.generation;
    else this.consent=null;
    if(target===this.active && !this.fault) return none('already selected');
    return this._request(target,'explicit-choice');
  }
  cancel(token) {if(this.menu?.token===token)this.menu=null;}
  _request(target,reason) {
    if(this.pending||this.ended) return none('busy/ended');
    this.menu=null;
    this.pending={id:++this.serial,target,generation:target===BFL?this.consent:null,reason};
    return {kind:'switch',...this.pending,muted:this.muted};
  }
  // Driver must use this check before enabling a staged BFL source. A switch can
  // prepare/replace tracks only with outbound video gated, including during await.
  // For an internal camera, the same authoritative mute must be preserved.
  permitCommit(id,now) {
    this._clock(now);
    const p=this.pending;
    return Boolean(!this.ended && p?.id===id && (p.target!==BFL ||
      (this.live && p.generation===this.latest?.generation && p.generation===this.consent && !this.fallback)));
  }
  // ACK only after native operation and cleanup have settled; never just a timeout.
  // On failure or uncertain partial replacement, driver keeps output gated and
  // disposes staged track. A stale ACK never grants consent.
  settle(id,ok,now) {
    this._clock(now);
    if(this.pending?.id!==id) return none('stale ack');
    const p=this.pending; const allowed=this.permitCommit(id,now);this.pending=null;
    if(this.ended) {this.active=null;return none('ended');}
    if(ok===true && allowed) {
      this.active=p.target;this.fault=null;
      if(isInternal(p.target)) {this.lastInternal=p.target;this.consent=null;this.fallback=false;}
    } else {
      this.active=null; this.consent=null;this.fault='switch failed or revoked';
      if(p.target===BFL) this.fallback=true;
      else this.fallback=false; // failed internal fallback is terminal, no retry loop
    }
    return this._drain();
  }
  _drain() {
    if(this.ended||this.pending||!this.fallback)return none('idle/busy');
    this.fallback=false;
    const target=this.internals.includes(this.lastInternal)?this.lastInternal:this.internals[0];
    if(!target){this.active=null;this.fault='no internal fallback';return none('no fallback');}
    return this._request(target,'fallback');
  }
  end() {this.ended=true;this.consent=null;this.menu=null;this.fallback=false;this.active=null;this.live=false;}
}
