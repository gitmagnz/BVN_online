package net.play5d.game.bvn.rollback
{
   // Presentation commands commit once after input confirmation; handlers never enter simulation snapshots.
   public final class RollbackEffectJournal
   {
      private var session:String;
      private var pending:Object={};
      private var current:int=-1;
      private var sequence:int=0;
      private var committed:int=-1;
      private var fault:String;
      public var committedEvents:int=0;
      public var discardedEvents:int=0;
      public function RollbackEffectJournal(id:String) { session=id; }
      public function beginFrame(frame:int) : void
      {
         healthy();
         if(frame<=committed) throw new Error("Cannot replay confirmed presentation effects");
         current=frame;sequence=0;delete pending[frame];
      }
      public function record(owner:String,kind:String,payload:Object,handler:Function) : void
      {
         healthy();
         if(current<0 || handler==null) throw new Error("Effect recorded outside a simulation frame");
         var events:Array=pending[current];
         if(!events){events=[];pending[current]=events;}
         events.push({id:session+":"+current+":"+owner+":"+kind+":"+sequence++,handler:handler,
            payload:RollbackState.copy(payload)});
      }
      public function rewind(frame:int) : void
      {
         healthy();
         if(frame<=committed) throw new Error("Cannot discard confirmed effects");
         for(var key:String in pending) if(int(key)>=frame)
         { discardedEvents+=pending[key].length;delete pending[key]; }
         current=frame-1;
      }
      public function confirm(frame:int) : void
      {
         healthy();
         if(frame>current) throw new Error("Cannot confirm effects beyond the simulated head");
         try
         {
            while(committed<frame)
            {
               committed++;
               if(pending[committed]) for each(var event:Object in pending[committed])
               { event.handler(event.payload);committedEvents++; }
               delete pending[committed];
            }
         }
         catch(e:Error) { fault=e.toString();throw e; }
      }
      private function healthy() : void
      { if(fault!=null) throw new Error("Presentation journal failed; session must stop: "+fault); }
   }
}
