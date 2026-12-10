"""Exercise actual framed TCP sockets: admission, isolation, abuse rejection and 10-room paced load."""
import argparse,asyncio,json,secrets,struct,sys,tempfile,time
from pathlib import Path
from relay import Relay,encode,read_packet,write_packet

ROOT=Path(__file__).resolve().parents[1]

def configuration(count):
    return {'admin':secrets.token_hex(32),'rooms':[{'id':f'room-{i}','tokens':{'1':secrets.token_hex(32),'2':secrets.token_hex(32)}} for i in range(count)]}

async def connect(port,row,slot,signature='fixture',token=None):
    reader,writer=await asyncio.open_connection('127.0.0.1',port)
    await write_packet(writer,{'t':'join','protocol':'bvn-relay-1','room':row['id'],'slot':slot,
                             'token':row['tokens'][str(slot)] if token is None else token,'signature':signature})
    return reader,writer

async def received(reader):return (await read_packet(reader,3))[0]

async def unit_cases():
    config=configuration(2);relay=Relay(config);server=await asyncio.start_server(relay.handle,'127.0.0.1',0)
    port=server.sockets[0].getsockname()[1];writers=[];cases=[]
    async def client(row,slot,**kwargs):
        r,w=await connect(port,row,slot,**kwargs);writers.append(w);return r,w
    async def rejection(row,slot,code,**kwargs):
        r,w=await client(row,slot,**kwargs);assert (await received(r))=={'t':'relay-error','code':code};assert await r.read()==b'';w.close();cases.append(code)
    try:
        row=config['rooms'][0];a=await client(row,1)
        await rejection(row,2,'room-auth',token='incorrect')
        await rejection(row,2,'room-auth',token='错误令牌')
        await rejection(row,1,'slot-occupied')
        await rejection(row,2,'signature-mismatch',signature='other-build')
        b=await client(row,2)
        row2=config['rooms'][1];c=await client(row2,1);d=await client(row2,2)
        for r,w in (a,b,c,d):assert (await received(r))['t']=='relay-ready'
        payload={'t':'inputs','data':[[0,8]],'ack':-1}
        await write_packet(a[1],payload);assert await received(b[0])==payload
        try:await asyncio.wait_for(c[0].read(1),.1);raise AssertionError('Cross-room packet leaked')
        except TimeoutError:cases.append('room-isolation')
        await write_packet(a[1],{'t':'inputs','data':[[0,4]],'ack':-1})
        assert (await received(a[0]))['code']=='input-conflict';assert await b[0].read()==b'';cases.extend(['input-conflict','peer-close-propagation'])
        await write_packet(c[1],{'t':'hello','slot':2,'signature':'fixture'})
        assert (await received(c[0]))['code']=='peer-identity';assert await d[0].read()==b'';cases.append('slot-spoof')
        await rejection(row,1,'room-closed')
        r,w=await asyncio.open_connection('127.0.0.1',port);writers.append(w);w.write(struct.pack('>I',65537));await w.drain()
        assert (await received(r))['code']=='invalid-length';cases.append('oversized-packet')
        r,w=await asyncio.open_connection('127.0.0.1',port);writers.append(w);w.write(encode(['invalid']));await w.drain()
        assert (await received(r))['code']=='invalid-object';cases.append('invalid-object')
    finally:
        for w in writers:w.close()
        server.close();await server.wait_closed();await asyncio.sleep(.05)
    assert not relay.writers
    return {'pass':True,'cases':cases,'stats':relay.report()}

