package net.play5d.game.bvn.rollback
{
   public final class RollbackMath
   {
      public static const E:Number=Math.E,LN10:Number=Math.LN10,LN2:Number=Math.LN2,LOG10E:Number=Math.LOG10E,LOG2E:Number=Math.LOG2E,PI:Number=Math.PI,SQRT1_2:Number=Math.SQRT1_2,SQRT2:Number=Math.SQRT2;
      public static function random() : Number {return RollbackContext.combat && (RollbackContext.effects || RollbackContext.combat.initializing)?RollbackContext.combat.nextRandom():Math.random();}
      public static function abs(x:Number):Number{return Math.abs(x);} public static function acos(x:Number):Number{return Math.acos(x);}
      public static function asin(x:Number):Number{return Math.asin(x);} public static function atan(x:Number):Number{return Math.atan(x);}
      public static function atan2(y:Number,x:Number):Number{return Math.atan2(y,x);} public static function ceil(x:Number):Number{return Math.ceil(x);}
      public static function cos(x:Number):Number{return Math.cos(x);} public static function exp(x:Number):Number{return Math.exp(x);}
      public static function floor(x:Number):Number{return Math.floor(x);} public static function log(x:Number):Number{return Math.log(x);}
      public static function max(... values):Number{return Math.max.apply(null,values);} public static function min(... values):Number{return Math.min.apply(null,values);}
      public static function pow(x:Number,y:Number):Number{return Math.pow(x,y);} public static function round(x:Number):Number{return Math.round(x);}
      public static function sin(x:Number):Number{return Math.sin(x);} public static function sqrt(x:Number):Number{return Math.sqrt(x);}
      public static function tan(x:Number):Number{return Math.tan(x);}
   }
}
