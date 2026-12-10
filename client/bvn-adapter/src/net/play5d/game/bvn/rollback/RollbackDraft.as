package net.play5d.game.bvn.rollback
{
   public final class RollbackDraft
   {
      private static const ORDER:Array=[1,2,2,1,1,2];
      private var slot:int,mine:Array=[],peer:Array=[],ownLock:Boolean=false,peerLock:Boolean=false;

      public function RollbackDraft(player:int) {slot=player;}
      public function get locked() : Boolean {return ownLock;}
      public function get ready() : Boolean {return ownLock && peerLock;}
      public function get complete() : Boolean {return mine.length+peer.length==ORDER.length;}
      public function get turn() : int {return ready && !complete?ORDER[mine.length+peer.length]:0;}
      public function get picks() : Array {return mine.concat();}
      public function get opponent() : Array {return peer.concat();}
      public function sequence() : Array
      {
         var result:Array=[],count:Array=[0,0],bySlot:Array=slot==1?[mine,peer]:[peer,mine];
         for(var i:int=0;i<mine.length+peer.length;i++){
            var player:int=ORDER[i],index:int=player-1;
            result.push({slot:player,id:bySlot[index][count[index]++]});
         }
         return result;
      }

      public function lock() : void {ownLock=true;}
      public function reset() : void {mine=[];peer=[];ownLock=false;peerLock=false;}
      public function taken(id:String) : Boolean {return mine.indexOf(id)>=0 || peer.indexOf(id)>=0;}

      public static function enoughFighters(settings:Object,bans:Array) : Boolean
      {
         var count:int=0;
         for each(var fighter:Object in RollbackRoster.catalog.fighters)
            if(fighter.selectable!==false && RollbackMatchRules.available(fighter.id,settings,bans) && ++count==ORDER.length)
               return true;
         return false;
      }

      public function select(id:String,settings:Object,bans:Array) : Boolean
      {
         if(turn!=slot || taken(id) || !allowed(id,settings,bans))return false;
         mine.push(id);
         return true;
      }

      public function receive(locked:Boolean,values:Array,agreed:Boolean,settings:Object,bans:Array) : void
      {
         if(!agreed || !locked){
            if(mine.length || peer.length)throw new Error("Draft rules changed after the first pick");
            peerLock=false;
            return;
         }
         peerLock=true;
         if(values.length<peer.length || values.length>peer.length+1)
            throw new Error("Unexpected draft pick sequence");
         for(var i:int=0;i<peer.length;i++)if(values[i]!==peer[i])
            throw new Error("An agreed draft pick changed");
         if(values.length==peer.length)return;
         var id:String=values[peer.length];
         if(turn!=3-slot || taken(id) || !allowed(id,settings,bans))
            throw new Error("Invalid draft pick for this turn");
         peer.push(id);
      }

      private static function allowed(id:String,settings:Object,bans:Array) : Boolean
      {
         return RollbackRoster.find(id).selectable!==false && RollbackMatchRules.available(id,settings,bans);
      }

      public static function validateSelection(value:Object) : void
      {
         if(value.pickMode!="free" && value.pickMode!="bp" ||
            value.pickMode=="bp" && value.mode!="3v3" ||
            typeof value.draftLocked!="boolean" || !(value.draftPicks is Array) ||
            value.draftPicks.length>3 || value.draftPicks.length && !value.draftLocked ||
            value.pickMode=="free" && value.draftLocked ||
            value.pickMode=="bp" && value.ready &&
               (value.draftPicks.length!=3 || RollbackState.canonical(value.fighters)!=RollbackState.canonical(value.draftPicks)))
            throw new Error("Invalid draft selection");
         for each(var id:* in value.draftPicks){
            if(!(id is String))throw new Error("Invalid draft fighter");
            RollbackRoster.find(id);
         }
      }
   }
}
