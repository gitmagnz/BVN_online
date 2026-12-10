package
{
   import flash.desktop.NativeApplication;
   import flash.display.Sprite;
   import flash.events.*;
   import flash.filesystem.*;
   import flash.net.SecureSocket;
   import flash.net.Socket;
   import flash.text.TextField;
   import flash.text.TextFormat;
   import flash.utils.ByteArray;
   import flash.utils.getTimer;
   import net.play5d.game.bvn.rollback.*;

   public final class BvnOnlineDemo extends Sprite
   {
      private static const CHECK_EVERY:int=60;
      private static const MAX_PACKET:int=65536;
      private var scene:Sprite=new Sprite(), status:TextField=new TextField();
      private var world:DemoWorld=new DemoWorld(), session:RollbackSliceSession;
      private var socket:Socket, config:Object, signature:String, resultFile:File;
      private var admitted:Boolean, playing:Boolean, stopped:Boolean;
      private var length:int=-1, sentFrame:int=-1, localMask:uint;
      private var lastTick:int,lastPing:int, credit:Number=0;
      private var keys:Object={}, queued:Array=[];
      private var nextCheck:int=CHECK_EVERY, checked:int, checkpoints:Object={}, peerChecks:Object={};
      private var testFrames:int, delayMs:int, message:String="等待客户端配置";

      public function BvnOnlineDemo()
      {
         stage.frameRate=60;
         addChild(scene);
         status.defaultTextFormat=new TextFormat("_sans",18,0xeaf2ff);
         status.width=602;status.height=135;status.x=19;status.y=16;
         status.multiline=true;status.selectable=false;status.mouseEnabled=false;
         addChild(status);
         stage.addEventListener(KeyboardEvent.KEY_DOWN,keyDown);
         stage.addEventListener(KeyboardEvent.KEY_UP,keyUp);
         stage.addEventListener(Event.DEACTIVATE,function(e:Event):void{keys={};});
         NativeApplication.nativeApplication.addEventListener(InvokeEvent.INVOKE,start);
         addEventListener(Event.ENTER_FRAME,tick);
         draw();
      }

      private function start(e:InvokeEvent) : void
      {
         if(config || stopped)return;
         try{
            if(!e.arguments.length)throw new Error("Pass the path to a player profile");
            config=JSON.parse(readText(new File(e.arguments[0])));
            if(e.arguments.length>1)resultFile=new File(e.arguments[1]);
            if(config.slot!==1 && config.slot!==2 || !(config.room is String) ||
               !(config.token is String) || !(config.session is String) ||
               !(config.host is String) || !(config.port is Number) ||
               int(config.port)!=config.port || config.port<1 || config.port>65535)
               throw new Error("Invalid player profile");
            if(!config.tls && config.host!="127.0.0.1" && config.host!="localhost")
               throw new Error("Plain TCP is limited to loopback");
            testFrames=int(config.testFrames);delayMs=int(config.delayMs);
            if(testFrames<0 || testFrames%CHECK_EVERY!=0 || delayMs<0 || delayMs>150)
               throw new Error("Invalid smoke-test parameters");
            session=new RollbackSliceSession(new RollbackSlotSimulation(world,config.slot),12,12,
               function(frame:int):Boolean{return frame%CHECK_EVERY==0;},4,2);
            signature=RollbackState.canonical({protocol:"bvn-cloud-combat-2",build:"asset-free-demo-1",
               session:config.session,fps:60,seed:271828,scripted:testFrames});
            socket=config.tls?new SecureSocket():new Socket();
            if(config.tls && config.ca){
               var certificate:ByteArray=new ByteArray(), file:FileStream=new FileStream();
               file.open(new File(config.ca),FileMode.READ);
               try{file.readBytes(certificate);}finally{file.close();}
               certificate.position=0;
               SecureSocket(socket).addBinaryChainBuildingCertificate(certificate,true);
            }
            socket.addEventListener(Event.CONNECT,join);
            socket.addEventListener(ProgressEvent.SOCKET_DATA,read);
            socket.addEventListener(Event.CLOSE,function(event:Event):void{
               if(testFrames && checked==testFrames/CHECK_EVERY)stop("验证完成",true);
               else stop("连接已关闭",false);
            });
            socket.addEventListener(IOErrorEvent.IO_ERROR,function(event:IOErrorEvent):void{stop(event.text,false);});
            socket.addEventListener(SecurityErrorEvent.SECURITY_ERROR,function(event:SecurityErrorEvent):void{stop(event.text,false);});
            socket.connect(config.host,config.port);
            message="等待另一位玩家";
         }catch(error:Error){stop(error.message,false);}
      }

      private function readText(path:File) : String
      {
         var stream:FileStream=new FileStream();
         stream.open(path,FileMode.READ);
         var content:String;
         try{content=stream.readUTFBytes(stream.bytesAvailable);}finally{stream.close();}
         return content;
      }

      private function join(event:Event) : void
      {
         if(socket is SecureSocket && SecureSocket(socket).serverCertificateStatus!="trusted"){
            stop("TLS certificate verification failed",false);
            return;
         }
         send({t:"join",protocol:"bvn-relay-1",room:config.room,slot:config.slot,token:config.token,signature:signature});
      }

      private function send(packet:Object) : void
      {
         var bytes:ByteArray=new ByteArray();
         bytes.writeUTFBytes(JSON.stringify(packet));
         if(bytes.length>MAX_PACKET)throw new Error("Outgoing packet exceeds the limit");
         socket.writeUnsignedInt(bytes.length);
         socket.writeBytes(bytes);
         socket.flush();
      }

      private function read(event:ProgressEvent) : void
      {
         try{
            while(!stopped){
               if(length<0){
                  if(socket.bytesAvailable<4)return;
                  length=socket.readUnsignedInt();
                  if(length<2 || length>MAX_PACKET)throw new Error("Invalid packet length");
               }
               if(socket.bytesAvailable<length)return;
               var packet:Object=JSON.parse(socket.readUTFBytes(length));
               length=-1;
               receive(packet);
            }
         }catch(error:Error){stop(error.message,false);}
      }

      private function receive(packet:Object) : void
      {
         if(packet.t=="relay-error")throw new Error("Relay error: "+packet.code);
         if(packet.t=="relay-ready" && !admitted && packet.room==config.room){
            admitted=true;
            send({t:"hello",slot:config.slot,signature:signature});
            return;
         }
         if(packet.t=="hello" && admitted && !playing && packet.slot==3-int(config.slot) && packet.signature==signature){
            playing=true;lastTick=getTimer();lastPing=lastTick;message="已连接 · A/D 移动 · J 攻击 · Esc 退出";
            return;
         }
         if(!playing)throw new Error("Peer handshake incomplete");
         switch(packet.t){
            case "ping": send({t:"pong",stamp:packet.stamp});return;
            case "pong": return;
            case "leave": stop("对方离开",Boolean(testFrames && checked==testFrames/CHECK_EVERY));return;
            case "inputs":
               if(!(packet.data is Array) || packet.data.length<1 || packet.data.length>3)
                  throw new Error("Invalid input batch");
               if(queued.length+packet.data.length>48)throw new Error("Input queue exceeds the limit");
               for each(var row:Array in packet.data)queued.push({row:row,due:getTimer()+delayMs});
               return;
            case "check":
               var frame:int=packet.frame;
               if(frame!==packet.frame || frame%CHECK_EVERY!=0 || frame>world.getFrame()+24 ||
                  !(packet.state is String) || !/^[0-9a-f]{64}$/.test(packet.state))
                  throw new Error("Invalid state digest");
               if(frame>checked*CHECK_EVERY){
                  if(peerChecks[frame] && peerChecks[frame]!==packet.state)throw new Error("Conflicting digest");
                  peerChecks[frame]=packet.state;
               }
               return;
            default: throw new Error("Unknown message");
         }
      }

      private function tick(event:Event) : void
      {
         if(playing && !stopped)try{
            var now:int=getTimer(), batch:Array=[];
            credit=Math.min(4,credit+(now-lastTick)*0.06);lastTick=now;
            while(queued.length && queued[0].due<=now)batch.push(queued.shift().row);
            if(batch.length)session.receiveBatch(batch);
            while(credit>=1 && (!testFrames || world.getFrame()<testFrames)){
               var frame:int=world.getFrame();
               if(sentFrame<frame){
                  localMask=inputAt(frame);
                  send({t:"inputs",data:[[frame,localMask]],ack:session.confirmedFrame});
                  sentFrame=frame;
               }
               if(!session.canAdvance())break;
               session.advance(localMask);
               updateCheckpoints();
               credit--;
            }
            updateCheckpoints();
            if(now-lastPing>=1000){send({t:"ping",stamp:now});lastPing=now;}
         }catch(error:Error){stop(error.message,false);}
         draw();
      }

      private function inputAt(frame:int) : uint
      {
         if(testFrames){
            var phase:int=frame%90, movement:uint=phase<23?8:phase<46?4:0;
            if(config.slot==2 && movement)movement=12-movement;
            return movement|((frame+int(config.slot)*3)%11==0?16:0);
         }
         return (keys[65]||keys[37]?4:0)|(keys[68]||keys[39]?8:0)|(keys[74]?16:0);
      }

      private function updateCheckpoints() : void
      {
         if(nextCheck<=world.getFrame() && nextCheck<=session.confirmedFrame+1){
            var digest:RollbackCheckpointDigest=session.checkpointDigestAt(nextCheck);
            while(!digest.advance(2)){}
            checkpoints[nextCheck]=digest.result;
            send({t:"check",frame:nextCheck,state:digest.result});
            nextCheck+=CHECK_EVERY;
         }
         var frame:int=(checked+1)*CHECK_EVERY;
         while(checkpoints[frame] && peerChecks[frame]){
            if(checkpoints[frame]!==peerChecks[frame])throw new Error("State differs at frame "+frame);
            delete checkpoints[frame];delete peerChecks[frame];
            checked++;frame+=CHECK_EVERY;
            if(testFrames && checked==testFrames/CHECK_EVERY){
               message="验证完成 · Esc 退出";
               writeReport(true);
            }
         }
      }

      private function keyDown(event:KeyboardEvent) : void
      {
         if(event.keyCode==27){
            if(playing && !stopped && socket.connected)send({t:"leave",frame:world.getFrame(),code:"user-exit"});
            if(socket && socket.connected)socket.close();
            NativeApplication.nativeApplication.exit();
            return;
         }
         keys[event.keyCode]=true;
      }

      private function keyUp(event:KeyboardEvent) : void {delete keys[event.keyCode];}

      private function stop(reason:String,pass:Boolean) : void
      {
         if(stopped)return;
         stopped=true;message=reason;
         if(socket && socket.connected)socket.close();
         writeReport(pass);
      }

      private function writeReport(pass:Boolean) : void
      {
         if(!resultFile)return;
         var out:FileStream=new FileStream();
         out.open(resultFile,FileMode.WRITE);
         try{out.writeUTFBytes(JSON.stringify({pass:pass,status:message,frame:world.getFrame(),
            checkpoints:checked,rollbacks:session?session.rollbackCount:0,
            confirmedHits:world.hitCount,discardedEffects:world.frameDiscardedEffects,
            snapshot:world.capture()},null,2));}
         finally{out.close();}
      }

      private function draw() : void
      {
         scene.graphics.clear();
         scene.graphics.beginFill(0x142133);scene.graphics.drawRect(0,0,640,360);scene.graphics.endFill();
         scene.graphics.beginFill(0x668093);scene.graphics.drawRect(0,293,640,2);scene.graphics.endFill();
         for(var i:int=0;i<2;i++){
            var actor:Object=world.actors[i];
            var color:uint=i==0?0x73bfd4:0xebac78;
            if(world.lastHit && world.lastHit.target==i && world.getFrame()-int(world.lastHit.frame)<15)color=0xffffff;
            scene.graphics.beginFill(color);
            scene.graphics.drawRoundRect(actor.x-18,239,36,54,6);
            scene.graphics.drawRect(20+i*320,195,280*actor.hp/1000,8);
            scene.graphics.endFill();
         }
         status.text="BVN_online · 回滚演示"+(config?" · "+config.slot+"P":"")+"\n"+message+
            "\n帧 "+world.getFrame()+" · 已确认 "+(session?session.confirmedFrame:"—")+
            " · 回滚 "+(session?session.rollbackCount:0)+" · 状态校验 "+checked+
            "\n已确认命中 "+world.hitCount;
      }
   }
}
