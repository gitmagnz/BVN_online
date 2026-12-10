package net.play5d.game.bvn.rollback
{
   import flash.utils.getTimer;

   public function rollbackGameTimer() : int
   {
      var world:RollbackCombatWorld=RollbackContext.combat;
      return world?int(world.getFrame()*1000/60):getTimer();
   }
}
