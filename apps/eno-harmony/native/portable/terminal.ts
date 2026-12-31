import {AnsiTerminalBuffer, encodeCtrlKey, TERMINAL_SHORTCUT_SEQUENCES} from '../../../mobile/src/remote-terminal/terminalBuffer';
import {classifyRemoteTerminalError} from '../../../mobile/src/remote-terminal/errorClassifier';
import {parseRemoteTerminalOpenReply, parseRemoteTerminalStatusReply, parseRemoteTerminalPingReply,
  parseRemoteTerminalReadReply, parseRemoteTerminalPushPayload, remoteTerminalPushDataChunks,
  REMOTE_TERMINAL_PING_INTERVAL_MS, REMOTE_TERMINAL_MAX_INPUT_BYTES} from '../../../../packages/device-link/src/remoteTerminal';
import {utf8} from '../../../../packages/agent-net/src/portableBytes';

export function shortcut(key:string) {
  return key.length===1 ? encodeCtrlKey(key)??'' : TERMINAL_SHORTCUT_SEQUENCES[key]??'';
}
export function terminal(invoke:(input:object)=>Promise<unknown>, changed:(frame:object)=>void, closedIdle:string) {
  const buffer=new AnsiTerminalBuffer();
  let sid='', generation='', cursor=0, target=0, phase='connecting', error='', title='', epoch=0;
  let replaying=false, tail=false, truncated=false, exit=null, pending=[], timer, resizeTimer;
  let cols=80, rows=24, shellPreference='auto';
  function publish(){
    const frame=buffer.snapshot();
    changed({phase,error,title,lines:frame.lines,truncated:truncated||frame.truncated,
      exit:exit?.signal||String(exit?.code??'')});
  }
  function stop(reason:string){
    ++epoch;
    buffer.resetInputMode();
    clearInterval(timer);
    clearTimeout(resizeTimer);
    pending=[]; replaying=false;
    phase='disconnected'; error=reason;
    publish();
  }
  function fail(e){
    const reason=classifyRemoteTerminalError(Object.assign(new Error([e.code,e.message].join(' ')),{code:e.code}));
    stop(['NOT_CONNECTED','DEVICE_OFFLINE','LINK_NOT_OPEN','INVOKE_TIMEOUT','PEER_RESET'].includes(e.code)?'offline':reason);
  }
  function append(chunk){
    if(chunk.seq<=cursor)return;
    buffer.append(chunk.data);
    cursor=chunk.seq;
  }
  function finish(){
    if(exit && !tail && cursor>=target && !pending.length){
      clearInterval(timer);
      phase='exited';
    }
    publish();
  }
  async function replay(){
    if(replaying||phase!=='running')return;
    replaying=true;
    const token=epoch;
    try{
      for(let i=0;i<64;i++){
        const before=cursor;
        const reply=parseRemoteTerminalReadReply(await invoke({op:'read',sessionId:sid,generation,cursor}));
        if(token!==epoch)return;
        if(!reply||reply.sessionId!==sid||reply.generation!==generation)throw Error('INVALID_RESPONSE');
        if(reply.resetRequired){buffer.resetAll();cursor=0}
        truncated ||= reply.truncated;
        for(const chunk of reply.chunks)append(chunk);
        cursor=Math.max(cursor,reply.cursor);
        if(reply.exit)exit=reply.exit;
        if(reply.hasMore){
          if(cursor<=before&&!reply.chunks.length)break;
          continue;
        }
        tail=false;
        const events=pending;
        pending=[];
        for(const ev of events)apply(ev);
        if(!tail&&cursor>=target&&!pending.length)break;
        if(cursor<=before&&!tail)break;
      }
      if(token===epoch)finish();
    } catch(e){if(token===epoch)fail(e)}
    finally{if(token===epoch)replaying=false}
  }
  function apply(ev){
    if(ev.type==='exit'){
      exit=ev.exit;
      if(ev.cursor===undefined)tail=true;
      target=Math.max(target,ev.cursor??0);
      return;
    }
    truncated ||= !!ev.truncated;
    const chunks=remoteTerminalPushDataChunks(ev);
    for(const chunk of chunks){
      target=Math.max(target,chunk.seq);
      if(chunk.seq>cursor+1){
        if(pending.length<256)pending.push(ev);
        return;
      }
      append(chunk);
    }
    if(!chunks.length)cursor=Math.max(cursor,ev.seq);
  }
  function push(raw:unknown){
    const p=parseRemoteTerminalPushPayload(raw);
    if(!p||p.sessionId!==sid||p.generation!==generation||phase!=='running')return;
    const ev=p.event;
    if(ev.type==='closed'){sid='';stop(ev.reason);return}
    if(replaying){
      if(pending.length<256)pending.push(ev);
      else if(ev.type==='exit')apply(ev);
      else target=Math.max(target,ev.seq);
      return;
    }
    apply(ev);
    if(cursor<target||tail)void replay();
    else finish();
  }
  async function ping(){
    const token=epoch;
    try{
      const p=parseRemoteTerminalPingReply(await invoke({op:'ping',sessionId:sid}));
      if(token!==epoch||!p||phase!=='running')return;
      target=Math.max(target,p.cursor??0);
      if(p.status==='exited'){exit=p.exit??{};if(p.cursor===undefined)tail=true}
      if(cursor<target||tail||pending.length)await replay();
      else if(!replaying&&exit)finish();
    }catch(e){if(token===epoch)fail(e)}
  }
  async function connect(shell:string,restart:boolean){
    const previous=!restart && (!!sid || error==='idle-timeout');
    shellPreference=shell;
    const token=++epoch;
    clearInterval(timer);
    replaying=false;pending=[];phase='connecting';error='';publish();
    try{
      if(!restart){
        const status=parseRemoteTerminalStatusReply(await invoke({op:'status'}));
        if(token!==epoch)return;
        if(!status)throw Error('INVALID_RESPONSE');
        if(!status.enabled){stop('disabled');return}
      }
      const result=parseRemoteTerminalOpenReply(await invoke(restart?{op:'restart',sessionId:sid,cols,rows}:
        {op:'open',...(sid?{sessionId:sid}:{}),...(shell==='auto'?{}:{shellPref:shell}),cols,rows}));
      if(!result)throw Error('INVALID_RESPONSE');
      if(token!==epoch){
        if(result.sessionId!==sid)await invoke({op:'close',sessionId:result.sessionId});
        return;
      }
      if(result.reattached && result.sessionId===sid && generation===result.generation){
        buffer.resetInputMode();
      }else{
        if(previous && !result.reattached){
          buffer.resetSessionState();
          buffer.append((buffer.hasContent()?'\r\n':'')+'— '+closedIdle+' —\r\n');
        }else buffer.resetAll();
        cursor=0;truncated=false;
      }
      sid=result.sessionId;generation=result.generation;
      title=result.shellDisplayName+' · '+result.cwd;
      buffer.setCols(result.cols);
      target=result.cursor;exit=result.status==='exited'?result.exit??{}:null;tail=false;
      phase='running';
      timer=setInterval(()=>void ping(),REMOTE_TERMINAL_PING_INTERVAL_MS);
      if(target>cursor)await replay();
      else finish();
    }catch(e){if(token===epoch)fail(e)}
  }
  async function operation(input:object){
    const token=epoch;
    try{await invoke(input)}catch(e){if(token===epoch)fail(e)}
  }
  return {
    push,connect,ping,
    inputEpoch(){return epoch},
    async sendDraft(text:string,key:string,secure:boolean,confirm:(preview:string)=>Promise<boolean>){
      if(phase!=='running')return false;
      const token=epoch;
      if(!key || /[\r\n]/.test(text)){
        text=text.replace(/(?:\x1b\[|\x9b)20[01]~/g,'').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]/g,'').replace(/\r?\n/g,'\r');
        if(!text && !key)return false;
        const bracketed=()=>buffer.bracketedPaste && !replaying && !pending.length && cursor>=target;
        if(text.includes('\r') && !bracketed()){
          const preview=text.replace(/\r/g,'\n');
          if(!await confirm(secure?preview.replace(/[^\n]/gu,'•'):preview) || token!==epoch)return false;
        }
        if(bracketed())text='\x1b[200~'+text+'\x1b[201~';
      }
      return this.write(text+key);
    },
    write(data:string){
      if(phase!=='running'||!data)return false;
      if(utf8(data).length>REMOTE_TERMINAL_MAX_INPUT_BYTES){error='too-large';publish();return false}
      error='';void operation({op:'write',sessionId:sid,data});return true;
    },
    resize(width:number,height:number){
      const c=Math.min(400,Math.max(1,Math.floor(width/9))),r=Math.min(200,Math.max(1,Math.floor(height/18)));
      if(c===cols&&r===rows)return;
      const columnsChanged=c!==cols;
      cols=c;rows=r;
      if(columnsChanged){buffer.setCols(cols);publish()}
      clearTimeout(resizeTimer);
      resizeTimer=setTimeout(()=>{if(phase==='running')void operation({op:'resize',sessionId:sid,cols,rows})},180);
    },
    clear(){buffer.clear();truncated=false;publish();this.write(shortcut('clear'))},
    disconnect(reason:string){if(phase==='running'||phase==='connecting')stop(reason)},
    resume(){if(phase==='running')void replay();else if(phase==='disconnected'&&sid&&error==='offline')void connect(shellPreference,false)},
    close(){
      const sessionId=sid;
      sid='';stop('closed');
      if(sessionId)void invoke({op:'close',sessionId}).catch(()=>{});
    }
  };
}
