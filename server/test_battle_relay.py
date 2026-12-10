"""Real TCP exercise of combat admission, semantic inputs, round control and legacy isolation."""
import asyncio,json
from relay import Relay,read_packet,write_packet
from test_relay import configuration

async def main():
    config=configuration(4);relay=Relay(config);server=await asyncio.start_server(relay.handle,'127.0.0.1',0)
    port=server.sockets[0].getsockname()[1];writers=[];cases=[]
    async def pair(index,battle):
        room=config['rooms'][index];peers=[]
        for slot in (1,2):
            r,w=await asyncio.open_connection('127.0.0.1',port);writers.append(w);peers.append((r,w))
            signature=json.dumps({'protocol':'bvn-cloud-combat-2' if battle==2 else 'bvn-cloud-combat-1'}) if battle else 'legacy-r3'
            await write_packet(w,dict(t='join',protocol='bvn-relay-1',room=room['id'],slot=slot,token=room['tokens'][str(slot)],signature=signature))
        for r,w in peers:assert (await read_packet(r,3))[0]['t']=='relay-ready'
        return peers
    try:
        a,b=await pair(0,True)
        for frame,mask in enumerate((1,2,32,64,128,256,512,1024,2048,4095)):
            packet=dict(t='inputs',ack=-1,data=[[frame,mask]])
            await write_packet(a[1],packet);assert (await read_packet(b[0],3))[0]==packet
        cases.append('all-semantic-combat-actions-forwarded')
        packet=dict(t='battle-round',round=1,head=10,end=10,state='z:789c030000000001')
        await write_packet(a[1],packet);assert (await read_packet(b[0],3))[0]==packet
        packet=dict(t='battle-start',round=2,base=22,wins=[1,0])
        await write_packet(a[1],packet);assert (await read_packet(b[0],3))[0]==packet;cases.append('round-completion-and-next-round-forwarded')
        await write_packet(a[1],dict(t='inputs',ack=-1,data=[[9,0]]));assert (await read_packet(a[0],3))[0]['code']=='input-conflict';cases.append('confirmed-input-conflict-rejected')
        a,b=await pair(1,False)
        await write_packet(a[1],dict(t='inputs',ack=-1,data=[[0,256]]));assert (await read_packet(a[0],3))[0]['code']=='input-range';cases.append('legacy-r3-action-boundary-preserved')
        a,b=await pair(2,True)
        await write_packet(a[1],dict(t='battle-start',round=True,base=12,wins=[1,0]));assert (await read_packet(a[0],3))[0]['code']=='battle-start-format';cases.append('malformed-round-control-rejected')
        a,b=await pair(3,2)
        for packet in [dict(t='battle-select',slot=1,mode='3v3',fighters=['ichigo','naruto','act_青年长门'],assist='kon',map='gense',roundTime=-1,ready=True),dict(t='battle-next',round=4),dict(t='battle-start',round=5,base=5000,wins=[2,2],key='roster-contract')]:
            await write_packet(a[1],packet);assert (await read_packet(b[0],3))[0]==packet
        cases.append('r5-roster-and-third-fighter-rounds-forwarded')
        await write_packet(a[1],dict(t='battle-select',slot=2,mode='1v1',fighters=['byakuya'],assist='kon',map='gense',roundTime=-1,ready=True))
        assert (await read_packet(a[0],3))[0]['code']=='battle-selection-format';cases.append('r5-selection-slot-impersonation-rejected')
    finally:
        for w in writers:w.close()
        server.close();await server.wait_closed();await asyncio.sleep(.1)
    assert not relay.writers
    result=dict(pass_=True,cases=cases,remainingConnections=len(relay.writers));result['pass']=result.pop('pass_')
    print(json.dumps(result))

if __name__=='__main__':asyncio.run(main())
