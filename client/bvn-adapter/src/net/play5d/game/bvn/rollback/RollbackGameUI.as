package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import net.play5d.game.bvn.ui.GameUI;
   import net.play5d.game.bvn.ui.IGameUI;
   // Original resource scripts retain their UI attachment surface; network HUD text is drawn by the client.
   public final class RollbackGameUI extends GameUI
   {
      public var surface:RollbackInterfaceLayer=new RollbackInterfaceLayer();
      override public function getUI() : IGameUI {return surface;}
      override public function getUIDisplay() : DisplayObject {return surface.root;}
   }
}
