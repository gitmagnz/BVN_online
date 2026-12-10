package net.play5d.game.bvn.rollback
{
   // Match progression occurs only after both clients agree on the complete final round state.
   public final class RollbackMatchRules
   {
      public var setup:Object,indices:Array=[0,0],carry:Array=[null,null],winner:int=0;
      public function RollbackMatchRules(configuration:Object){setup=RollbackState.copy(configuration);}
      public static function defaults() : Object
      {return {tier:1,sameTier:true,allowGod:false,competitive:true,slowMotion:true,hpScale:2,inputDelay:0};}

      public static function validateSettings(settings:Object) : void
      {
         if(!settings || typeof settings.sameTier!="boolean" || typeof settings.allowGod!="boolean" ||
            typeof settings.competitive!="boolean" || typeof settings.slowMotion!="boolean" ||
            typeof settings.tier!="number" || settings.tier!=int(settings.tier) || settings.tier<0 || settings.tier>3 ||
            settings.tier==0 && !settings.allowGod || typeof settings.hpScale!="number" || [1,2,3].indexOf(settings.hpScale)<0 ||
            settings.inputDelay!==undefined && [0,2,4].indexOf(settings.inputDelay)<0)
            throw new Error("Invalid shared room rules");
      }
      public static function available(id:String,settings:Object,ban:Array) : Boolean
      {
         if(!id)return false;
         var level:int=RollbackRoster.find(id).level;
         return (level!=0 || settings.allowGod) && (!settings.sameTier || level==settings.tier) && ban.indexOf(id)<0;
      }
      public static function validateBans(bans:Array) : void
      {
         if(!bans || bans.length>RollbackRoster.catalog.fighters.length)throw new Error("Invalid blacklist");
         var seen:Object={};
         for each(var id:* in bans){
            if(!(id is String) || seen[id])throw new Error("Invalid blacklist entry");
            RollbackRoster.find(id);seen[id]=true;
         }
      }
      public static function sharedBans(one:Array,two:Array) : Array
      {
         var result:Array=one.concat();
         for each(var id:String in two)if(result.indexOf(id)<0)result.push(id);
         result.sort();return result;
      }
      public static function validate(configuration:Object) : void
      {
         if(!configuration || (configuration.mode!="1v1" && configuration.mode!="3v3"))throw new Error("Invalid versus mode");
         if(!(configuration.teams is Array) || configuration.teams.length!=2 || !(configuration.assists is Array) || configuration.assists.length!=2)throw new Error("Invalid team selection");
         var count:int=configuration.mode=="3v3"?3:1;
         for each(var team:Array in configuration.teams){if(!team || team.length!=count)throw new Error("Invalid team size");for each(var id:String in team)RollbackRoster.find(id);}
         if(configuration.pickMode=="bp"){
            if(count!=3)throw new Error("BP requires a 3v3 match");
            var picked:Object={};
            for each(team in configuration.teams)for each(id in team){
               if(picked[id])throw new Error("A BP fighter was picked twice");
               picked[id]=true;
            }
         }
         for each(id in configuration.assists)RollbackRoster.find(id,true);RollbackRoster.map(configuration.map);
         if(configuration.roundTime!=-1 && configuration.roundTime!=99 && configuration.roundTime!=180)throw new Error("Invalid round clock");
         if(configuration.settings){
            validateSettings(configuration.settings);
            validateBans(configuration.bans as Array);
            for each(team in configuration.teams)for each(id in team)
               if(!available(id,configuration.settings,configuration.bans))throw new Error("Selected fighter is outside the shared rules");
         }
      }
      public function actors() : Array {return [setup.teams[0][indices[0]],setup.teams[1][indices[1]]];}
      public function finish(status:Object) : void
      {
         var slot:int=status.winner;winner=0;
         if(setup.mode=="1v1"){if(status.wins[0]>=2)winner=1;if(status.wins[1]>=2)winner=2;carry=[null,null];return;}
         for(var i:int=0;i<2;i++){
            var actor:Object=status.actors[i];
            if(slot==i+1){var rate:Number=setup.roundTime<0?1:Math.max(0,status.time/setup.roundTime),heal:int=Math.max(int(actor.maxHp*0.05),int(int(actor.maxHp*0.2)*rate));carry[i]={hp:Math.min(actor.maxHp,actor.hp+heal),qi:actor.qi,fzqi:actor.fzqi,form:actor.form};}
            else{
               indices[i]++;carry[i]=null;
               if(indices[i]>=3)continue;
               var previous:Object=RollbackRoster.find(setup.teams[i][indices[i]-1]),next:Object=RollbackRoster.find(setup.teams[i][indices[i]]);
               if(previous.comicType==next.comicType)carry[i]={qi:Math.min(300,actor.qi+100)};
            }
         }
         if(indices[0]>=3 && indices[1]>=3)winner=0;else if(indices[0]>=3)winner=2;else if(indices[1]>=3)winner=1;
      }
      public function get finished() : Boolean {return winner>0 || setup.mode=="3v3" && indices[0]>=3 && indices[1]>=3;}
      public function describe() : Object {return {mode:setup.mode,teams:setup.teams,indices:indices.concat(),winner:winner};}
   }
}
