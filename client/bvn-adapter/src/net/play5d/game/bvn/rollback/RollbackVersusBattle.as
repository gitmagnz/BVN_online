package net.play5d.game.bvn.rollback
{
   import flash.display.*;import flash.events.*;import flash.filesystem.*;import flash.net.*;import flash.system.*;import flash.text.*;import flash.utils.*;import flash.desktop.NativeApplication;
   import flash.geom.Rectangle;
   import flash.filters.DropShadowFilter;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameCtrl;
   import net.play5d.game.bvn.data.*;
   import net.play5d.game.bvn.events.GameEvent;
   import net.play5d.game.bvn.fighter.FighterMain;
   import net.play5d.game.bvn.interfaces.GameInterface;
   import net.play5d.game.bvn.win.GameInterfaceManager;
   public final class RollbackVersusBattle
   {
      private var root:Sprite,screen:Sprite=new Sprite(),layer:Sprite=new Sprite(),hud:RollbackFightHud,text:TextField=new TextField(),lobby:RollbackBattleLobby;
      private var countdown:TextField=new TextField(),roundLabel:TextField=new TextField();
      private var matchPanel:Sprite=new Sprite(),matchWinner:TextField=new TextField(),matchScore:TextField=new TextField();
      private var playerName:String,namePreference:SharedObject;
      private var metrics:TextField=new TextField(),metricsButton:Sprite=new Sprite();
      private var lobbyText:TextFormat=new TextFormat("Microsoft YaHei",14,0xffffff);
      private var battleText:TextFormat=new TextFormat("Microsoft YaHei",14,0xffffff,null,null,null,null,null,"center");
      private var metricsPreference:SharedObject,showMetrics:Boolean=true;
      private var hudDomain:ApplicationDomain,winnerIds:Array=[[],[]];
      private var countdownUntil:int,countdownBegan:int,fightBannerUntil:int,matchRound:int=1;
      private static const COUNTDOWN_MS:int=3000;
      private var opts:Object,report:Object,resources:RollbackBattleResources,world:RollbackCombatWorld,session:RollbackSliceSession,rules:RollbackMatchRules;
      private var socket:Socket,signature:String,packetLength:int=-1,phase:String="connecting",started:int=getTimer(),lastReceive:int=getTimer(),rtt:int=0,clock:int=0;
      private var admitted:Boolean=false,hello:Boolean=false,stopped:Boolean=false,selected:Boolean=false,remoteSelection:Object,loading:Boolean=false;
      private static const CHECKPOINT_INTERVAL:int=120;
      private static const CHECKPOINT_BUDGET_MS:int=2;
      private static const BASE_WINDOW:int=12;
      private static const MAX_WINDOW:int=20;
      private static const WINDOW_STEP:int=4;
      private static const CONTRACT_QUIET_MS:int=1200;
      private static const MAX_STEP_CREDIT:int=12;
      // Retain up to 400 ms of due simulation time during an input stall.
      // The separate input buffer is unchanged while the peer is unreachable.
      private static const MAX_RECOVERY_STEP_CREDIT:int=24;
      private static const MAX_LOCAL_BUFFER:int=6;
      private var keys:Object={},edges:Object={},local:Object={},received:Object={},remoteChecks:Object={},delayed:Array=[];
      private var nextLocalFrame:int,bufferedInputs:int,playedBufferedInputs:int,peakLocalBuffer:int,peerInputLead:int;
      private var beforeReplayInput:Function,earlyReplayInputs:int,earlyReplayInputFrame:int=-1;
      private var earlyReplayInputAt:int,peakEarlyReplayLeadMs:int;
      private var peakBufferedLead:int;
      private var pendingInputs:Array=[],inputBatches:int,inputFrames:int,largestBatch:int,replayBatches:int,peakInputBatchMs:int;
      private var blockedSince:int=-1,windowWaitMs:int,peakWindowWaitMs:int;
      private var batchTiming:Object={},slowestBatch:Object,slowestWait:Object;
      private var lastPredictionPressure:int,windowExpansions:int,windowContractions:int,peakWindow:int=BASE_WINDOW,extendedSteps:int;
      private var round:int=1,base:int=0,frameOrigin:int=0,wins:Array=[0,0],nextCheck:int=CHECKPOINT_INTERVAL,peerAck:int=-1,remoteStart:Object,localEnd:Object,remoteEnd:Object;
      private var roundDigest:RollbackCheckpointDigest,inputDelay:int;
      private var pendingChecks:Array=[],verifiedCheck:int,checkWorkMs:int,checkPeakMs:int,checkStateBytes:int,checkMessages:int;
      private var checkDeferred:int,checkForced:int;
      private var snapshotTiming:Object={calls:0,ms:0,peakMs:0};
      private var localNext:Boolean=false,peerNext:Boolean=false,resultSince:int=0,checkCount:int=0,rollbacks:int=0,maxRollback:int=0,resimulated:int=0,gameEnds:int=0;
      private var skippedReplayCaptures:int,skippedAdvanceCaptures:int;
      private var replayedBeforeMismatch:int,peakEffectDelayFrames:int;
      private var releasedConfirmedSnapshots:int;
      private var lastStatus:Object,lastHead:int=0,matchKey:String="",imeCaptured:Boolean=false,oldIME:Boolean,resourceProgress:String="";
      private var pendingSelection:Object;
      private var controls:RollbackBattleKeys;
      private var nextDraftTest:int;
      private var sjTrial:Object;
      private var accountedSession:RollbackSliceSession;
      private var nextTick:int,lastHud:int,lastReport:int,lastPing:int,lastAck:int,stepCredit:Number=0,peakStepCredit:Number=0;
      private var recoveryCreditEnabled:Boolean,slowestStep:Object;
      private var timingTrace:RollbackTimingTrace;
      private var viewFrame:int=-1,viewConfirmed:int=-2,viewReplays:int=-1,hudPhase:String="";
      private var playingMs:int,simulated:int,renderTicks:int,windowStalls:int,stepMs:int,paintMs:int,receiveMs:int,reportMs:int,droppedCredit:Number=0;
      private var creditDroppedWhileWaiting:Number=0;
      private static const PRESENTATION_HZ:int=30;
      private static const PRESENTATION_LEAD_MS:int=5;
      private static const MIN_SIMULATION_PAINT_MS:int=25;
      private static const PAINT_BEFORE_REPLAY_MS:int=44;
      private var presentationFrames:int,lastPaintTick:int;
      private var paintCredit:Number=0,initialStageQuality:String;
      private var lastPlayPaint:int=-1,playPaintGaps:Array=[],paintedBeforeReplay:int,peakPaintGap:int;
      private var frozenSteps:int,slowSteps:int,slowestRate:Number=1,longSteps:int,peakStepMs:int,peakPaintMs:int;
      private var rttSamples:Array=[];
      private var lastSampledMask:uint;
      private var pressSamples:Object={},pressesAwaitingDraw:Array=[];
      private var pressToStep:Array=[],pressToDraw:Array=[];
      private var sampledPressCount:int,drawnPressCount:int,drawnBufferedPressCount:int,maxPressToDraw:int;
      private var reports:RollbackMatchReports,exitRequested:Boolean,finalReportWritten:Boolean;
      public function RollbackVersusBattle(display:Sprite,options:Object)
      {
         root=display;opts=options;if(opts.slot!=1 && opts.slot!=2)throw new Error("Invalid versus slot");
         recoveryCreditEnabled=!(opts.autoplay && !opts.cloud && opts.testFixedStepCredit);
         if(!opts.autoplay || !opts.cloud && opts.testRealtime && opts.testTape && opts.testSampleBeforeReplay)
            beforeReplayInput=sampleBeforeReplay;
         if(!opts.cloud && opts.autoplay && opts.testTimingTrace)timingTrace=new RollbackTimingTrace();
         if(opts.cloud){if(!(opts.host is String) || !String(opts.host).length || int(opts.port)!=Number(opts.port) || opts.port<1 || opts.port>65535 || !SecureSocket.isSupported)throw new Error("Invalid TLS endpoint");}
         else if(opts.host!="127.0.0.1")throw new Error("Plain transport is only available for loopback development");
         if(GameInterface.instance==null)GameInterface.instance=new GameInterfaceManager();GameData.I.config.soundVolume=opts.autoplay?0:0.5;
         initialStageQuality=root.stage.quality;root.stage.quality=StageQuality.LOW;
         root.stage.frameRate=60;root.stage.scaleMode=StageScaleMode.NO_SCALE;root.stage.align=StageAlign.TOP_LEFT;root.addChild(screen);screen.addChild(layer);
         text.defaultTextFormat=lobbyText;text.x=text.y=8;text.width=784;text.height=168;text.multiline=true;text.selectable=false;screen.addChild(text);
         screen.scrollRect=new Rectangle(0,0,800,600);
         setupOverlays();
         controls=new RollbackBattleKeys(opts.slot,opts.testKeyConfig as String);
         lobby=new RollbackBattleLobby(opts.slot,controls);screen.addChild(lobby);lobby.changed=selectionChanged;lobby.ready=selectReady;
         if(opts.testSetup){var setup:Object=opts.testSetup;lobby.selection.mode=setup.mode;lobby.selection.map=setup.map || "gense";lobby.selection.roundTime=setup.roundTime===undefined?-1:setup.roundTime;
            lobby.selection.pickMode=setup.pickMode || "free";
            lobby.selection.settings=setup.settings || {tier:1,sameTier:false,allowGod:true,competitive:true,slowMotion:true,hpScale:2};
            var ids:Array=setup.teams[opts.slot-1];for(var i:int=0;i<ids.length;i++)lobby.selection.fighters[i]=ids[i];if(setup.assists)lobby.selection.assist=setup.assists[opts.slot-1];}
         resources=new RollbackBattleResources(root);resources.progress=function(done:int,total:int):void{resourceProgress=done+" / "+total;};
         root.stage.nativeWindow.title="BVN 回滚对战 R24 | P"+opts.slot+" | "+opts.room;root.stage.nativeWindow.visible=true;
         playerName="玩家 "+opts.slot;
         if(!opts.autoplay)try{
            namePreference=SharedObject.getLocal("battle-player-name");
            playerName=cleanName(namePreference.data.playerName,opts.slot);
         }catch(ignored:Error){}
         if(!opts.cloud && opts.testNames)playerName=cleanName(opts.testNames[opts.slot-1],opts.slot);
         lobby.selection.settings.inputDelay=int(lobby.selection.settings.inputDelay);
         root.stage.focus=root.stage;
         report={pass:false,mode:"battle",version:"R24",inputMode:"default",tapBufferFrames:6,runId:opts.runId,slot:opts.slot,launchSha256:opts.build,rounds:[],roundStarts:[],countdowns:[],inputCounts:{},keyEvents:[],cleanupErrors:[],focusClears:0,
            scope:"Original recovered fighters and maps; 1v1 best of three and sequential 3v3; fixed-step rollback"};
         reports=new RollbackMatchReports(project().resolvePath("reports"));
         root.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR,function(e:UncaughtErrorEvent):void{e.preventDefault();fail(e.error is Error?e.error as Error:new Error(String(e.error)));});
         signature=RollbackState.canonical({protocol:"bvn-cloud-combat-2",build:opts.build,catalog:opts.catalogSha256 || "development",session:opts.runId,fps:60,window:MAX_WINDOW,rules:"versus-r24-ranked",checkpoints:"sha256-binary-v1"});
         if(opts.testWatchSJ)report.sjTrials=[];
         root.stage.addEventListener(Event.RESIZE,resize);root.stage.addEventListener(Event.ENTER_FRAME,tick);root.stage.addEventListener(Event.DEACTIVATE,blur);root.stage.addEventListener(Event.ACTIVATE,activate);
         root.stage.addEventListener(KeyboardEvent.KEY_DOWN,keyDown);root.stage.addEventListener(KeyboardEvent.KEY_UP,keyUp);root.stage.nativeWindow.addEventListener("closing",closing);resize(null);
         if(!opts.autoplay && opts.cloud || !opts.cloud && opts.testRoomSetup){
            phase="room-setup";lobby.prepareRoom(playerName,enterRoom);
            write();
         }else{lobby.visible=false;connect();}
         draw();
      }
      private static function cleanName(value:*,slot:int) : String
      {
         var result:String=value is String?String(value).replace(/[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g,"").replace(/^\s+|\s+$/g,"").substr(0,16):"";
         return result || "玩家 "+slot;
      }
      private function enterRoom(value:String) : void
      {
         playerName=cleanName(value,opts.slot);
         if(namePreference)try{namePreference.data.playerName=playerName;namePreference.flush();}catch(ignored:Error){}
         report.preparedRoom={playerName:playerName,rules:lobby.chosen()};
         phase="connecting";lobby.visible=false;keys={};edges={};connect();draw();
      }
      private function project() : File {return new File(File.applicationDirectory.nativePath).parent;}
      private function head() : int {if(stopped)return lastHead;var value:int=base+(world?world.getFrame()-frameOrigin:0);return localEnd?Math.max(value,localEnd.head):value;}
      private function resize(e:Event) : void {var s:Number=Math.min(root.stage.stageWidth/800,root.stage.stageHeight/600);screen.scaleX=screen.scaleY=s;screen.x=(root.stage.stageWidth-800*s)/2;screen.y=(root.stage.stageHeight-600*s)/2;}
      private function connect() : void
      {
         started=lastReceive=getTimer();
         try{if(Capabilities.hasIME && IME.isSupported){oldIME=IME.enabled;imeCaptured=true;IME.enabled=false;}}catch(ignored:Error){}
         socket=opts.cloud?new SecureSocket():new Socket();
         if(opts.cloud){var b:ByteArray=new ByteArray(),s:FileStream=new FileStream();var ca:File=File.applicationDirectory.resolvePath("rollback-cloud-ca.der");if(ca.exists){s.open(ca,"read");s.readBytes(b);s.close();b.position=0;SecureSocket(socket).addBinaryChainBuildingCertificate(b,true);}}
         socket.addEventListener(Event.CONNECT,function(e:Event):void{if(opts.cloud){report.certificateStatus=SecureSocket(socket).serverCertificateStatus;if(report.certificateStatus!="trusted"){fail(new Error("服务器证书验证失败"));return;}}phase="waiting";send({t:"join",protocol:"bvn-relay-1",room:opts.room,slot:opts.slot,token:opts.token,signature:signature});});
         socket.addEventListener(ProgressEvent.SOCKET_DATA,read);socket.addEventListener(Event.CLOSE,function(e:Event):void{if(!stopped)fail(new Error("连接中断，请重新进入房间"));});
         socket.addEventListener(IOErrorEvent.IO_ERROR,function(e:IOErrorEvent):void{fail(new Error(e.text));});socket.addEventListener(SecurityErrorEvent.SECURITY_ERROR,function(e:SecurityErrorEvent):void{fail(new Error(e.text));});socket.connect(opts.host,opts.port);
      }
      private function send(m:Object) : void {if(!socket || !socket.connected)return;var b:ByteArray=new ByteArray();b.writeUTFBytes(JSON.stringify(m));if(b.length>65536)throw new Error("Packet exceeds budget");socket.writeUnsignedInt(b.length);socket.writeBytes(b);socket.flush();}
      private function read(e:ProgressEvent) : void
      {
         var start:int=getTimer();
         try
         {
            while(!stopped && socket.bytesAvailable)
            {
               if(packetLength<0)
               {
                  if(socket.bytesAvailable<4)break;
                  packetLength=socket.readUnsignedInt();
                  if(packetLength<2 || packetLength>65536)throw new Error("Invalid packet size");
               }
               if(socket.bytesAvailable<packetLength)break;
               var m:Object=JSON.parse(socket.readUTFBytes(packetLength));packetLength=-1;lastReceive=getTimer();
               if(m.t=="inputs" && (opts.testLatencyMs || opts.testBurstMs))
               {
                  var testImpaired:Boolean=!opts.testImpairmentFrames || head()-base<int(opts.testImpairmentFrames);
                  var due:int=lastReceive+(testImpaired?int(opts.testLatencyMs):28),burst:int=testImpaired?int(opts.testBurstMs):0;
                  if(burst>0)due=Math.ceil(due/burst)*burst;
                  if(delayed.length)due=Math.max(due,delayed[delayed.length-1].due);
                  delayed.push({due:due,message:m});
               }
               else
               {
                  if(m.t!="inputs" && m.t!="ping" && m.t!="pong" && m.t!="check")flushInputs();
                  handle(m);
               }
            }
         }
         catch(error:Error){fail(error);}
         finally{receiveMs+=getTimer()-start;}
      }
      private function handle(m:Object) : void
      {
         if(m.t=="relay-error")throw new Error("Relay rejected "+m.code);
         if(m.t=="relay-ready"){if(admitted || m.room!==opts.room)throw new Error("Invalid room admission");admitted=true;send({t:"hello",slot:opts.slot,signature:signature});return;}
         if(m.t=="hello"){if(!admitted || hello || m.slot!=3-int(opts.slot) || m.signature!==signature)throw new Error("Version or session mismatch");hello=true;phase="selection";lobby.visible=true;publishSelection();if(opts.autoplay)selectReady();return;}
         if(!hello)throw new Error("Message before peer identity");
         if(m.t=="ping"){send({t:"pong",stamp:m.stamp});return;}if(m.t=="pong"){rtt=getTimer()-int(m.stamp);if(phase=="playing"){rttSamples.push(rtt);if(rttSamples.length>120)rttSamples.shift();}return;}if(m.t=="leave"){closeSession("peer-left");return;}
         if(m.t=="battle-select"){
            if(phase!="selection" && (localEnd || remoteEnd || world && world.phase=="round-complete")){pendingSelection=m;return;}
            if(m.slot!=3-int(opts.slot) || phase!="selection" || !(m.fighters is Array) || (m.mode!="1v1" && m.mode!="3v3") || m.fighters.length!=(m.mode=="3v3"?3:1))throw new Error("Invalid roster negotiation");
            for each(var id:String in m.fighters)RollbackRoster.find(id);RollbackRoster.find(m.assist,true);RollbackRoster.map(m.map);
            if(m.roundTime!=-1 && m.roundTime!=99 && m.roundTime!=180)throw new Error("Invalid round timer");
            RollbackMatchRules.validateSettings(m.settings);
            m.playerName=cleanName(m.playerName,3-int(opts.slot));
            RollbackMatchRules.validateBans(m.bans as Array);RollbackMatchRules.validateBans(m.seenBans as Array);
            RollbackDraft.validateSelection(m);
            var sharedChanged:Boolean=lobby.remoteBans(m.bans);
            if(opts.slot==2 && roomKey(lobby.selection)!=roomKey(m)){sharedChanged=true;lobby.hostRules(m);}
            remoteSelection=m;
            lobby.remoteDraft(m,agreeRules(lobby.chosen()));
            if(sharedChanged){selected=false;lobby.setEnabled(true);publishSelection();if(opts.autoplay)selectReady();}
            refreshPeer();tryBeginMatch();return;
         }
         if(m.t=="battle-start"){
            if(m.round<round)return;if(m.round!=round || m.base!=base || m.key!==matchKey || RollbackState.canonical(m.wins)!==RollbackState.canonical(wins))throw new Error("Next round contract differs");remoteStart=m;tryStart();return;
         }
         if(m.t=="battle-round"){
            if(m.round<round)return;if(m.round!=round || !world || m.head<base || m.head>head()+128 || m.end<base || m.end>m.head)throw new Error("Invalid final round frame");
            if(remoteEnd && RollbackState.canonical(remoteEnd)!==RollbackState.canonical(m))throw new Error("Conflicting final result");remoteEnd=m;finishHandshake();return;
         }
         if(m.t=="battle-next"){
            if(m.round!=round || (phase!="round-results" && phase!="round-confirm" && phase!="playing"))throw new Error("Invalid continuation request");peerNext=true;tryNext();return;
         }
         if(m.t=="check"){
            if(m.frame<base)return;if(Number(m.frame)!=int(m.frame) || (m.frame-base)%CHECKPOINT_INTERVAL!=0 || m.frame>head()+MAX_WINDOW+MAX_LOCAL_BUFFER || typeof m.state!="string")throw new Error("Invalid state checkpoint");
            if(!/^[0-9a-f]{64}$/.test(m.state))throw new Error("Invalid checkpoint digest");
            if(m.frame<=verifiedCheck)return;
            if(remoteChecks[m.frame] && remoteChecks[m.frame]!==m.state)throw new Error("Conflicting state checkpoint");remoteChecks[m.frame]=m.state;return;
         }
         if(m.t!="inputs" || !(m.data is Array) || m.data.length<1 || m.data.length>3)throw new Error("Unknown versus message");
         if(Number(m.ack)!=int(m.ack) || m.ack< -1 || m.ack>=nextLocalFrame)throw new Error("Invalid input acknowledgment");peerAck=Math.max(peerAck,m.ack);
         for each(var row:Array in m.data){if(!row || row.length!=2 || Number(row[0])!=int(row[0]) || Number(row[1])!=uint(row[1]) || (uint(row[1])&~4095))throw new Error("Invalid semantic input");
            var f:int=row[0],mask:uint=row[1];if(f<base)continue;if(!session)throw new Error("Input before round initialization");
            if(received.hasOwnProperty(f)){if(received[f]!=mask)throw new Error("Confirmed input conflict");continue;}
            peerInputLead=Math.max(peerInputLead,f-head());
            pendingInputs.push([f,mask]);received[f]=mask;}
      }
      private function flushInputs() : void
      {
         if(!pendingInputs.length)return;
         var before:int=session.rollbackCount,start:int=getTimer(),count:int=pendingInputs.length;
         if(timingTrace){timingTrace.begin("inputBatch");timingTrace.replaying=true;}
         var sequential:Boolean=opts.autoplay && !opts.cloud && opts.testSequentialInputs;
         if(sequential)
         {
            for each(var row:Array in pendingInputs)session.receive(row[0],row[1]);
         }
         else session.receiveBatch(pendingInputs,batchTiming,beforeReplayInput);
         if(timingTrace){timingTrace.end("inputBatch",head());timingTrace.replaying=false;}
         pendingInputs.length=0;
         inputBatches++;inputFrames+=count;largestBatch=Math.max(largestBatch,count);
         if(session.rollbackCount>before)replayBatches++;
         var elapsed:int=getTimer()-start;
         if(elapsed>peakInputBatchMs){
            peakInputBatchMs=elapsed;
            slowestBatch=sequential?null:RollbackState.copy(batchTiming);
         }
         if(session.canAdvance())endWindowWait(start,sequential?null:batchTiming);
         checkpoints();
      }
      private function endWindowWait(batchStart:int=-1,timing:Object=null) : void
      {
         if(blockedSince<0)return;
         var elapsed:int=getTimer()-blockedSince;
         windowWaitMs+=elapsed;
         if(elapsed>peakWindowWaitMs){
            peakWindowWaitMs=elapsed;
            var beforeBatch:int=batchStart<0?elapsed:Math.max(0,batchStart-blockedSince);
            slowestWait={ms:elapsed,beforeBatchMs:beforeBatch,batchMs:elapsed-beforeBatch,
               batch:timing?RollbackState.copy(timing):null};
         }
         blockedSince=-1;
      }
      private function contractWindowWhenQuiet(now:int) : void
      {
         if(session.predictionWindow==BASE_WINDOW)return;
         if(session.predictedFrames>=BASE_WINDOW-2)
         {
            lastPredictionPressure=now;
            return;
         }
         if(now-lastPredictionPressure>=CONTRACT_QUIET_MS)
         {
            session.predictionWindow=BASE_WINDOW;
            windowContractions++;
         }
      }
      private function canPlayFrame(now:int) : Boolean
      {
         if(session.canAdvance())return true;
         if(session.predictionWindow<MAX_WINDOW &&
            !(opts.autoplay && !opts.cloud && opts.testFixedPredictionWindow))
         {
            // Use the remaining prediction budget before making the player wait.
            session.predictionWindow=Math.min(MAX_WINDOW,session.predictionWindow+WINDOW_STEP);
            peakWindow=Math.max(peakWindow,session.predictionWindow);
            lastPredictionPressure=now;windowExpansions++;
            endWindowWait();
            return true;
         }
         if(blockedSince<0)blockedSince=now;
         windowStalls++;
         return false;
      }
      private function selectionChanged() : void {selected=false;publishSelection();refreshPeer();}
      private function roomKey(value:Object) : String
      {return RollbackState.canonical([value.mode,value.pickMode,value.map,value.roundTime,value.settings]);}
      private function agreeRules(mine:Object) : Boolean
      {
         return remoteSelection && roomKey(mine)==roomKey(remoteSelection) &&
            RollbackState.canonical(mine.bans)==RollbackState.canonical(remoteSelection.seenBans) &&
            RollbackState.canonical(mine.seenBans)==RollbackState.canonical(remoteSelection.bans);
      }
      private function publishSelection() : void
      {if(!hello || phase!="selection")return;var m:Object=lobby.chosen();m.t="battle-select";m.slot=opts.slot;m.ready=selected;m.playerName=playerName;send(m);}
      private function refreshPeer() : void
      {
         var names:Array=[];
         if(remoteSelection)for each(var id:String in (lobby.isDraft?remoteSelection.draftPicks:remoteSelection.fighters))names.push(RollbackRoster.label(id));
         var peer:String=remoteSelection?remoteSelection.playerName+" · "+(names.length?names.join(" / "):"待选")+" · "+(remoteSelection.ready?"已准备":"选择中"):"等待对方选择";
         var own:String=selected?"己方已准备，等待对方确认。":lobby.isDraft && !lobby.draftComplete?"BP 顺序 P1 — P2 P2 — P1 P1 — P2":"选择完成后按 Enter 准备。";
         lobby.setPeer(peer+"\n"+own);
      }
      private function selectReady() : void
      {
         if(stopped || phase!="selection" || selected || matchPanel.visible)return;
         if(lobby.isDraft && !lobby.draftLocked){
            if(lobby.lockDraft(agreeRules(lobby.chosen()))){lobby.remoteDraft(remoteSelection,true);publishSelection();refreshPeer();}
            return;
         }
         if(!lobby.canReady())return;
         selected=true;lobby.setEnabled(false);publishSelection();refreshPeer();tryBeginMatch();
      }
      private function tryBeginMatch() : void
      {
         if(phase!="selection" || !selected || !remoteSelection || !remoteSelection.ready)return;
         var mine:Object=lobby.chosen();
         if(!agreeRules(mine))return;
         var configuration:Object={mode:mine.mode,pickMode:mine.pickMode,teams:opts.slot==1?[mine.fighters,remoteSelection.fighters]:[remoteSelection.fighters,mine.fighters],assists:opts.slot==1?[mine.assist,remoteSelection.assist]:[remoteSelection.assist,mine.assist],
            map:mine.map,roundTime:mine.roundTime,seed:1,settings:mine.settings,bans:lobby.ownRulesBans(),
            playerNames:opts.slot==1?[playerName,remoteSelection.playerName]:[remoteSelection.playerName,playerName]};
         RollbackMatchRules.validate(configuration);rules=new RollbackMatchRules(configuration);matchKey=RollbackState.canonical(configuration);report.setup=configuration;
         report.draftOrder=lobby.draftSequence;
         if(world){base=Math.max(localEnd.head,remoteEnd.head)+12;round++;clearHud();world.dispose();world=null;session=null;}
         wins=[0,0];winnerIds=[[],[]];matchRound=1;localEnd=remoteEnd=remoteStart=null;localNext=peerNext=false;
         report.validationComplete=false;report.naturalMatchComplete=false;report.returnedToSelection=false;phase="round-loading";loading=true;
         if(lobby.bindingsOpen)lobby.toggleBindings();
         lobby.visible=false;keys={};edges={};
         resources.prepare(configuration,function():void{
            resources.prepareHud(function(domain:ApplicationDomain):void{hudDomain=domain;createWorld();});
         },fail);
      }
      private function createWorld() : void
      {
         try{var ids:Array=rules.actors(),configuration:Object={fighterIds:ids,fighterClasses:resources.fighterFactories(ids),assistIds:rules.setup.assists,assistClasses:resources.assisterFactories(rules.setup.assists),effectBank:resources.bank,
               mapId:rules.setup.map,roundTime:rules.setup.roundTime,matchMode:rules.setup.mode,hpScale:opts.testHpScale || rules.setup.settings.hpScale,seed:rules.setup.seed,round:round,p1Wins:wins[0],p2Wins:wins[1],carry:rules.carry,
               competitive:rules.setup.settings.competitive,slowMotion:rules.setup.settings.slowMotion,allowGod:rules.setup.settings.allowGod,selectivePresentation:true,timingTrace:timingTrace};
            if(opts.autoplay && !opts.testTape){configuration.closeStart=true;configuration.diagnostics=!opts.testRealtime;configuration.cornerStart=Boolean(opts.testCorner);if(opts.testCorner)configuration.initialQi=300;}if(world)world.beginNextRound(configuration);else world=new RollbackCombatWorld(resources.fighterClass,resources.mapClip,layer,configuration);frameOrigin=world.getFrame();
            if(!hud){hud=new RollbackFightHud(hudDomain,rules.setup,lobby.hudPortrait);screen.addChildAt(hud,1);}
            hud.render(wins,rules.indices,winnerIds);
            world.onConfirmedDamage=hud.showDamage;
            roundDigest=null;inputDelay=int(rules.setup.settings.inputDelay);
            // Each peer may have already sampled its own small queue of unsimulated frames.
            var snapshotInterval:int=2;
            if(opts.autoplay && !opts.cloud)snapshotInterval=opts.testSnapshotInterval || (opts.testDenseSnapshots?1:2);
            session=new RollbackSliceSession(new RollbackFrameOffsetSimulation(world,base,opts.slot,frameOrigin,snapshotTiming,timingTrace),
               BASE_WINDOW,MAX_WINDOW,retainConfirmedBoundary,2*MAX_LOCAL_BUFFER,snapshotInterval);
            loading=false;local={};received={};pendingChecks=[];remoteChecks={};
            nextLocalFrame=base;
            lastSampledMask=0;pressSamples={};pressesAwaitingDraw.length=0;
            verifiedCheck=base;nextCheck=base+CHECKPOINT_INTERVAL;peerAck=base-1;
            var startStatus:Object=world.status();
            startStatus.snapshotWarmed=!(opts.autoplay && !opts.cloud && opts.testColdSnapshot);
            if(startStatus.snapshotWarmed){
               // Initialize the capture caches while the round is still loading.
               // The opening rollback snapshot is still captured after round-start events.
               var warmupStart:int=getTimer();
               world.capture();
               startStatus.snapshotWarmupMs=getTimer()-warmupStart;
            }
            if(matchRound==1){
               // Finish any pending collection before advertising round readiness.
               var collectionStart:int=getTimer(),heapBefore:Number=System.totalMemoryNumber-System.freeMemory;
               System.gc();
               startStatus.loadingCollection={durationMs:getTimer()-collectionStart,heapBefore:heapBefore,
                  heapAfter:System.totalMemoryNumber-System.freeMemory};
            }
            report.roundStarts.push(startStatus);
            send({t:"battle-start",round:round,base:base,wins:wins,key:matchKey});tryStart();
         }catch(error:Error){fail(error);}
      }
      private function retainConfirmedBoundary(at:int) : Boolean
      {
         return (at-base)%CHECKPOINT_INTERVAL==0 || at==base+world.completedFrame-frameOrigin;
      }
      private function tryStart() : void
      {
         if(!world || loading || !remoteStart || phase!="round-loading")return;
         countdownBegan=getTimer();countdownUntil=countdownBegan+COUNTDOWN_MS;
         phase="countdown";lastPaintTick=countdownBegan;paintCredit=1;viewFrame=-1;
         report.countdowns.push({round:round,frame:head(),time:GameCtrl.I.gameRunData.gameTime});
      }
      private function beginFight(now:int) : void
      {
         var entry:Object=report.countdowns[report.countdowns.length-1];
         entry.durationMs=now-countdownBegan;entry.fightFrame=head();entry.fightTime=GameCtrl.I.gameRunData.gameTime;
         phase="playing";edges={};nextTick=now;stepCredit=0;lastPlayPaint=-1;fightBannerUntil=now+500;
         if(matchRound==1)GameEvent.dispatchEvent("GAME_START");
         GameEvent.dispatchEvent("ROUND_START");
      }
      private function finishHandshake() : void
      {
         if(phase!="round-confirm" || !localEnd || !remoteEnd || pendingChecks.length)return;
         if(localEnd.end!=remoteEnd.end || RollbackWireState.decode(localEnd.state)!==RollbackWireState.decode(remoteEnd.state)){
            report.roundDivergence={localFrame:localEnd.end,remoteFrame:remoteEnd.end,
               localDigest:roundDigest.result,remoteDigest:RollbackWireState.decode(remoteEnd.state)};
            throw new Error("Confirmed round outcomes differ");
         }
         session.restoreConfirmedAt(localEnd.end);
         lastStatus=world.status();wins=lastStatus.wins;
         if(world.winner)winnerIds[world.winner-1].push(lastStatus.actors[world.winner-1].fighterId);
         hud.render(wins,rules.indices,winnerIds);
         report.rounds.push({round:round,winner:world.winner,reason:world.endReason,completedFrame:localEnd.end,final:lastStatus,effects:world.effectStats(),rollbacks:session.rollbackCount});
         rollbacks+=session.rollbackCount;maxRollback=Math.max(maxRollback,session.maxRollback);resimulated+=session.resimulatedFrames;
         skippedReplayCaptures+=session.skippedReplayCaptures;skippedAdvanceCaptures+=session.skippedAdvanceCaptures;
         peakEffectDelayFrames=Math.max(peakEffectDelayFrames,session.peakEffectDelayFrames);
         replayedBeforeMismatch+=session.replayedBeforeMismatch;
         releasedConfirmedSnapshots+=session.releasedConfirmedSnapshots;
         accountedSession=session;rules.finish(lastStatus);GameEvent.dispatchEvent("ROUND_END");
         keys={};edges={};resultSince=getTimer();
         if(rules.finished){gameEnds++;GameEvent.dispatchEvent("GAME_END");GameEvent.dispatchEvent("SELECT_FIGHTER");phase="selection";selected=false;remoteSelection=null;lobby.endDraft();lobby.visible=true;lobby.setEnabled(true);showMatchResult();report.validationComplete=true;report.naturalMatchComplete=true;report.returnedToSelection=true;publishSelection();refreshPeer();if(pendingSelection){var queued:Object=pendingSelection;pendingSelection=null;handle(queued);}}
         else{phase="round-results";localNext=false;tryNext();}write();
      }
      private function continueRound() : void {if(phase!="round-results" || localNext)return;localNext=true;send({t:"battle-next",round:round});tryNext();}
      private function tryNext() : void
      {if(phase!="round-results" || !localNext || !peerNext)return;session.restoreConfirmedAt(localEnd.end);base=Math.max(localEnd.head,remoteEnd.head)+12;round++;matchRound++;localEnd=remoteEnd=remoteStart=null;localNext=peerNext=false;
         session=null;phase="round-loading";loading=true;createWorld();}
      private function sample(frame:int) : uint
      {
         var offset:int=frame-base;
         if(offset<inputDelay)return 0;
         if(opts.autoplay && opts.testTape){var row:Array=opts.testTape[offset];return row?uint(row[opts.slot-1]):0;}
         if(opts.autoplay && opts.testCorner){
            if(opts.slot==2)return offset==67?16:0;
            return offset==40?256:offset==211?24:offset==370?128:0;
         }
         if(opts.autoplay){
            var run:GameRunDataVO=GameCtrl.I.gameRunData;
            var a:FighterMain=run.p1FighterGroup.currentFighter,b:FighterMain=run.p2FighterGroup.currentFighter,i:int=offset;
            if(opts.slot==2){if(opts.testCounterAttack && world.phase=="playing")return (Math.abs(a.x-b.x)>26?(a.x<b.x?4:8):0)|(i%42==0?16:0);return world.phase=="round-end" && i%17==0?16:(i<50?2:0);}
            var dx:Number=b.x-a.x,mask:uint=(Math.abs(dx)>22?(dx>0?8:4):0)|(i%18==0?16:0);if(a.y-b.y>30 && i%40==0)mask=32;if(i%150==100)mask=128;if(a.qi>=100 && i%240==180)mask=256;return mask;}
         return controls.mask(keys,edges);
      }
      private function sendLocalThrough(end:int,now:int) : int
      {
         var first:int=nextLocalFrame;
         while(nextLocalFrame<end){
            var data:Array=[];
            while(data.length<3 && nextLocalFrame<end){
               var frame:int=nextLocalFrame++;
               var mask:uint=sample(frame);
               if(mask & ~lastSampledMask){
                  pressSamples[frame]=getTimer();sampledPressCount++;
               }
               lastSampledMask=mask;
               edges={};
               local[frame]=mask;
               data.push([frame,mask]);
            }
            send({t:"inputs",data:data,ack:session.confirmedFrame});
         }
         lastAck=now;
         return nextLocalFrame-first;
      }
      private function bufferLocalThrough(end:int,frame:int,now:int) : int
      {
         var sent:int=sendLocalThrough(end,now);
         bufferedInputs+=sent;
         peakLocalBuffer=Math.max(peakLocalBuffer,nextLocalFrame-frame);
         peakBufferedLead=Math.max(peakBufferedLead,nextLocalFrame-session.confirmedFrame-1);
         return sent;
      }
      private function sampleBeforeReplay(frame:int,replayLength:int) : void
      {
         if(phase!="playing" || localEnd || world.phase=="round-complete" || session.predictionWindow<=BASE_WINDOW ||
            replayLength<4 || nextLocalFrame!=frame)return;
         var now:int=getTimer();
         // Capture a frame that is already due before restoring and replaying the world.
         if(stepCredit+Math.max(0,now-nextTick)*0.06<1)return;
         earlyReplayInputs+=bufferLocalThrough(frame+1,frame,now);
         earlyReplayInputFrame=frame;earlyReplayInputAt=now;
      }
      private function tick(e:Event) : void
      {
         if(stopped)return;try{
            if(phase=="room-setup")return;
            if(matchPanel.visible && opts.autoplay && getTimer()-resultSince>=900)matchPanel.visible=false;
            var tickStart:int=getTimer(),wasWaiting:Boolean=blockedSince>=0;clock++;
            if(timingTrace && phase=="playing"){timingTrace.end("betweenTicks",head());timingTrace.begin("tick");}
            if(phase=="playing" && lastPlayPaint>=0 && tickStart-lastPlayPaint>=PAINT_BEFORE_REPLAY_MS &&
               (pendingInputs.length || delayed.length && delayed[0].due<=tickStart) && paintIfDue(tickStart))
               paintedBeforeReplay++;
            for(var q:int=0;q<delayed.length;)if(delayed[q].due<=tickStart){var m:Object=delayed[q].message;delayed.splice(q,1);handle(m);}else q++;
            flushInputs();
            var now:int=getTimer();if(!hello && now-started>120000)throw new Error("等待玩家超时");if(hello && now-lastReceive>15000)throw new Error("连接超时");if(hello && now-lastPing>=500){send({t:"ping",stamp:now});lastPing=now;}
            if(opts.autoplay && opts.testSetup && phase=="selection" && lobby.isDraft && !selected && !report.validationComplete && now>=nextDraftTest){
               nextDraftTest=now+650;
               if(!lobby.draftLocked || lobby.draftComplete)selectReady();
               else if(lobby.draftTurn==opts.slot)lobby.draftPick(opts.testSetup.teams[opts.slot-1][lobby.draftCount]);
            }
            if(opts.autoplay && !opts.testManualContinue && phase=="round-results" && getTimer()-resultSince>1200)continueRound();
            if(phase=="countdown" && now>=countdownUntil)beginFight(now);
            if(phase=="playing" && !localEnd){
               var elapsed:int=now-nextTick;nextTick=now;playingMs+=elapsed;renderTicks++;
               contractWindowWhenQuiet(now);
               var fast:Boolean=opts.autoplay && !opts.testRealtime;
               var due:Number=stepCredit+elapsed*0.06;
               // Input arrival may have ended the stall at the start of this tick.
               var creditLimit:int=recoveryCreditEnabled && (wasWaiting || stepCredit>MAX_STEP_CREDIT)?
                  MAX_RECOVERY_STEP_CREDIT:MAX_STEP_CREDIT;
               if(!fast && due>creditLimit){
                  var dropped:Number=due-creditLimit;
                  droppedCredit+=dropped;
                  if(wasWaiting)creditDroppedWhileWaiting+=dropped;
               }
               stepCredit=fast?2:Math.min(creditLimit,due);
               peakStepCredit=Math.max(peakStepCredit,stepCredit);
               for(var n:int=0;n<4 && stepCredit>=1;n++){
               if(n>0 && getTimer()-now>=14)break;
               if(world.phase=="round-complete")break;
               var f:int=head();
               if(!canPlayFrame(getTimer())){
                  // Keep timestamped input moving during a prediction stall, within the due simulation credit.
                  var through:int=f+Math.min(int(stepCredit)+inputDelay,MAX_LOCAL_BUFFER);
                  if(!fast && through>nextLocalFrame)bufferLocalThrough(through,f,now);
                  break;
               }
               var usedBuffer:Boolean=f<nextLocalFrame;
               if(inputDelay>0)bufferLocalThrough(f+inputDelay+1,f,now);
               else if(!usedBuffer)sendLocalThrough(f+1,now);
               if(usedBuffer)playedBufferedInputs++;
               var mask:uint=local[f];
               var captureBefore:int=snapshotTiming.ms,stepStart:int=getTimer();
               if(f==earlyReplayInputFrame){
                  peakEarlyReplayLeadMs=Math.max(peakEarlyReplayLeadMs,stepStart-earlyReplayInputAt);
                  earlyReplayInputFrame=-1;
               }
               session.advance(mask);
               var stepCost:int=getTimer()-stepStart;
               if(f==base || stepCost>peakStepMs){
                  var timing:Object={frame:f,ms:stepCost,snapshotMs:int(snapshotTiming.ms)-captureBefore,
                     predicted:session.predictedFrames,credit:stepCredit};
                  if(stepCost>peakStepMs)slowestStep=timing;
                  if(f==base)report.roundStarts[report.roundStarts.length-1].firstStep=timing;
               }
               if(pressSamples.hasOwnProperty(f)){
                  var sampledAt:int=int(pressSamples[f]);
                  pressesAwaitingDraw.push({sampledAt:sampledAt,steppedAt:stepStart+stepCost,buffered:usedBuffer});
                  delete pressSamples[f];
               }
               if(session.predictionWindow>BASE_WINDOW)extendedSteps++;
               if(opts.testWatchSJ && opts.slot==1)recordSJTrial(f,mask);
               stepMs+=stepCost;peakStepMs=Math.max(peakStepMs,stepCost);if(stepCost>17)longSteps++;
               if(world.currentFreezeFrames>0)frozenSteps++;
               if(world.currentSlowRate>1){slowSteps++;slowestRate=Math.max(slowestRate,world.currentSlowRate);}
               simulated++;stepCredit--;report.inputCounts[mask]=int(report.inputCounts[mask])+1;
               checkpoints();
               delete local[f-256];delete received[f-256];
            }
               if(world.phase=="round-complete")sendConfirmedRound();
            }
            if(session && now-lastAck>=80 && nextLocalFrame>base){f=nextLocalFrame-1;if(local.hasOwnProperty(f)){send({t:"inputs",data:[[f,local[f]]],ack:session.confirmedFrame});lastAck=now;}}
            paintIfDue(getTimer());
             var spare:int=phase=="playing" && (stepCredit>=1 || socket.bytesAvailable>0)?0:Math.max(0,14-(getTimer()-tickStart));
             processCheckpoint(Math.min(CHECKPOINT_BUDGET_MS,spare));
            now=getTimer();var phaseChanged:Boolean=phase!=hudPhase;
            if(phaseChanged || now-lastHud>=100){draw();hudPhase=phase;lastHud=now;}
            if(phaseChanged || now-lastReport>=3000){
               if(timingTrace)timingTrace.begin("report");
               var reportStart:int=getTimer();write();reportMs+=getTimer()-reportStart;lastReport=now;
               if(timingTrace)timingTrace.end("report",head());
            }
         }catch(error:Error){fail(error);}
         finally{if(timingTrace && phase=="playing"){timingTrace.end("tick",head());timingTrace.begin("betweenTicks");}}
      }
      private function paintIfDue(now:int) : Boolean
      {
         paintCredit=Math.min(2,paintCredit+Math.max(0,now-lastPaintTick)*PRESENTATION_HZ/1000);lastPaintTick=now;
         if(!world)return false;
         var paintHead:int=head();
         // Each pair of new 60 Hz logic steps also marks a 30 Hz presentation opportunity.
         var simulationPaint:Boolean=phase=="playing" && viewFrame>=0 && paintHead-viewFrame>=2 &&
            (lastPlayPaint<0 || now-lastPlayPaint>=MIN_SIMULATION_PAINT_MS);
         if(!simulationPaint && paintCredit<1-PRESENTATION_LEAD_MS*PRESENTATION_HZ/1000)return false;
         if(viewFrame==paintHead && (!session || viewConfirmed==session.confirmedFrame && viewReplays==session.rollbackCount))
            return false;
         paintCredit=Math.max(-0.25,paintCredit-1);
         var paintStart:int=getTimer();
         if(timingTrace && phase=="playing"){
            if(lastPlayPaint>=0)timingTrace.paintGap(paintHead,lastPlayPaint,paintStart);
            timingTrace.begin("paint");
         }
         world.renderPresentation();
         var paintCost:int=getTimer()-paintStart;
         paintMs+=paintCost;peakPaintMs=Math.max(peakPaintMs,paintCost);viewFrame=paintHead;
         if(hud && phase!="selection")hud.render(wins,rules.indices,winnerIds);
         if(pressesAwaitingDraw.length)recordPressDraw(getTimer());
         if(phase=="playing"){
            if(timingTrace)timingTrace.end("paint",paintHead);
            presentationFrames++;
            if(lastPlayPaint>=0){
               var paintGap:int=paintStart-lastPlayPaint,gap:int=Math.min(125,int(Math.ceil(paintGap/4)));
               playPaintGaps[gap]=int(playPaintGaps[gap])+1;
               peakPaintGap=Math.max(peakPaintGap,paintGap);
            }
            lastPlayPaint=paintStart;
         }
         if(session){viewConfirmed=session.confirmedFrame;viewReplays=session.rollbackCount;}
         return true;
      }
      private function checkpoints() : void
      {
         if(!session || head()<nextCheck || session.confirmedFrame<nextCheck-1)return;
         // The next simulated frame retains this boundary, avoiding one extra full capture.
         if(head()==nextCheck && world.phase!="round-complete")return;
         if(pendingChecks.length>=4)throw new Error("Checkpoint comparison timeout");
         pendingChecks.push({frame:nextCheck,job:session.checkpointDigestAt(nextCheck),queued:getTimer()});
         nextCheck+=CHECKPOINT_INTERVAL;
      }
      private function sendConfirmedRound() : void
      {
         var endFrame:int=base+world.completedFrame-frameOrigin;
         if(session.confirmedFrame<endFrame-1 || peerAck<endFrame-1)return;
         if(!roundDigest)roundDigest=session.checkpointDigestAt(endFrame);
         if(!roundDigest.advance(CHECKPOINT_BUDGET_MS))return;
         // Retain the relay's existing compressed-state envelope and send a digest of the complete state.
         localEnd={t:"battle-round",round:round,end:endFrame,head:head(),state:RollbackWireState.encode({sha256:roundDigest.result})};
         send(localEnd);phase="round-confirm";finishHandshake();
      }
      private function processCheckpoint(budget:int) : void
      {
         if(!pendingChecks.length)return;
         var row:Object=pendingChecks[0],job:RollbackCheckpointDigest=row.job,start:int=getTimer();
         if(start-row.queued>=12000)throw new Error("Checkpoint comparison timeout at "+row.frame);
         if(!job.result)
         {
            var age:int=start-row.queued;
            var minimum:int=age>=2000?CHECKPOINT_BUDGET_MS:age>=750?1:0;
            if(budget<minimum){budget=minimum;checkForced++;}
            if(!budget){checkDeferred++;return;}
            if(job.advance(budget))
            {
               send({t:"check",frame:row.frame,state:job.result});
               checkMessages++;checkStateBytes+=job.stateBytes;
            }
         }
         var elapsed:int=getTimer()-start;
         checkWorkMs+=elapsed;checkPeakMs=Math.max(checkPeakMs,elapsed);
         var remote:String=remoteChecks[row.frame];
         if(!job.result || !remote)return;
         if(job.result!==remote)
         {
            report.divergence={frame:row.frame,localDigest:job.result,remoteDigest:remote,localState:job.diagnosticState()};
            throw new Error("Combat state divergence at "+row.frame);
         }
         pendingChecks.shift();delete remoteChecks[row.frame];verifiedCheck=row.frame;checkCount++;
         finishHandshake();
      }
      private function recordSJTrial(frame:int,mask:uint) : void
      {
         if((mask&18)!=18){sjTrial=null;return;}
         if(!sjTrial){sjTrial={start:frame,firstAttack:null};report.sjTrials.push(sjTrial);}
         if(sjTrial.firstAttack===null && GameCtrl.I.gameRunData.p1FighterGroup.currentFighter.getMC().currentFrameName=="砍技1")
            sjTrial.firstAttack=frame;
      }
      private function keyDown(e:KeyboardEvent) : void
      {
         if(matchPanel.visible && e.keyCode==13){
            matchPanel.visible=false;
            if(!opts.autoplay)return;
         }
         if(phase=="room-setup" && e.keyCode!=27){
            if(e.keyCode==13 || !lobby.editingPlayerName)lobby.key(controls.menuCode(e.keyCode));
            return;
         }
         if(phase=="selection" && (e.keyCode==113 || e.keyCode==27 && lobby.bindingsOpen)){
            if(!keys[e.keyCode]){keys[e.keyCode]=true;lobby.toggleBindings();}
            return;
         }
         if(e.keyCode==27){exitSession();return;}if(stopped)return;
         if(e.keyCode==114 && phase!="selection" && world){if(!keys[114]){keys[114]=true;toggleMetrics();}return;}
         if(phase=="selection"){
            if(lobby.bindingsOpen){if(!keys[e.keyCode]){keys[e.keyCode]=true;lobby.bindKey(e.keyCode);}return;}
            var menu:uint=controls.menuCode(e.keyCode);
            if(menu==13 || menu==85 || menu==9 || menu==74 && lobby.isDraft){if(keys[e.keyCode])return;keys[e.keyCode]=true;}
            if(e.keyCode==13 && selected){selected=false;lobby.setEnabled(true);publishSelection();refreshPeer();return;}
            lobby.key(menu);return;}if(phase=="round-results" && e.keyCode==13){continueRound();return;}
         if(!keys[e.keyCode]){edges[e.keyCode]=true;if(report.keyEvents.length<512)report.keyEvents.push({type:"down",key:e.keyCode,frame:head()});}keys[e.keyCode]=true;}
      private function keyUp(e:KeyboardEvent) : void {delete keys[e.keyCode];if(report.keyEvents.length<512)report.keyEvents.push({type:"up",key:e.keyCode,frame:head()});}
      private function blur(e:Event) : void {keys={};edges={};report.focusClears++;}
      private function activate(e:Event) : void {root.stage.focus=root.stage;try{if(imeCaptured)IME.enabled=false;}catch(ignored:Error){}}
      private function setupOverlays() : void
      {
         try{metricsPreference=SharedObject.getLocal("battle-overlay");showMetrics=metricsPreference.data.visible!==false;}catch(ignored:Error){}
         countdown.defaultTextFormat=new TextFormat("Microsoft YaHei",66,0xffffff,true,null,null,null,null,"center");
         countdown.x=200;countdown.y=223;countdown.width=400;countdown.height=95;countdown.selectable=false;countdown.mouseEnabled=false;
         countdown.filters=[new DropShadowFilter(3,90,0,0.85,6,6)];screen.addChild(countdown);
         roundLabel.defaultTextFormat=new TextFormat("Microsoft YaHei",23,0xffffff,true,null,null,null,null,"center");
         roundLabel.x=200;roundLabel.y=194;roundLabel.width=400;roundLabel.height=34;roundLabel.selectable=false;roundLabel.mouseEnabled=false;
         roundLabel.filters=[new DropShadowFilter(2,90,0,0.85,4,4)];screen.addChild(roundLabel);
         metrics.defaultTextFormat=new TextFormat("Microsoft YaHei",12,0xeeeeee,null,null,null,null,null,"center");
         metrics.x=220;metrics.y=94;metrics.width=360;metrics.height=22;metrics.background=true;metrics.backgroundColor=0x24272c;
         metrics.selectable=false;metrics.mouseEnabled=false;screen.addChild(metrics);
         var label:TextField=new TextField();label.defaultTextFormat=new TextFormat("Microsoft YaHei",12,0xeeeeee,null,null,null,null,null,"center");
         label.width=58;label.height=23;label.text="性能";label.mouseEnabled=false;
         metricsButton.addChild(label);metricsButton.graphics.beginFill(0x24272c);metricsButton.graphics.drawRoundRect(0,0,58,22,8);metricsButton.graphics.endFill();
         metricsButton.x=588;metricsButton.y=94;metricsButton.buttonMode=true;metricsButton.mouseChildren=false;
         metricsButton.addEventListener(MouseEvent.CLICK,function(e:MouseEvent):void{toggleMetrics();});screen.addChild(metricsButton);
         text.addEventListener(MouseEvent.CLICK,function(e:MouseEvent):void{if(phase=="round-results")continueRound();});
         matchPanel.graphics.beginFill(0x07101b,0.72);matchPanel.graphics.drawRect(0,0,800,600);matchPanel.graphics.endFill();
         matchPanel.graphics.beginFill(0x142333);matchPanel.graphics.drawRoundRect(130,175,540,242,18);matchPanel.graphics.endFill();
         matchWinner.defaultTextFormat=new TextFormat("Microsoft YaHei",36,0xffd982,true,null,null,null,null,"center");
         matchWinner.x=143;matchWinner.y=220;matchWinner.width=514;matchWinner.height=60;matchWinner.selectable=false;matchWinner.mouseEnabled=false;
         matchScore.defaultTextFormat=new TextFormat("Microsoft YaHei",18,0xffffff,null,null,null,null,null,"center");
         matchScore.x=143;matchScore.y=298;matchScore.width=514;matchScore.height=85;matchScore.multiline=true;matchScore.selectable=false;matchScore.mouseEnabled=false;
         matchPanel.addChild(matchWinner);matchPanel.addChild(matchScore);matchPanel.buttonMode=true;matchPanel.visible=false;
         matchPanel.addEventListener(MouseEvent.CLICK,function(e:MouseEvent):void{matchPanel.visible=false;});
         screen.addChild(matchPanel);
      }
      private function showMatchResult() : void
      {
         matchWinner.text=rules.winner?rules.setup.playerNames[rules.winner-1]+" 获胜":"整场平局";
         matchScore.text=wins[0]+"  :  "+wins[1]+"\n\n点击或按 Enter 返回选人";
         screen.setChildIndex(matchPanel,screen.numChildren-1);matchPanel.visible=true;
         report.matchVictory={winner:rules.winner,title:matchWinner.text,score:wins.concat()};
      }
      private function toggleMetrics() : void
      {
         showMetrics=!showMetrics;if(report)report.metricsToggles=int(report.metricsToggles)+1;
         if(metricsPreference)try{metricsPreference.data.visible=showMetrics;metricsPreference.flush();}catch(ignored:Error){}
         draw();
      }
      private function clearHud() : void
      {
         if(!hud)return;hud.dispose();screen.removeChild(hud);hud=null;
      }
      private function draw() : void
      {
         var s:Object=world?world.status():lastStatus;
         if(hud)hud.visible=phase!="selection";
         metricsButton.visible=Boolean(world && phase!="selection");
         metrics.visible=metricsButton.visible && showMetrics;metricsButton.alpha=showMetrics?1:0.72;
         metrics.text="逻辑 "+(playingMs?(simulated*1000/playingMs).toFixed(1):"—")+" FPS   画面 "+
            (playingMs?(presentationFrames*1000/playingMs).toFixed(1):"—")+" FPS   RTT "+(rtt?rtt+" ms":"—")+"   回滚 "+
            (rollbacks+(session && session!==accountedSession?session.rollbackCount:0))+"   校验 "+checkCount;
         var now:int=getTimer();
         countdown.visible=phase=="countdown" || phase=="playing" && now<fightBannerUntil;
         roundLabel.visible=phase=="countdown";
         if(roundLabel.visible)roundLabel.text="第 "+matchRound+" 回合";
         if(countdown.visible)countdown.text=roundLabel.visible?String(Math.max(1,Math.ceil((countdownUntil-now)/1000))):"开战";
         var inBattle:Boolean=Boolean(world && phase!="selection");
         text.defaultTextFormat=inBattle?battleText:lobbyText;
         text.x=inBattle?275:8;text.y=inBattle?546:8;text.width=inBattle?250:784;
         text.height=inBattle?50:70;text.wordWrap=inBattle;
         text.mouseEnabled=phase=="round-results" && !localNext;
         if(phase=="selection"){
            text.text="BVN 回滚对战 R24 | P"+opts.slot+" | 房间 "+String(opts.room).replace("beta-","")+"\n\nTab 房间设置  Enter 确认  Esc 退出";
            return;
         }
         if(phase=="room-setup"){text.text="BVN 回滚对战 | 房间 "+String(opts.room).replace("beta-","")+" · "+opts.slot+"P";return;}
         var reason:String=s && s.endReason=="timeout"?"时间结束":s && s.winner?"P"+s.winner+" KO 获胜":"平局";
         var labels:Object={connecting:"连接中",waiting:"等待另一位玩家",'round-loading':"正在准备资源 "+resourceProgress,
            'round-confirm':"正在核对回合结果",closed:"连接已结束",failed:"连接停止，记录已保存"};
         var state:String=phase=="round-results"?reason+" · "+(localNext?"等待对方准备":"下一回合 ▶"):phase=="playing"?
            (s && s.phase!="playing"?reason:session && !session.canAdvance()?"等待对方输入":""):
            phase=="countdown"?"":(labels[phase] || phase);
         text.text=report.error?state+"\n"+String(report.error).split("\n")[0]:state;
      }
      private function write(finished:Function=null) : void
      {
         report.phase=phase;report.frame=head();report.confirmed=session?session.confirmedFrame:base-1;report.checkpoints=checkCount;report.gameEndEvents=gameEnds;report.metricsVisible=showMetrics;
         var uncounted:Boolean=session && session!==accountedSession;
         report.status=world?world.status():lastStatus;report.match=rules?rules.describe():null;report.rollbacks=rollbacks+(uncounted?session.rollbackCount:0);report.maxRollback=Math.max(maxRollback,session?session.maxRollback:0);report.resimulatedFrames=resimulated+(uncounted?session.resimulatedFrames:0);
         report.skippedReplayCaptures=skippedReplayCaptures+(uncounted?session.skippedReplayCaptures:0);
         report.viewport={stageWidth:root.stage.stageWidth,stageHeight:root.stage.stageHeight,windowWidth:root.stage.nativeWindow.width,windowHeight:root.stage.nativeWindow.height,scale:screen.scaleX,x:screen.x,y:screen.y,contentWidth:800*screen.scaleX,contentHeight:600*screen.scaleY};
         report.lobby={local:lobby.chosen(),remote:remoteSelection,ready:selected,portraitState:lobby.portraitState,visiblePortraits:lobby.portraitCount};
         report.bindings=controls.bindings;
         report.playerName=playerName;
         if(hud)report.damageReadout={events:hud.damageEvents,totals:hud.damageTotals.concat()};
         if(opts.testKeyConfig)report.reloadedBindings=new RollbackBattleKeys(opts.slot,opts.testKeyConfig).bindings;
         if(lobby.isDraft)report.lobby.draftOrder=lobby.draftSequence;
         if(world){
            report.camera=world.projectedCamera;report.effectPoses=world.effectPoseCount;report.effects=world.effectStats();
            report.hitSnapshots=world.hitSnapshotStats();snapshotTiming.sharedIdentityShapes=world.sharedIdentityShapeSnapshots;
         }
         var ordered:Array=rttSamples.concat().sort(Array.NUMERIC);
         report.timing={playingMs:playingMs,logicFrames:simulated,logicFps:playingMs?simulated*1000/playingMs:0,ticks:renderTicks,windowStalls:windowStalls,
            initialStageQuality:initialStageQuality,stageQuality:root.stage.quality,presentationTarget:PRESENTATION_HZ,presentationFrames:presentationFrames,presentationFps:playingMs?presentationFrames*1000/playingMs:0,
            paintGapP95Ms:histogramPercentile(playPaintGaps),paintGapP99Ms:histogramPercentile(playPaintGaps,0.99),
            peakPaintGapMs:peakPaintGap,paintedBeforeReplay:paintedBeforeReplay,
            stepMs:stepMs,paintMs:paintMs,receiveMs:receiveMs,reportMs:reportMs,droppedCredit:droppedCredit,rttCount:ordered.length,
            recoveryCreditEnabled:recoveryCreditEnabled,peakStepCredit:peakStepCredit,slowestStep:slowestStep,
            creditDroppedWhileWaiting:creditDroppedWhileWaiting,
            frozenSteps:frozenSteps,slowSteps:slowSteps,slowestRate:slowestRate,longSteps:longSteps,peakStepMs:peakStepMs,peakPaintMs:peakPaintMs,
            rttP50:ordered.length?ordered[int((ordered.length-1)*0.50)]:null,rttP95:ordered.length?ordered[int((ordered.length-1)*0.95)]:null,
            realtime:!opts.autoplay || Boolean(opts.testRealtime)};
         report.inputDrawTiming={sampled:sampledPressCount,drawn:drawnPressCount,bufferedDrawn:drawnBufferedPressCount,
            sampleToStepP95Ms:histogramPercentile(pressToStep),sampleToDrawP95Ms:histogramPercentile(pressToDraw),maxSampleToDrawMs:maxPressToDraw};
         report.reportWriteRetries=reports.failures;
         if(timingTrace)report.longFrameTrace=timingTrace.report();
         report.snapshotTiming=snapshotTiming;
         report.snapshotInterval=session?session.snapshotInterval:null;
         report.effectConfirmedFrame=session?session.effectConfirmedFrame:null;
         report.peakEffectDelayFrames=Math.max(peakEffectDelayFrames,session?session.peakEffectDelayFrames:0);
         report.replayedBeforeMismatch=replayedBeforeMismatch+(uncounted?session.replayedBeforeMismatch:0);
         report.skippedAdvanceCaptures=skippedAdvanceCaptures+(uncounted?session.skippedAdvanceCaptures:0);
         report.releasedConfirmedSnapshots=releasedConfirmedSnapshots+(uncounted?session.releasedConfirmedSnapshots:0);
         var openWait:int=blockedSince<0?0:getTimer()-blockedSince;
         report.inputBatching={batches:inputBatches,frames:inputFrames,largest:largestBatch,replayedBatches:replayBatches,peakBatchMs:peakInputBatchMs,
            windowWaitMs:windowWaitMs+openWait,peakWindowWaitMs:Math.max(peakWindowWaitMs,openWait),slowestBatch:slowestBatch,slowestWait:slowestWait,
            bufferedInputs:bufferedInputs,playedBufferedInputs:playedBufferedInputs,peakLocalBuffer:peakLocalBuffer,peakBufferedLead:peakBufferedLead,peerInputLead:peerInputLead};
         if(beforeReplayInput!=null)report.earlyReplayInput={policy:"expanded-window",sent:earlyReplayInputs,peakLeadMs:peakEarlyReplayLeadMs};
         report.predictionWindow={base:BASE_WINDOW,limit:MAX_WINDOW,active:session?session.predictionWindow:null,
            peak:peakWindow,expansions:windowExpansions,contractions:windowContractions,extendedSteps:extendedSteps};
         report.checkpointTiming={algorithm:"sha256-binary-v1",workMs:checkWorkMs,peakSliceMs:checkPeakMs,
            messages:checkMessages,digestBytes:32*checkMessages,stateBytes:checkStateBytes,pending:pendingChecks.length,deferredSlices:checkDeferred,forcedSlices:checkForced};
         if(finished!=null && reports.writeTerminal(report)){finished();return;}
         reports.write(report,{runId:opts.runId,mode:"battle",phase:phase,ready:phase=="playing",frame:head(),round:round,confirmed:report.confirmed,checkpoints:checkCount},finished);
      }
      private function recordPressDraw(now:int) : void
      {
         // This draw includes the simulated input frame. The move may still be in startup or hit stop.
         for each(var press:Object in pressesAwaitingDraw){
            var stepBucket:int=Math.min(250,int(Math.ceil((press.steppedAt-press.sampledAt)/4)));
            var elapsed:int=now-int(press.sampledAt);
            var drawBucket:int=Math.min(250,int(Math.ceil(elapsed/4)));
            pressToStep[stepBucket]=int(pressToStep[stepBucket])+1;
            pressToDraw[drawBucket]=int(pressToDraw[drawBucket])+1;
            drawnPressCount++;
            if(press.buffered)drawnBufferedPressCount++;
            maxPressToDraw=Math.max(maxPressToDraw,elapsed);
         }
         pressesAwaitingDraw.length=0;
      }
      private static function histogramPercentile(buckets:Array,fraction:Number=0.95) : Number
      {
         var total:int=0,i:int;
         for(i=0;i<buckets.length;i++)total+=int(buckets[i]);
         if(!total)return NaN;
         var rank:int=Math.ceil(total*fraction),seen:int=0;
         for(i=0;i<buckets.length;i++)
         {
            seen+=int(buckets[i]);
            if(seen>=rank)return i*4;
         }
         return NaN;
      }
      private function closing(e:Event) : void {e.preventDefault();exitSession();}
      private function exitSession() : void
      {
         if(exitRequested)return;exitRequested=true;
         if(!stopped){send({t:"leave",frame:head(),code:"user-exit"});closeSession("local-exit");}
         if(finalReportWritten)NativeApplication.nativeApplication.exit(0);
      }
      private function closeSession(reason:String) : void
      {if(stopped)return;endWindowWait();lastHead=head();if(world)lastStatus=world.status();stopped=true;phase=report.error?"failed":"closed";report.exitReason=reason;keys={};edges={};matchPanel.visible=false;root.stage.removeEventListener(Event.ENTER_FRAME,tick);
         try{if(socket && socket.connected)socket.close();report.socketsClosed=!socket || !socket.connected;}catch(e:Error){report.cleanupErrors.push(e.toString());}
         try{clearHud();if(world)world.dispose();world=null;report.worldDisposed=true;}catch(error:Error){report.cleanupErrors.push(error.toString());}
         try{if(imeCaptured)IME.enabled=oldIME;}catch(ignored:Error){}report.pass=!report.error && report.cleanupErrors.length==0;lobby.visible=false;draw();
         write(function():void{finalReportWritten=true;if(exitRequested)NativeApplication.nativeApplication.exit(0);});}
      private function fail(error:Error) : void {if(stopped)return;report.error=error.getStackTrace() || error.toString();closeSession("error");}
   }
}
