package net.play5d.game.bvn.rollback
{
   import flash.display.Bitmap;
   import flash.display.MovieClip;
   import flash.display.Shape;
   import flash.display.Sprite;
   import flash.system.ApplicationDomain;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameCtrl;
   import net.play5d.game.bvn.data.GameRunDataVO;
   import net.play5d.game.bvn.fighter.FighterMain;
   import net.play5d.game.bvn.ui.WinUI;
   import net.play5d.game.bvn.ui.fight.EnergyBar;
   import net.play5d.game.bvn.ui.fight.FighterHpBar;
   import net.play5d.game.bvn.ui.fight.FightTimeUI;
   import net.play5d.game.bvn.ui.fight.QiBar;

   public final class RollbackFightHud extends Sprite
   {
      private var skin:MovieClip;
      private var health:Array,energy:Array,qi:Array,lights:Array,faceGroups:Array,qiSkin:Array;
      private var timer:FightTimeUI,progress:Shape=new Shape();
      private var fighters:Array=[null,null],recorded:Array=[0,0];
      private var roster:Object;
      private var portrait:Function;
      private var lastRemaining:int=-2;
      public var damageEvents:int;
      public var damageTotals:Array=[0,0];

      public function showDamage(target:String,amount:Number) : void
      {
         for(var i:int=0;i<fighters.length;i++)if(fighters[i] && fighters[i].id==target){
            health[i].showConfirmedDamage(amount);
            damageEvents++;damageTotals[i]+=amount;return;
         }
      }

      public function RollbackFightHud(domain:ApplicationDomain,setup:Object,loadPortrait:Function)
      {
         roster=setup;portrait=loadPortrait;
         var factory:Class=domain.getDefinition("ui_fight") as Class;
         skin=new factory() as MovieClip;
         skin.stopAllMovieClips();addChild(skin);
         var top:MovieClip=skin.hpbarmc;top.gotoAndStop("fadin_fin");top.scoremc.visible=false;
         skin.startKOmc.visible=false;skin.hits1.visible=false;skin.hits2.visible=false;
         health=[new FighterHpBar(top.bar1,false),new FighterHpBar(top.bar2,false)];
         energy=[new EnergyBar(top.energy1),new EnergyBar(top.energy2)];
         health[1].setDirect(-1);energy[1].setDirect(-1);
         qiSkin=[skin.fzqi1,skin.fzqi2];qi=[new QiBar(qiSkin[0]),new QiBar(qiSkin[1])];
         qi[0].fadIn(false);qi[1].fadIn(false);qi[1].setDirect(-1);
         faceGroups=[top.face1,top.face2];
         lights=[new WinUI(top.win_p1,1,thirdLight(top.win_p1,1)),new WinUI(top.win_p2,2,thirdLight(top.win_p2,2))];
         timer=new FightTimeUI(top.timemc,domain.getDefinition("time_txtmc") as Class);
         addChild(progress);
      }

      private function thirdLight(group:MovieClip,slot:int) : MovieClip
      {
         if(roster.mode!="3v3")return null;
         var outer:MovieClip=slot==1?group.w2:group.w1,inner:MovieClip=slot==1?group.w1:group.w2;
         var factory:Class=Object(outer).constructor as Class,lamp:MovieClip=new factory() as MovieClip;
         lamp.transform.matrix=outer.transform.matrix.clone();
         lamp.x+=outer.x-inner.x;lamp.y+=outer.y-inner.y;
         group.addChild(lamp);lamp.gotoAndStop(1);return lamp;
      }

      private function putFace(slot:MovieClip,id:String,assist:Boolean=false) : void
      {
         slot.ct.removeChildren();
         var bitmap:Bitmap=id?portrait(id,assist) as Bitmap:null;
         slot.visible=bitmap!=null;
         if(!bitmap)return;
         if(assist){bitmap.x=2;bitmap.y=-4;}
         slot.ct.addChild(bitmap);
      }

      public function render(wins:Array,indices:Array,winnerIds:Array) : void
      {
         var data:GameRunDataVO=GameCtrl.I.gameRunData,active:Array=[data.p1FighterGroup.currentFighter,data.p2FighterGroup.currentFighter];
         for(var i:int=0;i<2;i++){
            var fighter:FighterMain=active[i];
            if(fighters[i]!==fighter){
               fighters[i]=fighter;health[i].setFighter(fighter);energy[i].setFighter(fighter);qi[i].setFighter(fighter);
               health[i].setTeamName(roster.playerNames[i]);
               var faces:MovieClip=faceGroups[i],team:Array=roster.teams[i];
               putFace(faces.face,fighter.data.id);
               putFace(faces.face2,team[indices[i]+1]);
               putFace(faces.face3,team[indices[i]+2]);
               putFace(qiSkin[i].facemc,roster.assists[i],true);
            }
            health[i].render();energy[i].render();qi[i].render();
            while(recorded[i]<wins[i]){
               var dataForLamp:String=winnerIds[i][recorded[i]];
               lights[i].show(dataForLamp?RollbackRoster.fighter(dataForLamp):fighter.data,++recorded[i]);
            }
         }
         timer.render();
         if(lastRemaining!=data.gameTime){
            lastRemaining=data.gameTime;progress.graphics.clear();
            if(data.gameTimeMax>0){
               var ratio:Number=Math.max(0,Math.min(1,data.gameTime/data.gameTimeMax));
               progress.graphics.beginFill(0x20252b,0.92);progress.graphics.drawRect(360,66,80,4);progress.graphics.endFill();
               progress.graphics.beginFill(0xf2cb73);progress.graphics.drawRect(360,66,80*ratio,4);progress.graphics.endFill();
            }
         }
      }

      public function dispose() : void
      {
         for(var i:int=0;i<2;i++){health[i].destory();energy[i].destory();qi[i].destory();}
         skin.stopAllMovieClips();removeChildren();
      }
   }
}
