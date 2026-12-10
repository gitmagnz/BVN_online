"""Private beta game-input endpoint: TLS only, bounded rooms, no remote admin API.

This relays R3 practice and R4 combat semantic inputs and confirmed round messages.
Combat simulation, rollback and final-state comparison remain in the clients.
Private keys and room tokens live outside the immutable source release.
"""
from __future__ import annotations
import argparse, asyncio, json, os, signal, ssl
from pathlib import Path
from relay import MAX_PACKET, Relay


def tls_context(cert: Path, key: Path):
    context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version=ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(cert,key)
    context.options |= ssl.OP_NO_COMPRESSION
    return context


def save_report(path, relay, port):
    report=relay.report()
    report.update(scope='TLS input relay for R3 practice and R4 rollback combat; gameplay evidence is recorded by clients',
                  transport='TLS 1.2+',port=port,pid=os.getpid())
    temporary=path.with_suffix('.tmp')
    temporary.write_text(json.dumps(report,indent=2),encoding='utf-8')
    temporary.replace(path)


async def serve(args):
    configuration=json.loads(args.config.read_text(encoding='utf-8'))
    configuration.update(reusableRooms=True,allowRemoteShutdown=False,maxConnections=48,pairTimeout=45)
    relay=Relay(configuration)
    context=tls_context(args.cert,args.key)
    server=await asyncio.start_server(relay.handle,args.bind,args.port,ssl=context,
                ssl_handshake_timeout=5,ssl_shutdown_timeout=2,limit=MAX_PACKET+4,backlog=64)
    loop=asyncio.get_running_loop()
    for kind in (signal.SIGTERM,signal.SIGINT):
        try:loop.add_signal_handler(kind,relay.shutdown.set)
        except NotImplementedError:pass
    print(json.dumps({'event':'ready','port':args.port,'rooms':len(relay.rooms),'tlsMinimum':'1.2'}),flush=True)
    try:
        while not relay.shutdown.is_set():
            save_report(args.report,relay,args.port)
            try:await asyncio.wait_for(relay.shutdown.wait(),5)
            except TimeoutError:pass
    finally:
        server.close();await server.wait_closed()
        for writer in list(relay.writers):writer.close()
        for _ in range(50):
            if not relay.writers:break
            await asyncio.sleep(.05)
        save_report(args.report,relay,args.port)
        print(json.dumps({'event':'stopped','remainingConnections':len(relay.writers)}),flush=True)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--config',type=Path,required=True)
    parser.add_argument('--cert',type=Path,required=True)
    parser.add_argument('--key',type=Path,required=True)
    parser.add_argument('--report',type=Path,required=True)
    parser.add_argument('--bind',default='127.0.0.1')
    parser.add_argument('--port',type=int,default=39443)
    asyncio.run(serve(parser.parse_args()))
