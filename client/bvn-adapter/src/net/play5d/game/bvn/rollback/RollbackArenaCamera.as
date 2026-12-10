package net.play5d.game.bvn.rollback
{
   public final class RollbackArenaCamera
   {
      public static const WIDTH:Number=800;
      private static const MIN_ZOOM:Number=1.66;
      private static const MAX_ZOOM:Number=2.5;
      private static const FLOOR_SCREEN_Y:Number=519;
      private static const OPPOSITE_MARGIN:Number=24;
      // The original camera's left limit includes 10 world units of clearance.
      public static const MAX_SEPARATION:Number=WIDTH/MIN_ZOOM-10;

      public static function measure(p1:Number,p2:Number,left:Number,right:Number,shake:Number=0,
         y1:Number=0,y2:Number=0,bottom:Number=0,shakeY:Number=0) : Object
      {
         var first:Number=Math.min(p1,p2),last:Number=Math.max(p1,p2),gap:Number=last-first;
         var fit:Number=WIDTH/(right-left);
         var target:Number=Math.min(MAX_ZOOM,WIDTH*0.8/gap,480/Math.abs(y1-y2));
         // The physical cap stays at the original value. At that cap, keep the
         // two anchors away from opposite clipping edges where the map permits it.
         var scale:Number=Math.max(fit,Math.min(Math.max(MIN_ZOOM,target),(WIDTH-2*OPPOSITE_MARGIN)/gap));
         var leftX:Number=-left*scale,rightX:Number=WIDTH-right*scale;
         var centered:Number=WIDTH/2-(first+last)*0.5*scale;
         // Reach the wall continuously, even at maximum separation.
         var nearLeft:Number=Math.max(0,Math.min(1,(32-(first-left))/22));
         var nearRight:Number=Math.max(0,Math.min(1,(32-(right-last))/22));
         centered+=(leftX-centered)*nearLeft+(rightX-centered)*nearRight;
         centered+=shake*(1-Math.max(nearLeft,nearRight));
         var x:Number=Math.max(rightX,-first*scale,Math.min(leftX,WIDTH-last*scale,centered));
         // Native qi/assist widgets begin around y=530. Preserve the lower HUD band.
         var y:Number=Math.min(FLOOR_SCREEN_Y-Math.max(y1,y2)*scale,
            Math.max(FLOOR_SCREEN_Y-bottom*scale,206-Math.min(y1,y2)*scale));
         y+=Math.max(-16,Math.min(6,shakeY));
         return {x:x,y:y,scale:scale,p1:p1*scale+x,p2:p2*scale+x,
            leftScreen:left*scale+x,rightScreen:right*scale+x};
      }
   }
}
