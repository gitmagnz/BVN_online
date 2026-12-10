package net.play5d.game.bvn.rollback
{
   public interface IRollbackSimulation
   {
      function getFrame() : int;
      function capture() : Object;
      function restore(state:Object) : void;
      function step(p1:uint,p2:uint) : void;
      function confirm(frame:int) : void;
   }
}
