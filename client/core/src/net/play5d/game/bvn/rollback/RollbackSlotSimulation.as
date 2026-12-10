package net.play5d.game.bvn.rollback
{
   public final class RollbackSlotSimulation implements IRollbackSimulation
   {
      private var world:IRollbackSimulation;
      private var slot:int;
      public function RollbackSlotSimulation(simulation:IRollbackSimulation,localSlot:int)
      {
         if(localSlot!=1 && localSlot!=2) throw new Error("Invalid local slot");
         world=simulation;slot=localSlot;
      }
      public function getFrame() : int { return world.getFrame(); }
      public function capture() : Object { return world.capture(); }
      public function restore(state:Object) : void { world.restore(state); }
      public function confirm(frame:int) : void { world.confirm(frame); }
      public function step(local:uint,remote:uint) : void
      { if(slot==1) world.step(local,remote);else world.step(remote,local); }
   }
}
