package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;import flash.display.MovieClip;
   import net.play5d.game.bvn.ui.IGameUI;
   public final class RollbackInterfaceLayer implements IGameUI
   {
      public var root:MovieClip=new MovieClip();
      public function getUI() : DisplayObject {return root;}
      public function setVolume(value:Number) : void {}
      public function destory() : void {root.stopAllMovieClips();root.removeChildren();}
      public function fadIn(value:Boolean=true) : void {}
      public function fadOut(value:Boolean=true) : void {}
      public function render() : void {}
      public function renderAnimate() : void {}
      public function showHits(player:int,count:int) : void {}
      public function hideHits(player:int) : void {}
      public function showStart(done:Function=null,options:Object=null) : void {if(done!=null)done();}
      public function showEnd(done:Function=null,options:Object=null) : void {if(done!=null)done();}
      public function showCountdown(done:Function=null,options:Object=null) : void {if(done!=null)done();}
      public function clearStartAndEnd() : void {}
      public function pause() : void {}
      public function resume() : Boolean {return true;}
   }
}
