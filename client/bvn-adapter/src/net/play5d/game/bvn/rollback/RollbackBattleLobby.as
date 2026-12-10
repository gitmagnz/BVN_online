package net.play5d.game.bvn.rollback
{
   import flash.display.Bitmap;
   import flash.display.Sprite;
   import flash.events.MouseEvent;
   import flash.text.TextField;
   import flash.text.TextFieldType;
   import flash.text.TextFormat;

   public final class RollbackBattleLobby extends Sprite
   {
      private static const TIER:Array=["神阶","低阶","中阶","高阶"];
      private static const PAGE:int=24;
      private static const COLUMNS:int=8;
      public var selection:Object={mode:"1v1",pickMode:"free",fighters:["ichigo","naruto","chad"],assist:"kon",map:"gense",roundTime:-1,settings:RollbackMatchRules.defaults()};
      public var changed:Function,ready:Function;
      public var controls:RollbackBattleKeys;
      public var bindingsOpen:Boolean=false;
      private var slot:int,teamIndex:int=0,browseTier:int=1,focus:int=0;
      private var draft:RollbackDraft;
      private var enabled:Boolean=true,assist:Boolean=false,settingsOpen:Boolean=false;
      private var settingsFocus:int=0,settingsActions:Array=[];
      private var ownBans:Array=[],peerBans:Array=[],shown:Array=[];
      private var surface:Sprite=new Sprite(),portraits:RollbackLobbyPortraits;
      private var peerMessage:String="",notice:String="";
      private var roomSetup:Boolean;
      private var nameEntry:TextField=new TextField();
      private var joinRoom:Function;
      public var portraitCount:int=0;

      public function RollbackBattleLobby(player:int,keys:RollbackBattleKeys)
      {
         slot=player;controls=keys;draft=new RollbackDraft(slot);addChild(surface);
         portraits=new RollbackLobbyPortraits(redraw);
         repair();redraw();
      }
      public function get portraitState() : String {return portraits.state;}
      public function get editingPlayerName() : Boolean {return roomSetup && stage && stage.focus===nameEntry;}
      public function prepareRoom(name:String,join:Function) : void
      {
         roomSetup=true;settingsOpen=true;joinRoom=join;
         nameEntry.defaultTextFormat=new TextFormat("Microsoft YaHei",15,0xf2f5f9);
         nameEntry.type=TextFieldType.INPUT;nameEntry.maxChars=16;nameEntry.text=name;
         nameEntry.x=142;nameEntry.y=155;nameEntry.width=240;nameEntry.height=26;
         nameEntry.border=true;nameEntry.borderColor=0x668199;
         redraw();
      }
      public function enterRoom() : void
      {
         if(!roomSetup)return;
         roomSetup=settingsOpen=false;
         if(stage)stage.focus=stage;
         var action:Function=joinRoom;joinRoom=null;
         redraw();action(nameEntry.text);
      }
      public function get isDraft() : Boolean {return selection.pickMode=="bp";}
      public function get draftLocked() : Boolean {return draft.locked;}
      public function get draftComplete() : Boolean {return draft.complete;}
      public function get draftTurn() : int {return draft.turn;}
      public function get draftCount() : int {return draft.picks.length;}
      public function get draftSequence() : Array {return draft.sequence();}
      public function hudPortrait(id:String,assist:Boolean=false) : Bitmap {return portraits.face(id,assist);}
      public function setPeer(message:String) : void {if(peerMessage!=message){peerMessage=message;redraw();}}
      public function setEnabled(value:Boolean) : void {enabled=value;redraw();}
      public function hostRules(value:Object) : void
      {
         resetDraft();
         selection.mode=value.mode;selection.pickMode=value.pickMode;selection.map=value.map;selection.roundTime=value.roundTime;
         selection.settings=RollbackState.copy(value.settings);
         browseTier=selection.settings.tier;teamIndex=0;focus=0;
         repair();redraw();
      }
      public function remoteBans(value:Array) : Boolean
      {
         if(RollbackState.canonical(peerBans)==RollbackState.canonical(value))return false;
         resetDraft();
         peerBans=value.concat();repair();redraw();return true;
      }
      public function resetDraft() : void
      {
         if(draft.picks.length || draft.opponent.length)throw new Error("Draft settings cannot change after picks");
         draft.reset();notice="";
      }
      public function endDraft() : void {draft.reset();notice="";}
      public function remoteDraft(value:Object,agreed:Boolean) : void
      {
         if(isDraft)draft.receive(value.draftLocked,value.draftPicks,agreed,selection.settings,ownRulesBans());
         redraw();
      }
      public function lockDraft(agreed:Boolean) : Boolean
      {
         if(!agreed)notice="等待双方同步房间规则。";
         else if(!RollbackDraft.enoughFighters(selection.settings,ownRulesBans()))notice="BP 需要至少六名合规角色。";
         else{draft.lock();notice="";settingsOpen=false;assist=false;redraw();return true;}
         redraw();return false;
      }
      public function draftPick(id:String) : Boolean
      {
         if(!enabled || !draft.select(id,selection.settings,ownRulesBans())){
            notice=draft.taken(id)?"该角色已选定。":"当前不能选定此角色。";redraw();return false;
         }
         update();return true;
      }
      public function ownRulesBans() : Array {return RollbackMatchRules.sharedBans(ownBans,peerBans);}
      public function chosen() : Object
      {
         var value:Object=RollbackState.copy(selection);
         value.fighters=value.fighters.slice(0,value.mode=="3v3"?3:1);
         value.draftLocked=isDraft && draft.locked;
         value.draftPicks=isDraft?draft.picks:[];
         if(isDraft && draft.complete)value.fighters=draft.picks;
         value.bans=ownBans.concat().sort();
         value.seenBans=peerBans.concat().sort();
         return value;
      }
      public function canReady() : Boolean
      {
         if(isDraft && !draft.complete)return false;
         var bans:Array=ownRulesBans();
         for each(var id:String in chosen().fighters)if(!RollbackMatchRules.available(id,selection.settings,bans)){
            notice="有角色不符合阶层或禁用规则，请重新选择。";redraw();return false;
         }
         return true;
      }
      public function repair() : void
      {
         var bans:Array=ownRulesBans(),eligible:Array=[],used:Array=[];
         for each(var row:Object in RollbackRoster.catalog.fighters)
            if(row.selectable!==false && RollbackMatchRules.available(row.id,selection.settings,bans))eligible.push(row.id);
         if(!eligible.length)return;
         for(var i:int=0;i<3;i++){
            var id:String=selection.fighters[i];
            if(!RollbackMatchRules.available(id,selection.settings,bans)){
               id=eligible[i%eligible.length];
               for each(var value:String in eligible)if(used.indexOf(value)<0){id=value;break;}
               selection.fighters[i]=id;
            }
            used.push(id);
         }
      }
      private function label(tier:int) : String {return tier>=0 && tier<=3?TIER[tier]:"未分阶";}
      private function box(x:int,y:int,w:int,h:int,color:uint) : Sprite
      {
         var s:Sprite=new Sprite();s.x=x;s.y=y;s.graphics.beginFill(color);s.graphics.drawRoundRect(0,0,w,h,9);s.graphics.endFill();
         surface.addChild(s);return s;
      }
      private function text(parent:Sprite,value:String,x:int,y:int,w:int,h:int,sz:int=13,color:uint=0xf2f5f9) : TextField
      {
         var t:TextField=new TextField();t.defaultTextFormat=new TextFormat("Microsoft YaHei",sz,color);t.x=x;t.y=y;t.width=w;t.height=h;
         t.text=value;t.mouseEnabled=false;t.selectable=false;parent.addChild(t);return t;
      }
      private function button(value:String,x:int,y:int,w:int,action:Function,on:Boolean=true) : void
      {
         var b:Sprite=box(x,y,w,27,on?0x304964:0x222d3b);text(b,value,6,2,w-9,24,12,on?0xf2f5f9:0xa8b3c1);
         if(action!=null){b.buttonMode=true;b.addEventListener(MouseEvent.CLICK,function(e:MouseEvent):void{action();});}
      }
      private function update() : void
      {notice="";redraw();if(changed!=null)changed();}
      private function selectTeam(index:int) : void
      {assist=index<0;if(!assist)teamIndex=index;focus=0;settingsOpen=false;redraw();}
      private function browse(tier:int) : void
      {browseTier=tier;assist=false;focus=0;redraw();}
      private function toggleSettings() : void {settingsOpen=!settingsOpen;redraw();}
      public function toggleBindings() : void
      {bindingsOpen=!bindingsOpen;controls.cancel();if(bindingsOpen)settingsOpen=false;redraw();}
      public function bindKey(code:uint) : void
      {
         if(code==13 && !controls.editing)controls.begin();
         else controls.capture(code);
         redraw();
      }
      private function drawBindings() : void
      {
         text(surface,controls.editing?"依次设置按键 · 当前 "+controls.nextAction:"本机 P"+slot+" 对战按键",42,177,700,27,17);
         for(var i:int=0;i<11;i++)text(surface,controls.row(i),54+367*int(i/6),217+37*(i%6),329,29,14);
         button("依次录入",42,453,111,function():void{controls.begin();redraw();});
         button("恢复默认",167,453,111,function():void{controls.reset();redraw();});
         text(surface,controls.message || "Enter 开始录入，F2 / Esc 返回。全部录入后保存。",42,501,690,35,13);
      }
      private function edit(key:String,values:Array) : void
      {
         if(!enabled || slot!=1 || draft.locked)return;
         var target:Object=selection.hasOwnProperty(key)?selection:selection.settings;
         target[key]=values[(values.indexOf(target[key])+1)%values.length];
         if(!selection.settings.allowGod && selection.settings.tier==0)selection.settings.tier=1;
         if(key=="tier"){browseTier=selection.settings.tier;assist=false;focus=0;}
         if(selection.mode=="1v1"){teamIndex=0;selection.pickMode="free";}
         repair();update();
      }
      private function setting(key:String,title:String,value:String,values:Array,index:int) : void
      {
         var x:int=42+(index%2)*368,y:int=202+int(index/2)*55;
         text(surface,title,x,y,120,29);
         var apply:Function=slot==1 && enabled && !draft.locked && values.length>1?function():void{edit(key,values);}:null;
         settingsActions[index]=apply;
         button((slot==1 && index==settingsFocus?"▶ ":"")+value,x+124,y,207,apply,slot==1);
      }
      private function drawSettings() : void
      {
         var s:Object=selection.settings,maps:Array=[];
         for each(var row:Object in RollbackRoster.catalog.maps)maps.push(row.id);
         setting("mode","对战模式",selection.mode,["1v1","3v3"],0);
         setting("map","地图",RollbackRoster.label(selection.map,false,true),maps,1);
         setting("roundTime","回合时限",selection.roundTime<0?"不限时":selection.roundTime+" 秒",[-1,99,180],2);
         setting("hpScale","角色血量",s.hpScale+" 倍",[1,2,3],3);
         setting("competitive","竞技限制",s.competitive?"开":"关",[true,false],4);
         setting("sameTier","同阶限制",s.sameTier?"开":"混阶",[true,false],5);
         setting("allowGod","允许神阶",s.allowGod?"允许":"禁用",[false,true],6);
         setting("tier","指定阶层",label(s.tier),s.allowGod?[1,2,3,0]:[1,2,3],7);
         setting("slowMotion","招式慢动作",s.slowMotion?"保留原作":"关闭减速",[true,false],8);
         setting("pickMode","选人方式",isDraft?"BP 轮选":"自由选人",selection.mode=="3v3"?["free","bp"]:["free"],9);
         var delay:int=int(s.inputDelay);
         setting("inputDelay","输入缓冲",delay?delay+" 帧（约 "+Math.round(delay*1000/60)+" 毫秒）":"关闭",[0,2,4],10);
         if(!roomSetup)text(surface,slot==1?"方向键和攻击键或点击调整。":"当前使用 1P 同步的设置。",42,515,700,22,12,0xb4c3d1);
      }
      private function findCards() : Array
      {
         var cards:Array=[];
         for each(var row:Object in (assist?RollbackRoster.catalog.assists:RollbackRoster.catalog.fighters))
            if(row.selectable!==false && (assist || row.level==browseTier || browseTier==-1 && (row.level<0 || row.level>3)))cards.push(row);
         return cards;
      }
      private function drawCard(row:Object,index:int,relative:int,bans:Array) : void
      {
         var blocked:Boolean=!assist && (!RollbackMatchRules.available(row.id,selection.settings,bans) || isDraft && draft.taken(row.id));
         var current:Boolean=assist?selection.assist==row.id:isDraft?draft.picks.indexOf(row.id)>=0:selection.fighters[teamIndex]==row.id;
         var item:Sprite=box(28+(relative%COLUMNS)*94,222+int(relative/COLUMNS)*89,87,82,current?0x305a53:index==focus?0x3b5472:0x263748);
         item.buttonMode=true;var face:Bitmap=portraits?portraits.face(row.id,assist):null;
         if(face){
            var scale:Number=Math.min(54/face.width,51/face.height);face.scaleX=face.scaleY=scale;
            face.x=(87-face.width)/2;face.y=3;face.alpha=blocked?0.30:1;item.addChild(face);portraitCount++;
         }else text(item,assist?"援助":label(row.level),12,17,70,26,12,0xb8c9db);
         text(item,RollbackRoster.label(row.id,assist),4,53,81,24,11,blocked?0x8799aa:0xf2f5f9);
         if(blocked){
            var reason:String=isDraft && draft.taken(row.id)?"已选":bans.indexOf(row.id)>=0?"禁":row.level==0?"神":"阶";
            text(item,reason,4,1,22,20,12,0xff9b82);
         }
         item.addEventListener(MouseEvent.CLICK,function(e:MouseEvent):void{
            if(!enabled)return;focus=index;if(e.shiftKey)toggleBan();else choose(index);
         });
      }
      private function choose(index:int) : void
      {
         if(!enabled || index<0 || index>=shown.length)return;
         var id:String=shown[index].id;
         if(assist){selection.assist=id;update();return;}
         if(!RollbackMatchRules.available(id,selection.settings,ownRulesBans())){
            notice="此角色当前不可选。";redraw();return;
         }
         if(isDraft){draftPick(id);return;}
         selection.fighters[teamIndex]=id;update();
      }
      private function toggleBan() : void
      {
         if(!enabled || assist || settingsOpen || draft.locked || !shown[focus])return;
         var id:String=shown[focus].id,at:int=ownBans.indexOf(id);
         if(at>=0)ownBans.splice(at,1);
         else{if(shown[focus].level==0 && !selection.settings.allowGod)return;ownBans.push(id);}
         repair();update();
      }
      private function move(amount:int) : void
      {if(!shown.length)return;focus=Math.max(0,Math.min(shown.length-1,focus+amount));redraw();}
      private function redraw() : void
      {
         surface.removeChildren();portraitCount=0;
         box(12,105,776,481,0x142333);
         if(roomSetup){
            text(surface,"入房准备",42,116,350,30,22);
            text(surface,"玩家名称",42,155,96,29,15);
            text(surface,slot==1?"1P 设置房间规则":"房间规则将在入房后从 1P 同步",412,155,340,29,14,0xb4c3d1);
            drawSettings();surface.addChild(nameEntry);
            button("进入房间",596,543,166,enterRoom);
            return;
         }
         if(bindingsOpen){
            button("返回选人",654,114,110,toggleBindings);
            drawBindings();return;
         }
         var s:Object=selection.settings;
         text(surface,selection.mode+(isDraft?" BP":"")+"  ·  "+RollbackRoster.label(selection.map,false,true)+"  ·  "+(s.sameTier?label(s.tier)+"同阶":"混阶")+"  ·  "+(s.competitive?"竞技":"自由")+"  ·  "+(s.allowGod?"允许神阶":"禁神阶"),27,115,514,29,15);
         button("改键 F2",557,114,88,toggleBindings);
         button(settingsOpen?"返回选人":"房间设置",654,114,110,toggleSettings);
         if(settingsOpen){drawSettings();return;}
         else{
            var team:Array=isDraft?draft.picks:selection.fighters;
            button("首发 "+(team[0]?RollbackRoster.label(team[0]):"待选"),28,150,173,function():void{selectTeam(0);},!assist&&teamIndex==0);
            if(selection.mode=="3v3"){
               button("第二 "+(team[1]?RollbackRoster.label(team[1]):"待选"),210,150,169,function():void{selectTeam(1);},!assist&&teamIndex==1);
               button("第三 "+(team[2]?RollbackRoster.label(team[2]):"待选"),387,150,163,function():void{selectTeam(2);},!assist&&teamIndex==2);
            }
            button("援助 "+RollbackRoster.label(selection.assist,true),565,150,199,function():void{selectTeam(-1);},assist);
            button("低阶",28,185,76,function():void{browse(1);},!assist&&browseTier==1);
            button("中阶",111,185,76,function():void{browse(2);},!assist&&browseTier==2);
            button("高阶",194,185,76,function():void{browse(3);},!assist&&browseTier==3);
            button("神阶",277,185,76,function():void{browse(0);},!assist&&browseTier==0);
            button("未分阶",360,185,76,function():void{browse(-1);},!assist&&browseTier==-1);
            shown=findCards();
            if(focus>=shown.length)focus=Math.max(0,shown.length-1);
            var first:int=int(focus/PAGE)*PAGE,bans:Array=ownRulesBans();
            button("上一页",548,185,88,function():void{move(-PAGE);},first>0);
            button("下一页",644,185,120,function():void{move(PAGE);},first+PAGE<shown.length);
            for(var i:int=first;i<Math.min(first+PAGE,shown.length);i++)drawCard(shown[i],i,i-first,bans);
         }
         var hint:String=isDraft?(draft.complete?"BP 完成，按 Enter 准备。":draft.turn?"P"+draft.turn+" 选人 · 点击或确认键选定。":
            draft.locked?"规则已锁定，等待对方。":"Enter 锁定房间设置与禁用名单。"):"方向键浏览  攻击键/点击选择  技能键/Shift+点击禁用  Enter准备";
         text(surface,notice || hint,28,496,734,26,13,notice?0xffb48e:0xcbd7e3);
         text(surface,peerMessage,28,525,730,50,13,0x9de2bf).multiline=true;
      }
      public function key(code:uint) : void
      {
         if(!enabled)return;
         if(roomSetup && code==13){enterRoom();return;}
         if(code==13){if(ready!=null)ready();return;}
         if(code==9 && !roomSetup){toggleSettings();return;}
         if(settingsOpen){
            if(slot!=1)return;
            var offset:int=0;
            if(code==37 || code==65)offset=-1;
            if(code==39 || code==68)offset=1;
            if(code==38 || code==87)offset=-2;
            if(code==40 || code==83)offset=2;
            if(offset){settingsFocus=Math.max(0,Math.min(settingsActions.length-1,settingsFocus+offset));redraw();}
            else if((code==74 || code==32) && settingsActions[settingsFocus]!=null)settingsActions[settingsFocus]();
            return;
         }
         if(code==85){toggleBan();return;}
         if(code==74){choose(focus);return;}
         if(code==37 || code==65)move(-1);
         else if(code==39 || code==68)move(1);
         else if(code==38 || code==87)move(-COLUMNS);
         else if(code==40 || code==83)move(COLUMNS);
         else if(code==33)move(-PAGE);
         else if(code==34)move(PAGE);
      }
   }
}
