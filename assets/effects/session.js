'use strict';
// Only signaling crosses the Flutter bridge. Pixels stay in this local origin.
const send = data => Mobile.postMessage(JSON.stringify(data));
const warn = code => send({event:'error',code});
const state = {allowed:false, settings:null, error:()=>warn('VISION')};
const local = document.querySelector('#local');
let stream, epoch=0, version=0, tx, rx, remote, room, publication, pendingAnswer;
const pending = new Map();
let serial=0;

function signal(type,body) {
  return new Promise((resolve,reject)=>{
    const id=++serial;
    pending.set(id,{resolve,reject});
    send({event:'signal',type,body,id});
  });
}

async function localSdp(peer,answer=false) {
  await peer.setLocalDescription(answer ? await peer.createAnswer() : await peer.createOffer());
  if(peer.iceGatheringState!=='complete') await new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>reject(new Error('ICE')),12000);
    peer.onicegatheringstatechange=()=>{
      if(peer.iceGatheringState==='complete'){clearTimeout(timeout);resolve();}
    };
  });
  return peer.localDescription.sdp;
}
function closeSender(){
  tx?.close(); tx=null; publication=null; pendingAnswer=null;
}
function closeReceiver(){
  rx?.close(); rx=null;
  if(remote){remote.srcObject=null;remote.remove();remote=null;}
}
function stop(){
  ++epoch;
  closeSender();
  effects.stop(stream);stream=null;
  local.srcObject=null;local.hidden=true;
}
function reset(){
  stop();closeReceiver();room=null;
  for(const p of pending.values())p.reject(new Error('closed'));
  pending.clear();
}
async function publish(){
  if(!room || !stream || tx)return;
  const peer=tx=new RTCPeerConnection({iceServers:room.iceServers});
  try{
    peer.addTransceiver(stream.getVideoTracks()[0],{direction:'sendonly',streams:[stream]});
    peer.onconnectionstatechange=()=>{
      if(peer===tx && peer.connectionState==='failed'){closeSender();warn('VIDEO');}
    };
    const sdp=await localSdp(peer);
    if(peer!==tx)return;
    const reply=await signal('VIDEO_PUBLISH',room.direct ? {direct:true,sdp} : {sdp});
    if(peer!==tx)return;
    publication=reply.transport;
    if(reply.direct){
      if(pendingAnswer?.publication===publication)await directAnswer(pendingAnswer);
    }else await peer.setRemoteDescription({type:'answer',sdp:reply.sdp});
    if(peer===tx && !reply.direct)send({event:'published'});
  }catch(_){if(tx===peer){closeSender();warn('VIDEO');}}
}
async function directAnswer(body){
  if(!tx)return;
  if(!publication){pendingAnswer=body;return;}
  if(publication===body.publication){
    const peer=tx;
    await peer.setRemoteDescription({type:'answer',sdp:body.sdp});
    if(peer===tx)send({event:'published'});
  }
}

// The compact video room subscribes to one other participant at a time.
async function receive(sources){
  if(!room)return;
  const source=Object.keys(sources).find(id=>id!==room.self);
  const pub=source && sources[source];
  if(rx && rx.pub===pub)return;
  const old=rx?.transport;
  closeReceiver();
  if(old && !room.direct)signal('VIDEO_UNSUBSCRIBE',{transports:[old]}).catch(()=>{});
  if(!pub)return;
  const direct=room.direct;
  const peer=rx=new RTCPeerConnection({iceServers:room.iceServers});
  peer.pub=pub;
  peer.ontrack=event=>{
    if(peer!==rx){event.track.stop();return;}
    remote=document.createElement('video');
    remote.autoplay=remote.muted=remote.playsInline=true;
    remote.srcObject=new MediaStream([event.track]);
    document.querySelector('main').append(remote);
  };
  try{
    if(!direct)peer.addTransceiver('video',{direction:'recvonly'});
    const sdp=direct?'direct':await localSdp(peer);
    if(peer!==rx)return;
    const reply=await signal('VIDEO_SUBSCRIBE',{source,publication:pub,sdp,layer:'high'});
    if(peer!==rx)return;
    peer.transport=reply.transport;
    await peer.setRemoteDescription({type:direct?'offer':'answer',sdp:reply.sdp});
    if(direct){
      const answer=await localSdp(peer,true);
      if(peer===rx)await signal('DIRECT_ANSWER',{publication:pub,sdp:answer});
    }
  }catch(_){if(peer===rx){closeReceiver();warn('RECEIVE');}}
}
async function capture(front){
  stop();
  const token=epoch;
  let raw;
  try{
    raw=await navigator.mediaDevices.getUserMedia({audio:false,video:{
      facingMode:{ideal:front?'user':'environment'},width:{ideal:640},height:{ideal:480},frameRate:{ideal:24}}});
    if(token!==epoch){raw.getTracks().forEach(t=>t.stop());return;}
    const output=await effects.camera(raw,state);
    if(token!==epoch){effects.stop(output);return;}
    stream=output;
    output.getVideoTracks()[0].onended=()=>{if(stream===output){stop();warn('CAMERA');}};
    local.hidden=false;
    local.style.transform=front?'scaleX(-1)':'';
    local.srcObject=output;
    await local.play();
    if(token===epoch){send({event:'camera'});await publish();}
  }catch(_){
    raw?.getTracks().forEach(t=>t.stop());
    if(token===epoch){stop();warn('CAMERA');}
  }
}
async function dispatch({op,data}){
  switch(op){
    case 'recipe': {
      const v=++version;
      let config;
      try {config=await effects.recipe(data);}
      catch(e){if(v===version)throw e;return;}
      if(v===version){state.settings=config;send({event:'configured'});}
      break;
    }
    case 'allowed': state.allowed=data; break;
    case 'start': return capture(data);
    case 'stop': return stop();
    case 'reset': return reset();
    case 'join': room=data;return publish();
    case 'sources': return receive(data);
    case 'answer': return directAnswer(data);
    case 'reply': {
      const p=pending.get(data.id);
      pending.delete(data.id);
      if(p)data.ok?p.resolve(data.body):p.reject(new Error('signal'));
      break;
    }
  }
}
window.command = msg => { dispatch(msg).catch(()=>warn(msg.op==='recipe'?'RECIPE':'VIDEO')); };
window.addEventListener('pagehide',reset);
send({event:'ready'});
