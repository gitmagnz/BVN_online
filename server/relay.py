"""Bounded, authenticated localhost relay prototype for two outbound AIR clients per room.

The standalone executable binds only to loopback. cloud_relay.py supplies the public TLS
listener; this core validates and forwards inputs without simulating or overriding game state.
"""
from __future__ import annotations
import argparse,asyncio,hashlib,hmac,json,math,struct,time
from dataclasses import dataclass,field
from pathlib import Path

MAX_PACKET=65536
SOURCE_SHA256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
class Reject(Exception): pass

def encode(message):
    body=json.dumps(message,separators=(',',':'),ensure_ascii=False).encode('utf-8')
    if len(body)>MAX_PACKET:raise Reject('packet-too-large')
    return struct.pack('>I',len(body))+body

async def read_packet(reader,timeout=15):
    header=await asyncio.wait_for(reader.readexactly(4),timeout)
    size=struct.unpack('>I',header)[0]
    if not 2<=size<=MAX_PACKET:raise Reject('invalid-length')
    body=await asyncio.wait_for(reader.readexactly(size),timeout)
    try:message=json.loads(body)
    except (ValueError,UnicodeError):raise Reject('invalid-json')
    if not isinstance(message,dict):raise Reject('invalid-object')
    return message,header+body

async def write_packet(writer,message):
    writer.write(encode(message));await asyncio.wait_for(writer.drain(),2)

def integer(value,low,high):return type(value) is int and low<=value<=high

@dataclass
class Room:
    id:str
    tokens:dict
    peers:dict=field(default_factory=dict)
    inputs:dict=field(default_factory=lambda:{1:{},2:{}})
    high:dict=field(default_factory=lambda:{1:-1,2:-1})
    ready:asyncio.Event=field(default_factory=asyncio.Event)
    signature:str|None=None
    closed:bool=False
    action_mask:int=28