async def load_test(seconds):
    config=configuration(10);tag=secrets.token_hex(8);work=ROOT/'build'/f'relay-load-{tag}';work.mkdir()
    cp=work/'config.json';cp.write_text(json.dumps(config),encoding='utf-8')
    ready=work/'ready.json';report=work/'server.json';process=None;writers=[];tasks=[]
    started=time.perf_counter();latencies=[];received_count=0;sent_count=0;bytes_sent=0
    try:
        process=await asyncio.create_subprocess_exec(sys.executable,str(ROOT/'server/relay.py'),'--config',str(cp),'--ready',str(ready),'--report',str(report),'--port','0','--duration','120')
        while not ready.is_file():
            if process.returncode is not None:raise RuntimeError('Relay exited during startup')
            await asyncio.sleep(.02)
        port=json.loads(ready.read_text())['port'];pairs=[]
        for row in config['rooms']:
            peers=[await connect(port,row,slot) for slot in (1,2)]
            for r,w in peers:writers.append(w);assert (await received(r))['t']=='relay-ready'
            pairs.append((row,peers))
        frames=int(seconds*60);started=time.perf_counter()
        async def consume(reader,room_id,source):
            nonlocal received_count
            for frame in range(frames):
                item=(await read_packet(reader,10))[0]
                assert item['probeRoom']==room_id and item['source']==source and item['data'][0][0]==frame
                latencies.append((time.perf_counter()-item['sentAt'])*1000);received_count+=1
        for row,peers in pairs:
            for slot in (1,2):tasks.append(asyncio.create_task(consume(peers[slot-1][0],row['id'],3-slot)))
        for frame in range(frames):
            await asyncio.sleep(max(0,started+frame/60-time.perf_counter()))
            for row,peers in pairs:
                for slot in (1,2):
                    data=[[f,8 if slot==1 else 4] for f in range(frame,max(-1,frame-3),-1)]
                    raw=encode({'t':'inputs','data':data,'ack':frame-1,'probeRoom':row['id'],'source':slot,'sentAt':time.perf_counter()})
                    peers[slot-1][1].write(raw);sent_count+=1;bytes_sent+=len(raw)
            await asyncio.gather(*(w.drain() for w in writers))
        await asyncio.wait_for(asyncio.gather(*tasks),15)
        elapsed=time.perf_counter()-started
        for w in writers:w.close()
        await asyncio.sleep(.1)
        r,w=await asyncio.open_connection('127.0.0.1',port)
        await write_packet(w,{'t':'shutdown','token':config['admin']});assert (await received(r))['t']=='shutdown-ok';w.close();await w.wait_closed()
        await asyncio.wait_for(process.wait(),10);assert process.returncode==0
        stats=json.loads(report.read_text(encoding='utf-8'));assert stats['paired']==stats['closedRooms']==10 and stats['accepted']==20
        assert stats['forwardedPackets']==sent_count==received_count and not stats['rejected'] and stats['remainingConnections']==0
        latencies.sort();result={'pass':True,'rooms':10,'clients':20,'pacedFPS':60,'framesPerClient':frames,'elapsedSeconds':elapsed,
            'sentPackets':sent_count,'receivedPackets':received_count,'applicationBytes':bytes_sent,'applicationEgressMbps':stats['egressBytes']*8/elapsed/1e6,
            'clientViaRelayMilliseconds':{'p50':latencies[int(len(latencies)*.5)],'p95':latencies[int(len(latencies)*.95)],'p99':latencies[int(len(latencies)*.99)],'max':max(latencies)},
            'server':stats,'scope':'20 Python protocol clients; loopback paced load, not 20 AIR game clients or cloud capacity acceptance'}
        return result
    finally:
        for task in tasks:
            if not task.done():task.cancel()
        for w in writers:w.close()
        if process and process.returncode is None:process.kill();await process.wait()
        cp.unlink(missing_ok=True)

async def main(args):
    result={'pass':True,'admission':await unit_cases(),'load':await load_test(args.seconds),'python':sys.version}
    if args.report: Path(args.report).write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({'pass':True,'security_cases':len(result['admission']['cases']),'load':result['load']},indent=2))

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--seconds',type=float,default=15);parser.add_argument('--report',type=Path);asyncio.run(main(parser.parse_args()))
