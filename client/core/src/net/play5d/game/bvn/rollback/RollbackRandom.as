package net.play5d.game.bvn.rollback
{
   public final class RollbackRandom
   {
      public var state:uint;
      public function RollbackRandom(seed:uint) { if(seed == 0) throw new Error("Zero seed"); state = seed; }
      public function nextUint() : uint
      {
         var x:uint = state;
         x ^= x << 13; x ^= x >>> 17; x ^= x << 5;
         state = x;
         return x;
      }
   }
}