class Relay:
    def __init__(self,configuration):
        rows=configuration['rooms'];assert 0<len(rows)<=10
        self.rooms={row['id']:Room(row['id'],row['tokens']) for row in rows};assert len(self.rooms)==len(rows)
        for room in self.rooms.values():
            assert set(room.tokens)=={'1','2'} and all(isinstance(t,str) and len(t)>=32 for t in room.tokens.values())
        self.admin=configuration['admin'];assert isinstance(self.admin,str) and len(self.admin)>=32
        self.reusable=configuration.get('reusableRooms',False)
        self.allow_shutdown=configuration.get('allowRemoteShutdown',True)
        self.max_connections=configuration.get('maxConnections',64)
        self.pair_timeout=configuration.get('pairTimeout',10)
        self.shutdown=asyncio.Event();self.writers=set();self.started=time.perf_counter();self.cpu=time.process_time();self.latencies=[]
        self.stats={'accepted':0,'paired':0,'closedRooms':0,'rejected':{},'forwardedPackets':0,'ingressBytes':0,'egressBytes':0,'roomPackets':{}}

    def validate(self,room,slot,message):
        kind=message.get('t')
        if kind=='hello':
            if message.get('slot')!=slot or message.get('signature')!=room.signature:raise Reject('peer-identity')
        elif kind=='inputs':
            records=message.get('data')
            if not isinstance(records,list) or not 1<=len(records)<=3 or not integer(message.get('ack'),-1,2**31-1):raise Reject('input-format')
            staged={};high=room.high[slot]
            for record in records:
                if not isinstance(record,list) or len(record)!=2:raise Reject('input-format')
                frame,mask=record
                if not integer(frame,0,2**31-1) or not integer(mask,0,room.action_mask) or mask&~room.action_mask:raise Reject('input-range')
                if frame>high+128 or frame<high-256:raise Reject('input-window')
                previous=staged.get(frame,room.inputs[slot].get(frame))
                if previous is not None and previous!=mask:raise Reject('input-conflict')
                staged[frame]=mask
            room.inputs[slot].update(staged);room.high[slot]=max(high,*staged)
            floor=room.high[slot]-256
            room.inputs[slot]={f:m for f,m in room.inputs[slot].items() if f>=floor}
        elif kind=='check':
            if not integer(message.get('frame'),0,2**31-1) or not isinstance(message.get('state'),str):raise Reject('checkpoint-format')
        elif kind=='raster':
            values=message.get('hashes')
            if not isinstance(values,list) or len(values)!=2 or not all(isinstance(v,str) and len(v)==8 for v in values):raise Reject('raster-format')
        elif kind in ('ping','pong'):
            if not integer(message.get('stamp'),0,2**31-1):raise Reject('ping-format')
        elif kind=='leave':
            if not integer(message.get('frame'),0,2**31-1) or message.get('code')!='user-exit':raise Reject('leave-format')
        elif kind=='battle-round':
            if room.action_mask!=4095 or not integer(message.get('round'),1,100000) or not integer(message.get('head'),0,2**31-1) or not integer(message.get('end'),0,message.get('head',-1)):raise Reject('battle-round-format')
            state=message.get('state')
            if not isinstance(state,str) or not state.startswith('z:') or not 4<=len(state)<=60002:raise Reject('battle-state-format')
        elif kind=='battle-start':
            wins=message.get('wins')
            if room.action_mask!=4095 or not integer(message.get('round'),1,100000) or not integer(message.get('base'),0,2**31-1) or not isinstance(wins,list) or len(wins)!=2 or not all(integer(v,0,3) for v in wins):raise Reject('battle-start-format')
        elif kind=='battle-select':
            import re
            fighters=message.get('fighters');mode=message.get('mode')
            if room.action_mask!=4095 or message.get('slot')!=slot or mode not in ('1v1','3v3') or not isinstance(fighters,list) or len(fighters)!=(3 if mode=='3v3' else 1) or type(message.get('ready')) is not bool:raise Reject('battle-selection-format')
            values=fighters+[message.get('assist'),message.get('map')]
            if not all(isinstance(v,str) and 1<=len(v)<=128 and len(v.encode('utf-8'))<=512 and not any(ord(c)<32 or c in '/\\' for c in v) for v in values) or not integer(message.get('roundTime'),-1,180) or message['roundTime'] not in (-1,99,180):raise Reject('battle-selection-values')
        elif kind=='battle-next':
            if room.action_mask!=4095 or not integer(message.get('round'),1,100000):raise Reject('battle-next-format')
        elif kind=='battle-rematch':
            if room.action_mask!=4095 or not integer(message.get('round'),1,100000):raise Reject('battle-rematch-format')
        elif kind!='ready':raise Reject('unknown-message')

    async def handle(self,reader,writer):
        if len(self.writers)>=self.max_connections:
            writer.close()
            return
        self.writers.add(writer);room=None;slot=None
        try:
            message,_=await read_packet(reader,5)
            if message.get('t')=='shutdown':
                if not self.allow_shutdown:raise Reject('admin-disabled')
                if not isinstance(message.get('token'),str) or not hmac.compare_digest(message['token'].encode(),self.admin.encode()):raise Reject('admin-auth')
                await write_packet(writer,{'t':'shutdown-ok'});self.shutdown.set();return
            slot=message.get('slot');room_id=message.get('room');token=message.get('token')
            if message.get('t')!='join' or message.get('protocol')!='bvn-relay-1' or not integer(slot,1,2):raise Reject('join-format')
            candidate=self.rooms.get(room_id) if isinstance(room_id,str) else None
            if candidate is None or not isinstance(token,str) or not hmac.compare_digest(candidate.tokens[str(slot)].encode(),token.encode()):raise Reject('room-auth')
            if candidate.closed:
                if not self.reusable:raise Reject('room-closed')
                candidate=Room(candidate.id,candidate.tokens)
                self.rooms[candidate.id]=candidate
            if slot in candidate.peers:raise Reject('slot-occupied')
            signature=message.get('signature')
            if not isinstance(signature,str) or not 1<=len(signature)<=4096:raise Reject('signature-format')
            if candidate.signature is not None and candidate.signature!=signature:raise Reject('signature-mismatch')
            room=candidate;room.signature=signature
            try:metadata=json.loads(signature)
            except (ValueError,TypeError):metadata={}
            room.action_mask=4095 if isinstance(metadata,dict) and metadata.get('protocol') in ('bvn-cloud-combat-1','bvn-cloud-combat-2') else 28
            room.peers[slot]=writer;self.stats['accepted']+=1
            if len(room.peers)==2:
                self.stats['paired']+=1
                for peer in room.peers.values():await write_packet(peer,{'t':'relay-ready','room':room.id})
                room.ready.set()
            await asyncio.wait_for(room.ready.wait(),self.pair_timeout)
            credit=512.0;bytes_credit=262144.0;last=time.perf_counter()
            while not room.closed:
                message,raw=await read_packet(reader)
                now=time.perf_counter();elapsed=now-last;last=now
                credit=min(512.0,credit+elapsed*256)-1;bytes_credit=min(262144.0,bytes_credit+elapsed*131072)-len(raw)
                if credit<0 or bytes_credit<0:raise Reject('rate-limit')
                self.validate(room,slot,message)
                peer=room.peers[3-slot]
                if peer.transport.get_write_buffer_size()>262144:raise Reject('slow-consumer')
                peer.write(raw);await asyncio.wait_for(peer.drain(),2)
                self.stats['forwardedPackets']+=1;self.stats['ingressBytes']+=len(raw);self.stats['egressBytes']+=len(raw)
                self.stats['roomPackets'][room.id]=self.stats['roomPackets'].get(room.id,0)+1
                if len(self.latencies)<60000:self.latencies.append((time.perf_counter()-now)*1000)
        except Reject as error:
            code=str(error);self.stats['rejected'][code]=self.stats['rejected'].get(code,0)+1
            try:await write_packet(writer,{'t':'relay-error','code':code})
            except (OSError,TimeoutError,ConnectionError):pass
        except (asyncio.IncompleteReadError,OSError,TimeoutError,ConnectionError):pass
        finally:
            if room is not None and room.peers.get(slot) is writer and not room.closed:
                room.closed=True;room.ready.set();self.stats['closedRooms']+=1
                for peer in room.peers.values():peer.close()
            writer.close();self.writers.discard(writer)
            try:await writer.wait_closed()
            except (OSError,ConnectionError):pass

    def report(self):
        samples=sorted(self.latencies)
        return dict(self.stats,scope='localhost TCP prototype; two outbound clients; not public deployment',
            sourceSha256=SOURCE_SHA256,
            durationSeconds=time.perf_counter()-self.started,cpuSeconds=time.process_time()-self.cpu,
            forwardingMilliseconds={'p50':samples[int(len(samples)*.5)] if samples else None,
                'p95':samples[min(len(samples)-1,int(len(samples)*.95))] if samples else None,'max':max(samples,default=0)},
            remainingConnections=len(self.writers),retainedInputRecords=sum(len(v) for r in self.rooms.values() for v in r.inputs.values()))

async def serve(args):
    if args.bind!='127.0.0.1':raise ValueError('Prototype is restricted to loopback; public TLS transport is not implemented')
    relay=Relay(json.loads(args.config.read_text(encoding='utf-8-sig')))
    server=await asyncio.start_server(relay.handle,args.bind,args.port,limit=MAX_PACKET+4)
    args.ready.write_text(json.dumps({'ready':True,'port':server.sockets[0].getsockname()[1]}),encoding='utf-8')
    try:await asyncio.wait_for(relay.shutdown.wait(),args.duration)
    except TimeoutError:pass
    finally:
        server.close();await server.wait_closed()
        for writer in list(relay.writers):writer.close()
        for _ in range(20):
            if not relay.writers:break
            await asyncio.sleep(.01)
        args.report.write_text(json.dumps(relay.report(),indent=2),encoding='utf-8')

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--config',type=Path,required=True);parser.add_argument('--report',type=Path,required=True)
    parser.add_argument('--ready',type=Path,required=True);parser.add_argument('--port',type=int,default=39410);parser.add_argument('--bind',default='127.0.0.1');parser.add_argument('--duration',type=float,default=300)
    asyncio.run(serve(parser.parse_args()))
