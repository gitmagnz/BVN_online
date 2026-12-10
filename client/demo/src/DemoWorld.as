package
{
   import net.play5d.game.bvn.rollback.IRollbackSimulation;
   import net.play5d.game.bvn.rollback.RollbackEffectJournal;
   import net.play5d.game.bvn.rollback.RollbackRandom;
   import net.play5d.game.bvn.rollback.RollbackState;

   public final class DemoWorld implements IRollbackSimulation
   {
      private var frame:int;
      private var random:RollbackRandom=new RollbackRandom(271828);
      private var journal:RollbackEffectJournal=new RollbackEffectJournal("demo");
      public var actors:Array=[{x:250,hp:1000,wait:0},{x:390,hp:1000,wait:0}];
      public var hitCount:int;
      public var lastHit:Object;

      public function DemoWorld() {}

      public function get frameDiscardedEffects() : int {return journal.discardedEvents;}
      public function getFrame() : int {return frame;}

      public function capture() : Object
      {
         return {frame:frame,rng:random.state,actors:RollbackState.copy(actors)};
      }

      public function restore(state:Object) : void
      {
         frame=state.frame;
         random.state=state.rng;
         actors=RollbackState.copy(state.actors) as Array;
         journal.rewind(frame);
      }

      public function step(p1:uint,p2:uint) : void
      {
         journal.beginFrame(frame);
         move(actors[0],p1);
         move(actors[1],p2);
         attack(0,p1);
         attack(1,p2);
         frame++;
      }

      private function move(actor:Object,mask:uint) : void
      {
         var dx:int=((mask&8)?1:0)-((mask&4)?1:0);
         actor.x=Math.max(24,Math.min(616,int(actor.x)+dx*3));
         actor.wait=Math.max(0,int(actor.wait)-1);
      }

      private function attack(index:int,mask:uint) : void
      {
         var actor:Object=actors[index],target:Object=actors[1-index];
         if(!(mask&16) || actor.wait>0)return;
         actor.wait=15;
         if(Math.abs(int(actor.x)-int(target.x))>105)return;
         var damage:int=Math.min(int(target.hp),5+random.nextUint()%5);
         if(!damage)return;
         target.hp-=damage;
         journal.record("actor-"+index,"damage",{target:1-index,damage:damage,frame:frame},showHit);
      }

      private function showHit(hit:Object) : void
      {
         hitCount++;
         lastHit=hit;
      }

      public function confirm(frame:int) : void
      {
         journal.confirm(frame);
      }
   }
}
